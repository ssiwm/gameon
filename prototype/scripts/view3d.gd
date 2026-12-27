extends Node2D
## Widok 3D (opcja graficzna „3D view”, MISSION_3D_SPIKE.md §5): symulacja zostaje w 2D (fizyka kafli, AI, sieć, rozstrzygnięcia serwera),
## a ten węzeł renderuje ten sam świat w prawdziwym 3D. Nic tu nie rozstrzyga rozgrywki — kamera, geometria i proxy tylko odzwierciedlają stan 2D,
## więc celowanie myszą (współrzędne Camera2D) i cała logika działają bez zmian.
##
## Kanapka warstw (3D nie może się przeplatać z 2D, więc render idzie do dwóch SubViewportów rysowanych jako sprite'y w świecie 2D):
##   tło 3D (z_index −60: teren, las, niebo, światła, wrogowie jako billboardy) → rekwizyty i efekty 2D → gracze 3D (z_index +1) → HUD.
## Oba SubViewporty współdzielą jeden świat 3D, więc światła i cienie są wspólne (teren rzuca cień na graczy, gracze na teren); kamera tła widzi
## warstwę 1, kamera graczy warstwę 2.
##
## Co jest w 3D: geometria z mapy ASCII (`level3d.gd`), niebo, mgła głębi, księżyc; gracze jako modele z `char3d.gd` (model i broń wyjęte ze świata
## podglądu — poza liczy dalej `Char3D.update()`); wrogowie, bossowie i gniazda jako modele 3D z `enemy3d.gd` (billboardy `AnimatedSprite3D` z arkuszy HD tylko przy braku modelu); wszystkie `PointLight2D` świata
## jako światła 3D (do kilkunastu najbliższych). Pozostałe warstwy dynamiczne 2D (pociski, cząsteczki, rekwizyty, pickupy, HUD) zostają bez zmian.
## Kamera 3D jest dopasowana do Camera2D: płaszczyzna z = 0 pokrywa się z kadrem 2D (zoom, wstrząsy, „Camera zoom”).

const Layers := preload("res://scripts/layers.gd")
const Level3D := preload("res://scripts/level3d.gd")
const Atmos3D := preload("res://scripts/atmos3d.gd")
const Decal3D := preload("res://scripts/decal3d.gd")
const Forest3D := preload("res://scripts/forest3d.gd")
const Liquid3D := preload("res://scripts/liquid3d.gd")
const RockMat3D := preload("res://scripts/rockmat3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Timber3D := preload("res://scripts/timber3d.gd")
const Wetland3D := preload("res://scripts/wetland3d.gd")
const LeechWater := preload("res://scripts/leech_water.gd")
const LeechPlanks := preload("res://scripts/leech_planks.gd")
const LeechMotion := preload("res://scripts/leech_motion.gd")
const LoadCurtain := preload("res://scripts/load_curtain.gd")
const GfxReady := preload("res://scripts/gfx_ready.gd")
const Building3D := preload("res://scripts/building3d.gd")
const DamageMask := preload("res://scripts/damage_mask.gd")
const Tapes := preload("res://scripts/tapes.gd")
const Lights := preload("res://scripts/lights.gd")
## Stanowiska, przy których lokalny gracz znika z ujęcia zbliżenia (szafka, ława, konserwacja; LATHE_CLARITY_PLAN.md D6: tokarka, pracownia,
## prasa, pirotechnika) — kamera przechodzi przez miejsce pracy, postać zasłaniała maszynę.
const HIDE_ME_MODES := ["locker", "bench", "service", "lathe", "lab", "press", "pyro"]
const ImpactMarks := preload("res://scripts/impact_marks.gd")
const DigZone := preload("res://scripts/dig_zone.gd")
const DigGround := preload("res://scripts/dig_ground.gd")
const DigEntrance3D := preload("res://scripts/dig_entrance3d.gd")
const Vfx := preload("res://scripts/vfx.gd")
const Enemy3D := preload("res://scripts/enemy3d.gd")
const EnemyDefs := preload("res://scripts/enemy_defs.gd")
const EnemyFx := preload("res://scripts/enemy_fx.gd")
const StalkerWet := preload("res://scripts/stalker_wet.gd")
const VeinFx := preload("res://scripts/vein_fx.gd")                  ## Żyła: zapowiedzi, fala, wynurzenie i żar paszczy
const ResultScreen := preload("res://scripts/result_screen.gd")
const Corpse3D := preload("res://scripts/corpse3d.gd")
const MimicDecoy := preload("res://scripts/mimic_decoy.gd")
const GaitSpeed := preload("res://scripts/gait_speed.gd")
const ItemsHd := preload("res://scripts/items_hd.gd")
const HubProp := preload("res://scripts/hub_prop.gd")
const Throwables := preload("res://scripts/throwables.gd")
const Weapons := preload("res://scripts/weapons.gd")
const ShadowCasts := preload("res://scripts/shadow_casts.gd")
const MothShade := preload("res://scripts/moth_shade.gd")
const MothFx := preload("res://scripts/moth_fx.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const PartsPose := preload("res://scripts/weapon_parts_pose.gd")
const CharProps := preload("res://scripts/char_props.gd")
const Char3D := preload("res://scripts/char3d.gd")
const Parts := preload("res://scripts/parts.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Interact := preload("res://scripts/interact.gd")
const InteractMark := preload("res://scripts/interact_mark.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const HubSigns := preload("res://scripts/hub_signs.gd")
const Weather := preload("res://scripts/weather.gd")
const Dread := preload("res://scripts/dread.gd")
const WeatherClock := preload("res://scripts/weather_clock.gd")
const Backdrop3D := preload("res://scripts/backdrop3d.gd")
const Watchtower3D := preload("res://scripts/watchtower3d.gd")
const Niches3D := preload("res://scripts/niches3d.gd")
const Rockskin3D := preload("res://scripts/rockskin3d.gd")
const Rockring3D := preload("res://scripts/rockring3d.gd")
const Track3D := preload("res://scripts/track3d.gd")
const Floor3D := preload("res://scripts/floor3d.gd")
const Plaster3D := preload("res://scripts/plaster3d.gd")
const LogStep3D := preload("res://scripts/logstep3d.gd")
const HubDoor3D := preload("res://scripts/hubdoor3d.gd")
const Tarp3D := preload("res://scripts/tarp3d.gd")
const Step3D := preload("res://scripts/step3d.gd")
const Cave3D := preload("res://scripts/cave3d.gd")
const Crag3D := preload("res://scripts/crag3d.gd")
const Heap3D := preload("res://scripts/heap3d.gd")
const Falls3D := preload("res://scripts/falls3d.gd")
const Caveskin3D := preload("res://scripts/caveskin3d.gd")
const Front3D := preload("res://scripts/front3d.gd")
const RangeSim := preload("res://scripts/range3d/range_sim.gd")
const RangeDoor := preload("res://scripts/range3d/range_door.gd")
const WorldBars := preload("res://scripts/world_bars.gd")
const PriestFx := preload("res://scripts/priest_fx.gd")
const Pulse3D := preload("res://scripts/pulse3d.gd")

const PX := Level3D.PX
const FOV := 40.0
const StationShot := preload("res://scripts/station_shot.gd")
const StationState3D := preload("res://scripts/station_state3d.gd")
const StripView := preload("res://scripts/strip_view.gd")
const HorrorFx := preload("res://scripts/horror_fx.gd")
const ENEMY_MODELS_PER_FRAME := 1        ## nowe modele wrogów na klatkę poza budową mapy (`_sync_enemies`)
const ENEMY_RESCAN_EVERY := 30           ## klatki: zapasowy przegląd grup wrogów (`_sync_enemies`), poza tym tylko po dodaniu węzła z `view_info`
const OFFSCREEN_ENEMY_EVERY := 4          ## wróg poza kadrem: pełna synchronizacja co tyle klatek (rozłożona po wrogach), z zebraną deltą
const MOTH_CLEAR_PX := [4.0, 8.0, 14.0, 20.0]      ## px w dół i w bok: gdzie szukać wolnego miejsca nad gruntem (`_moth_free`)
const MOTH_CATCH_S := 0.07                ## s: w tyle model ćmy nadrabia skok celu (`_moth_place`)
const MOTH_JUMP_PX := 3.0                 ## px na klatkę 1/60 s: większy ruch celu niż ten i niż sam lot to skok; model nie nadrabia go szybciej
const MOTH_HOP := Vector2(3.4, 0.62)      ## s cyklu na szkle i jego część w siadzie; reszta to podlot
const MOTH_GLASS_R := Vector2(0.05, 0.11)       ## m od osi latarki: najbliższe i najdalsze miejsce na szkle, oprawie i broni za nią
const MOTH_TOUCH := 0.25                  ## m do szkła: dopiero tak blisko ćma siada (poza i warstwa graczy)
const MOTH_FAR_PX := 14.0                 ## px od środka gniazda: dalej śpiąca jest „odszczepieńcem”
const MOTH_ROOST_PX := 4.0                ## px w bok: tyle śpiąca odsuwa się od swojego punktu w gronie (`_moth_roost`)
var _moth_clock := 0.0                     ## s: wspólny zegar podlotów przy szkle; własny czas ćmy staje poza kadrem i fazy by się zbiły
const MOTH_SCARE := Vector3(1.3, 0.20, 0.42)       ## cios w rój: m od zabitej, w których ocalałe pryskają, i jak daleko (najmniej, najwięcej)
const MOTH_SCARE_S := 0.6                 ## s: odskok i powrót
const MOTH_FLING := 0.45                  ## m: najdalej tyle cios odrzuca zabitą w bok, każdą inaczej
var _moth_scares: Array = []              ## [miejsce [m], chwila] śmierci w roju; ocalałe obok pryskają (`_moth_scare`)
const MOTH_GLASS_A := 0.50                ## krycie poświaty szkła pod rojem (od pięciu ćm)
const MOTH_GLOW_S := 0.12                 ## s: szkło pod ćmami rozpala się i gaśnie razem z żarówką
var _moth_shades := {}                    ## id latarki 2D → cienie roju w jej snopie (moth_shade.gd)
var _moth_seats := {}                     ## gracz → siedzące na jego latarce w tej klatce (`MothShade.fit`)
var _moth_lamps := {}                     ## gracz → jego latarka w tej klatce (`_moth_lamp`)
const ENEMY_CULL_R := 3.5                ## m: promień sfery wroga przy teście kadru (`_sync_enemies`); bossowie ×3
const MAX_LIGHTS := 14
const LOOT_LIGHT_BACK := 200.0             ## px (pół kadru): o tyle dalsza liczy się znajdźka przy wyborze MAX_LIGHTS — łup nie zabiera miejsca lampie ani latarce kolegi w kadrze
const MAX_BRIEF := 6                       ## krótkie błyski (`GameLight.brief`: strzały, wybuchy, zapalniki) ponad MAX_LIGHTS
const SHADOW_LIGHTS := 5
const SHADOW_KEEP := 1                     ## histereza cieni: światło z cieniem zachowuje go, dopóki jest wśród SHADOW_LIGHTS + SHADOW_KEEP najbliższych
const BEAM_FOG_ENERGY := 6.0              ## snop latarki we mgle wolumetrycznej przy gęstości bazowej (bez pogody) — dawny, `--oldtorch`
## Latarka jak żarówka w odbłyśniku (1.7.549): jasny środek łagodnie przechodzący w słaby, szeroki rozlew do brzegu stożka
## (`spot_angle_attenuation` 3 zamiast dawnej równej plamy z ostrym brzegiem), światło słabnące z odległością jak prawdziwe (dawniej
## 0,55: plama na 15 m prawie tak jasna jak na 3 m), w powietrzu słaby snop z mgły wolumetrycznej (bez drobinek pyłu — świeciły jak świetliki). Maska odbłyśnika
## (`light_projector`) sprawdzona i odrzucona: na zrzucie z tarczą testową środek maski nie trafiał w oś światła (skała na osi zostawała ciemna).
const TORCH_ANGLE := 28.0                 ## stopnie od osi: brzeg rozlewu (rozgrywka liczy stożek 2D Lights.CONE_HALF_DEG = 24°)
const TORCH_CONE_EXP := 2.1               ## `spot_angle_attenuation`: środek wyraźnie jaśniejszy i miękki brzeg, bez oślepiania celów na osi z 3–5 m (dawniej 3,0)
const TORCH_DECAY := 0.85                 ## wykładnik spadku z odległością: zasięg 6–10 m zachowany, mniejszy skok jasności z bliska (dawniej 1,0)
const TORCH_ENERGY := 28.0                ## × energia światła 2D; ziemia 6–10 m czytelna jak dawniej, pionowi wrogowie na 3–5 m się nie przepalają
const TORCH_SPECULAR := 0.14              ## połysk latarki: bez plastikowych plam na czaszkach, skórze i skale
const TORCH_FOG_ENERGY := 0.575           ## snop we mgle na misjach: leży dokładnie na tym, co oświetla latarka, więc mocniejszy zabierał ścianom kontrast
const TORCH_FOG_DENSE := 1.15             ## jak wyżej, w kryjówce i przy pogodzie MGŁA
const OMNI_SPECULAR := 0.22               ## połysk dynamicznych świateł omni (ogień, lampy, flary): ciepły odbłysk w kałużach bez olśnień na wrogach i skrzyniach
const FOG_LIGHT_EXP := 0.8                ## światła gry w gęstszej mgle (pogoda MGŁA do ok. 10× gęstości): energia we mgle × gęstość^−wykładnik — snop dalej widać, ale się nie przepala
const LAYER_WORLD := 1                     ## warstwa wizualna terenu, lasu, wrogów
const LAYER_MOTH := 1 << 13                ## Ćma na szkle: w obrazie graczy, ale bez ich kontry, aury i rozlewu latarki, które w ciemności rozjaśniały ją na szaro
const LAYER_ACTORS := 2                    ## warstwa wizualna graczy (modele 3D)
const ACTOR_AMBIENT := 0.09                ## światło otoczenia dla modeli graczy (tylko warstwa 2)
const ACTOR_HDRI_MISSION := "res://art/world3d/hdri/kloppenheim_07.hdr"          ## Poly Haven „Kloppenheim 07": noc, pole, zachmurzenie
const ACTOR_HDRI_HUB := "res://art/world3d/hdri/debris_basement_corridor.hdr"   ## Poly Haven „Debris Basement Corridor": betonowa piwnica
const ACTOR_SKY_MEAN := 0.34               ## średnia luminancja dawnego nieba proceduralnego (po sferze): HDRI o średniej 1 × ta wartość × `ACTOR_REFLECT` = ta sama jasność odbić
const ACTOR_REFLECT := 0.22                ## jasność „nieba odbić" warstwy graczy: tyle światła odbija stal trzymanej broni (nie więcej niż widać postać)
const LAYER_REFL := 8                      ## znacznik: broń na stojaku przyjmuje odbicia z sondy kryjówki (reflection_mask)
const LAYER_CARD := 16                     ## ekrany odbić widziane tylko przez sondę (żadna kamera ich nie rysuje)
const ACTOR_LIGHT := 1.0                   ## mnożnik świateł pomocniczych graczy (kontra, wypełnienie, obrys)
const AURA_RANGE_M := 2.6                   ## zasięg aury gracza na terenie w widoku 3D [m] (w 2D: 6 m)
const PROP_Z := 0.0                         ## oś skrzyń i beczek: płaszczyzna gry (postacie stoją na nich i przez nie skaczą)
const CRATE_LIFT := Vector2(0.20, 0.30)      ## ułamki zapowiedzi rzutu: dłonie obejmują skrzynię (klip `throw`, klatka −0.74), dalej niosą ją w płaszczyźnie gry
const CRATE_LIFT_Z := Vector2(0.20, 0.45)    ## …a w głąb (z osi rekwizytów do głębi wroga) wolniej, żeby nie przeskoczyła ku kamerze
const CRATE_WAIT := 0.3                      ## s czekania po końcu chwytu na rzut (u klienta `_sync` i `visual_attack` przychodzą osobno)
const CRATE_HOLD_MAX := 0.4                  ## s najdłużej w punkcie wyrzutu, zanim obraz lotu (u klienta bufor stanów) dojdzie do dłoni
const CRATE_BLEND := Vector2(0.12, 0.3)      ## s wygaszenia różnicy dłonie → lot: w płaszczyźnie gry, w głąb
const BOULDER_BLEND := Vector2(0.12, 0.3)    ## s wygaszenia różnicy kamień w dłoni → głaz w locie: w płaszczyźnie gry, w głąb
const CRATE_DROP := 0.25                     ## s opadania na miejsce, gdy chwyt skończył się bez rzutu (zachwianie, śmierć)
const FLASH_UP_PX := 15.5                   ## wysokość źródła latarki nad stopami gracza w widoku 3D [px świata] (bark / broń)
## Poświata znajdźki (pickup.gd, światło 2D 8 px nad podłogą): w 3D wisi tuż przed przedmiotem i nad nim (przedmiot stoi na z −0,2), a nie 1 m
## przed płaszczyzną gry jak zwykłe światło — kamera patrzy lekko z góry, więc plama na ziemi bliżej kamery wypadała na ekranie POD przedmiotem
## (przedmiot oświetlony od dołu-przodu, cień w górę ściany). Zasięg bez minimum 3 m świateł omni — poświata ma otulać przedmiot, nie teren.
const PICKUP_GLOW_Z := 0.05
const PICKUP_GLOW_RANGE := Vector2(1.2, 4.0)
const OMNI_FOG_ENERGY := 0.7                ## światła omni we mgle wolumetrycznej (lampy, ogień, flary)…
const AURA_FOG_ENERGY := 0.12               ## …aura gracza…
const PICKUP_FOG_ENERGY := 0.2              ## …i poświata znajdźki: delikatna mgiełka, nie obłok jak wokół lampy
const GUIDE_FOG_ENERGY := 0.02              ## chłodne plamy przy brodzie 1.1 (`PatrolClearing`, `FordBank`): mają oświetlać grunt; z domyślną 1,0 w pogodzie MGŁA stały tam niebieskie kule 5 m
const AURA_WORLD := 1.0                    ## mnożnik energii aury gracza dla terenu (zwykłe światło omni: 4)
const AURA_ACTOR := 0.55                    ## mnożnik energii aury gracza dla modeli graczy
## Aura na modelu gracza świeci jak światło odbite od plamy na ziemi (uwaga z gry 2026-11-11: postać „naklejona”, równo i płasko jasna
## od butów po głowę, jaśniejsza niż plama pod nią): źródło nisko przy stopach i trochę ku kamerze, krótki zasięg — nogi jaśniej, głowa ciemniej.
const AURA_ACTOR_POS := Vector2(0.15, 0.55)   ## m: wysokość nad stopami i wysunięcie ku kamerze źródła aury dla modeli
const AURA_ACTOR_RANGE := 2.4                ## m: zasięg aury dla modeli (głowa ~1,8 m od źródła dostaje mało)
const AURA_ACTOR_ATT := 1.4                  ## spadek z odległością (OmniLight3D.omni_attenuation)
const AURA_BOUNCE := Color(0.80, 0.60, 0.42)  ## kolor odbicia od gruntu (ziemia, drewno), domieszany do koloru aury
const AURA_BOUNCE_K := 0.4
## Połysk aury gracza na świecie: 0 — aura to odbicie od gruntu, nie lampa. Jej odblask w tafli brodu i kałużach wypadał przy granicy
## zasięgu AURA_RANGE_M (okno zasięgu gasi światło na ostatnich centymetrach) i kończył się twardą krawędzią (1.1, kol. 20).
const AURA_SPECULAR := 0.0
## Poświata latarki na dłoniach, broni i twarzy: słabe światło przy wylocie, tylko na modele graczy (snop świeci przed siebie, nie na trzymającego)
const FLASH_SPILL := 0.35                   ## część energii światła latarki 2D
const FLASH_SPILL_RANGE := 1.1              ## m
## Kontra i otoczenie modeli graczy zależne od miejsca: pod otwartym niebem pełne (księżyc), pod dachem, skałą i w tunelu słabsze
## i cieplejsze — wcześniej niebieski obrys księżyca świecił tak samo w tunelu pod ziemią. Przejście płynne (ACTOR_SKY_T s).
const ACTOR_RIM_INDOOR := 0.5               ## mnożnik kontry postaci bez nieba nad głową
const ACTOR_RIM_INDOOR_COL := Color(0.85, 0.78, 0.68)
const ACTOR_AMB_INDOOR := 0.55              ## mnożnik otoczenia postaci bez nieba (dodatkowo głębia podziemi `depth_mult`)
const ACTOR_SKY_T := 0.5
## Plama styku pod stopami gracza (warstwa świata): postać stoi na gruncie, a nie wisi nad nim; gaśnie w skoku i w wodzie
const ACTOR_CONTACT := 0.55
const ACTOR_CONTACT_SIZE := Vector2(1.1, 0.8)
const FOG_BEGIN_M := 2.0                    ## mgła głębi: początek za płaszczyzną gry [m]
const FOG_END_M := 62.0                     ## mgła głębi: pełna gęstość [m za płaszczyzną gry]
const SHOT_Z := 0.3                         ## m: tyle przed postaciami leci pocisk (rysowany na ich tle)…
const SHOT_Z_M := 2.0                       ## …po tylu metrach lotu; przy wylocie leży w płaszczyźnie broni (`_shot_z`)
const WADE_SHOT_BLEND_M := 3.0              ## m: na tym odcinku lotu smuga pocisku brodzącego strzelca wraca z wysokości lufy modelu na tor symulacji
const ATLAS_WARM_FRAMES := 4               ## klatki ze środowiskiem kamery świata, po których `_atlas_warm` znika (atlas cieni już istnieje)
const FOG_SYM_DENS := 4.0                   ## gęstość bryły mgły (× bazowa, `_fog_dens`), od której kamera świata ma bryłę symetryczną także w kryjówce (pogoda MGŁA: ok. 9×)
const FOG_MASK_Z := 1.02                    ## płytki `_sync_fog_mask`: odległość od kamery w krotnościach płaszczyzny bliskiej
const FOG_MASK_PAD := 2.0                   ## wierszy: o tyle płytka kończy się przed kadrem gry i wychodzi poza obraz
const SectionCamera := preload("res://scripts/section_camera.gd")
const EYE_UP_M := SectionCamera.EYE_UP_M         ## wysokość oka kamery ponad środkiem kadru [m] (punkt zbiegu nad głowami postaci)
## Wysokość oka w tej klatce: EYE_UP z danych mapy (level.gd `eye_up`, kryjówka „dwa pokłady”) albo EYE_UP_M; dev `--eyeup=M` nadpisuje (zrzuty porównawcze).
var _eye_up := EYE_UP_M
const Z_BG := -60
const Z_FG := 1

var _level: Node2D
var _players: Node2D
var _vp_bg: SubViewport
var _vp_fg: SubViewport
var _world: Node3D
var _geo: Node3D                        ## świat mapy: środowisko (księżyc, kontra, błysk), węzły dokładane w grze i wersje świata z wierszy mapy (`_worlds`)
var _geo_key := ""
## Wersje świata tej mapy: klucz geometrii (`_world_key`) → stan z `_build_world` („root” = węzeł pod `_geo`). Zwykła mapa ma jedną, mapa
## z zawałem w danych (`COLLAPSE`: finał 1.1, nadawanie 1.2) dwie — przed i po — zbudowane razem pod planszą, bo budowa w chwili zawału
## zamrażała grę (1.1: 7 s). Zawał i powrót do mapy sprzed niego (wipe, ta sama misja drugi raz) tylko przełączają widoczność
## (`_use_world`, COLLAPSE_LOAD_PLAN.md E1). Do 1.7.839 zawał zwalniał wszystko pod `_geo`: do końca misji nie było księżyca, błysku
## burzy ani mgły z pogody, a powrót budował świat od nowa na oczach gracza.
var _worlds := {}
var _shown := {}                        ## stan widocznej wersji
var world_builds := 0                   ## ile razy świat powstał od zera (test: zawał i powrót niczego nie budują)
## Zasłona wczytywania (interfejs, nie świat): nowa mapa buduje się w jednej klatce przez kilka sekund (pomiar 2026-10-27, pusty profil,
## i9 + RTX 3080: 1.1 ok. 6 s, kryjówka ok. 4,4 s), a obraz stał wtedy zamrożony w pół ruchu. Teraz najpierw rysuje się czarna plansza,
## budowa idzie w następnej klatce, a plansza znika po CURTAIN_FRAMES klatkach i CURTAIN_HOLD s od budowy (doczytują się wtedy modele).
const CURTAIN_FRAMES := 3
const CURTAIN_HOLD := 0.3
var _curtain: LoadCurtain = null        ## plansza wczytywania (load_curtain.gd: treść i rysowanie; tu — kiedy wchodzi i schodzi)
var _curtain_key := ""                  ## klucz geometrii, dla której wisi zasłona (budowa w następnej klatce)
var _curtain_frames := 0
var _curtain_left := 0.0
## Pomiar jednego wczytywania (START_FLOW_PLAN.md E0): od wejścia planszy do jej zejścia — zdarzenie `load` dziennika sesji.
var _load_t0 := 0                       ## Time.get_ticks_usec() wejścia planszy; 0 = nic się nie wczytuje
var _load_from := ""                    ## skąd: poprzednia mapa albo „menu” (świata jeszcze nie było)
var _load_steps := {}                   ## krok budowy (`_build_steps`) / etap rozgrzewki („warmN”) → ms
var _load_after := 0.0                  ## ms budowy drugiej wersji świata („po zawale”), z klatkami między krokami — poza `_load_steps`
var _load_first := false                ## karta dopiero przygotowuje obraz (gfx_ready.gd): pierwsze uruchomienie albo nowy sterownik
var _load_pipes := 0                    ## licznik potoków karty (`pipelines`) przy wejściu planszy (FIRST_LAUNCH_PLAN.md E1)
var _load_frame := 0                    ## µs najdłuższej klatki pod planszą; na nowym komputerze klatka czeka na sterownik karty kilka sekund
var _load_tick := 0                     ## Time.get_ticks_usec() poprzedniej klatki pod planszą
## Bez mapy sesji świat 3D nie powstaje (START_FLOW_PLAN.md E1). Do 1.7.824 widok budował za menu domyślną mapę poziomu (1.1) pod
## planszą — ok. 8 s czarnego ekranu przy każdym uruchomieniu, a kto zaczynał w kryjówce, czekał potem drugi raz. Wstrzymanie zdejmuje
## plansza przed zmianą mapy (`pre_curtain`, host) albo mapa od serwera (`want_world`, klient). Bez planszy (zrzuty, pomiary, narzędzia
## `-s`) i w sesji (widok włączony w trakcie gry) świat buduje się od razu, jak dawniej.
var _hold := false
## Pierwsze wczytanie na tym komputerze (gfx_ready.gd, FIRST_LAUNCH_PLAN.md E2): świat pod planszą nie jest rysowany, dopóki nie stanie cały.
## Rysowany czeka w każdej klatce na shadery wszystkiego, co właśnie doszło; nierysowany zostawia je wątkom w tle i czeka raz, na końcu.
## 1.1 na nowym komputerze: 31 s zamiast 39–42 s, najdłuższa klatka 4,1 s zamiast 6 s. Na gotowej karcie nic nie daje (0,1–0,9 s dłużej),
## więc tylko wtedy, gdy plansza mówi o przygotowaniu karty.
var _blind := false
var _pre_map := ""                      ## mapa, na którą czeka plansza `pre_curtain` ("" = dowolna zmiana mapy)
## Postęp planszy (START_FLOW_PLAN.md E2): względny koszt kroków `_build_steps` w procentach budowy — mediana udziału z pomiaru
## `[V3D-BUILD]` (`--verbose`, i9 + RTX 3080, okno 1280×720, 2026-12-09) na 1.1, 1.2, 1.3, B1 i w kryjówce. Krok spoza listy waży 1;
## najlżejsze ważą co najmniej 0,3, żeby wskazówka drgnęła po każdym kroku. Kroki budowy to PROG_BUILD planszy, etapy rozgrzewki
## `_warm_stage` (w pomiarze tyle co budowa: modele wrogów, przedmiotów, stanowisk) — do PROG_WARM, reszta to trzymanie planszy (CURTAIN_HOLD).
const STEP_W := {"front": 31.0, "level": 24.0, "liquids": 8.0, "liquid_props": 8.0, "niches": 4.5, "decals": 3.0, "oil_spills": 3.0,
	"deco": 2.6, "ground_fog": 1.8, "front_edge": 1.7, "steps": 1.6, "undergrowth": 1.5, "forest_floor": 1.4, "backdrop": 1.4,
	"wade_veils": 1.1, "flash_shade": 1.0, "canopy_haze": 0.9, "forest": 0.5, "streams": 0.5, "frames": 0.3, "fog_volumes": 0.3, "caves": 0.3,
	"level_after": 3.0, "patch": 1.0}
const PROG_BUILD := Vector2(0.03, 0.6)
const PROG_WARM := 0.97
var _curtain_shot := ""                 ## dev (--curtainshot=PLIK): zrzut planszy w połowie budowy i koniec (CI obok --loadshot)
var _curtain_shot_n := 0
## Bez zasłony przy przebiegach, które robią obraz po stałym czasie: zrzuty (`--shot*`, `--view3dsave*`, narzędzia `-s tools/…`),
## pomiary `--perf*` i nagrania Movie Maker (`--write-movie`, trailer/capture.sh) — plansza trafiłaby do kadru albo pomiaru.
static var curtain_enabled := _curtain_allowed()
## Budowa świata nowej mapy pod planszą idzie krokami (`_build_steps`) — po jednym na klatkę, więc okno odbiera komunikaty systemu
## między krokami (wcześniej 4–8 s w jednej klatce: Windows mógł oznaczyć grę jako „Nie odpowiada”). W tym czasie reszta `_tick` czeka.
var _building := false
## Pierwsze klatki po budowie (plansza dalej wisi): ciężkie synchronizacje tworzą wtedy wszystkie modele naraz (1.1: wrogowie 1,5 s
## + przedmioty 1 s; kryjówka: stanowiska 2,4 s + przedmioty 1,4 s + bronie 0,8 s), więc wchodzą po jednej grupie na klatkę.
## −1 = zwykła klatka; 0…WARM_LAST = numer etapu (`_tick` kończy klatkę po grupie z tym numerem).
const WARM_LAST := 4
var _warm_stage := -1
signal _build_frame                     ## co klatkę obrazu, gdy trwa budowa; zwolniony węzeł nie wznowi już budowy (sygnał nie przyjdzie)

static func _curtain_allowed() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot") or a.begins_with("--perf") or a.begins_with("--view3dsave"):
			return false
	var engine_args := OS.get_cmdline_args()
	return not (engine_args.has("-s") or engine_args.has("--script") or engine_args.has("--write-movie"))
var _rows: Array = []                    ## wiersze bieżącej mapy (rozbryzgi od kroków: rodzaj cieczy pod stopami)
var _splash := {}                        ## id węzła (gracz / wróg) → CPUParticles3D rozbryzgu
var _drop_shaders := {}                  ## [billboard, cieniowany] → Shader kropel z podłogą (`DROP_SHADER`)
var _reeds_mat: ShaderMaterial           ## materiał trzciny przy cieczach (`Wetland3D.build_liquid_props`): uginanie przy przechodzących
var _reed_push := {}                     ## id postaci / wroga → wygładzona siła uginania 0..1
var _rustle_t := {}                      ## id → s do następnego szelestu
var _mud_mats: Array = []                ## materiały tafli błota (`LiquidTop_m_*`): odciski stóp w uniformie `prints`
var _prints := PackedVector4Array()      ## pierścień MUD_PRINTS odcisków: x, z (m), czas `_life` powstania, kierunek ±1
var _print_i := 0
var _print_last := {}                    ## id → [x ostatniego odcisku (m), strona stopy ±1]
var _water_mats: Array = []              ## materiały tafli wody (`LiquidTop_~_*`): kręgi od brodzących w uniformie `wakes`
var _wakes := PackedVector4Array()       ## pierścień Liquid3D.WAKES kręgów: x, z (m), czas `_life` powstania, siła
var _wake_i := 0
var _wake_last := {}                     ## id brodzącego → [x ostatniego kręgu (m), czas]
var _wake_air := {}                      ## id poza wodą → [y stóp (px), czas ostatniej zmiany y, szybkość opadania (px/s)]
var _waders := 0                         ## brodzący w poprzedniej klatce: tłum robi kręgi rzadziej, żeby każdy zdążył zgasnąć
var _wade := {}                          ## mapa brodzenia (`Wetland3D.wade_map`): o ile opuścić model stojący w cieczy
var _geo_t := 0.0
var _cam_a: Camera3D
var _cam_b: Camera3D
var _actor_dl: Array = []                     ## [DirectionalLight3D, energia, kolor] — kontra postaci (`_sync_actor_light`)
var _actor_sky := 1.0                         ## 0..1: niebo nad graczem (płynnie)
var _flat_aura := false                       ## dev `--flatactorlight`: dawne światło postaci (aura przed postacią, kontra stała) do porównań
var _old_torch := false                       ## dev `--oldtorch`: dawna latarka (równa plama, wolny spadek, gęsty snop) do porównań
var _spr_bg: Sprite2D
var _spr_fg: Sprite2D
var _rigs := {}                          ## Node gracza → {actor, model, gun, root}
var _mimics := {}                        ## id → Mimik z modelem wroga
var _mimic_lit := {}                     ## id Mimików, które są teraz w snopie
var _decoys := {}                        ## id Mimika → udawany gracz (mimic_decoy.gd), póki się nie zdemaskuje
var _corpses := {}                       ## id węzła zwłok 2D (corpse.gd) → [węzeł, Corpse3D, plama] (MIMIC_PLAN.md M3)
var _downed := {}                        ## id Mimika udającego powalonego kolegę → [węzeł, Corpse3D, model] (MIMIC_PLAN.md M9)
var _priest_fx := PriestFx.new()         ## światło i drobiny Kapłana (raport Kaplan-AAA etap 2)
var _enemies := {}                       ## id węzła wroga 2D → [węzeł, Enemy3D] (modele 3D wrogów; null w drugim polu = brak modelu)
var _enemy_scan := true                  ## trzeba przejrzeć grupy wrogów (`_on_node_added`, model czekający na kolejkę, zapas co ENEMY_RESCAN_EVERY)
var _no_model := {}                      ## id węzłów z grup wrogów bez modelu (rekwizyty w „enemies”) — przegląd ich pomija
var _probe_q := PhysicsRayQueryParameters2D.new()   ## jedno zapytanie promienia dla podpór stóp wrogów (bez nowego obiektu na każdą stopę)
## Zwłoki spadają na grunt (enemy3d.gd CORPSE_G): w chwili śmierci promień spod stóp w dół, w masce ruchu wroga (bryły, kładki, skrzynie)
## bez muru ognia; zaczęty w bryle trafia od razu (spadania brak). Bez gruntu w zasięgu — spada CORPSE_DROP_MAX_PX i znika w przepaści.
const CORPSE_DROP_MAX_PX := 400.0
const CORPSE_DROP_MIN_PX := 1.5          ## px: krótsza droga to stanie na gruncie (zaokrąglenia pozycji, pochyłość)
const MAX_RESTING_BODIES := 8
var _resting_ids: Array = []           ## Najstarsze leżące ciało ustępuje miejsca następnemu.
const EnemyRagdoll := preload("res://scripts/enemy_ragdoll.gd")
## Najwięcej ciał w ruchu naraz we wspólnej przestrzeni zwłok (enemy_ragdoll.gd `Space.has_room`; powalony gracz też się liczy).
## Granat w grupie 8 wrogów z pełnym ragdollem każdego ciała to 17 kl./s przez ok. 2 s (bench_corpse_crowd.gd --realtime, build z edytora);
## nadmiarowe ciała padają samym klipem śmierci i dołączają w locie, gdy któreś zastygnie.
const MAX_ACTIVE_RAGDOLLS := 4
## Najwięcej nowych ragdolli w jednej klatce (`Space.max_starts`): start to budowa i dopasowanie do skóry, ok. 3 ms na ciało w release.
## Wybuch kładący kilku wrogów naraz rozkłada starty na kolejne klatki — reszta pada klipem i dołącza w następnej z pchnięciem trafienia.
const MAX_RAGDOLL_STARTS := 2
## µs w klatce na szukanie miejsc ran (`Enemy3D.wound_budget`): po wybuchu w tłumie rany dochodzą przez kilka kolejnych klatek.
const WOUND_BUDGET := 3000
var _rag_space: EnemyRagdoll.Space     ## zwłoki 3D: kafle mapy (ściany, pomosty) i ciała do wzajemnych kolizji (`_corpse_space`)
var _estate := {}                        ## id węzła wroga 2D → stan do wykrywania zdarzeń (żyje, błysk trafienia, zapowiedź ataku)
var _fog_dens := 1.0                     ## gęstość bryły mgły względem bazowej (`_sync_weather`): MGŁA podnosi ją do ok. 10×
var fog_sym := 1                         ## bryła symetryczna kamery świata (`_sync_camera`): 0 — nigdy (dawny „shift”), 1 — na misjach, a w kryjówce w gęstej mgle, 2 — zawsze (pomiary)
var _fog_sym_on := false                 ## tryb 1: bryła mgły gęstsza niż FOG_SYM_DENS (z histerezą)
var _fog_wx := 0.0                       ## siła pogody MGŁA 0..1 (`_sync_weather`)
var _fog_mask: Array[MeshInstance3D] = []   ## czarne płytki przed kamerą świata na pasach poza kadrem gry (`_sync_fog_mask`)
var _fog_skew := 0.0                      ## bez bryły symetrycznej: mgła w punkcie Y widać tam, gdzie leży Y − skew·D (D — głębokość od kamery); pył wykopu to kompensuje
var _fog_cam_z := 0.0
var _fog_rows := 0                       ## wierszy obrazu świata ponad kadrem gry (symetryczna bryła dla mgły wolumetrycznej)
var _atlas_warm: OmniLight3D             ## światło z cieniem tuż przed kamerą świata na pierwsze klatki (`_atlas_warm_sync`); potem null
var _atlas_warm_frames := 0
var _fog_top := 0                        ## pierwszy wiersz kadru gry w obrazie świata (wycinek sprite'a świata)
var _lights := {}                        ## id światła gry (Lights.GameLight) → [światło, Light3D]
var _frames_cache := {}
var _proj := {}                          ## id pocisku 2D → [Node2D, Node3D proxy]
var _props := {}                         ## id obiektu fizycznego 2D (prop.gd) → [Node2D, Node3D bryła, czy widoczny, gdzie zniknął (drzazgi do sprzątnięcia),
var _crate_grips := {}                   ## id skrzyni 2D → [Enemy3D Wołka, postęp zapowiedzi 0..1, id wroga 2D] (WOLEK_PLAN.md W5: wizualne podniesienie bez duplikatu)
var _crate_holds := {}                   ## id skrzyni 2D → obraz skrzyni w dłoniach Wołka po końcu chwytu (etap 4, L5; `_crate_hold`): st, pos, enemy, t, thrown, off
                                         ##   węzły wraku beczki (sadza, żar), skala bryły]
var _cabinets := {}                      ## id gabloty (cabinet.gd) → {node, root, door, ghosts: [Node3D], open}
var _guns := {}                          ## id pickupu z bronią → [pickup, Node3D przegub modelu, sprite 2D, z]
var _gun_warm_t := 0.0                   ## s do następnego przeglądu ekwipunku graczy (_warm_loadouts)
var _guns_ready := false                 ## broń graczy wczytana i pocięta (plansza wczytywania na to czeka)
var _casings := {}                       ## id ciała łuski 2D → [RigidBody2D, MeshInstance3D, losowe odchylenie]
var _rain: Array = []                   ## deszcz 3D: plany bliski, środkowy i daleki (GPUParticles3D, `RAIN_PLANES`)
var _ws_lamps := {}                      ## id warsztatu → lampa nad nim (Node3D w geometrii mapy)
var _hub_signs: Array = []                ## tabliczki kryjówki (HUB_LAYOUT_PLAN.md E4): [płyta Node3D, napis Label3D, stanowisko Node2D albo null, kolumna, wiersz podłogi]
var _tarps := {}                          ## id uśpionego stanowiska → plandeka (Node3D w geometrii mapy)
const DORMANT_SIGN := Color(0.42, 0.4, 0.36)        ## napis uśpionego stanowiska: przygaszona farba
const SIGN_PAINT := Color(0.9, 0.84, 0.68)          ## napis tabliczki: kremowa farba
const SIGN_ARROW := Color(0.92, 0.66, 0.16)         ## strzałka przy pionie: żółta farba
var _globs := {}                         ## id plwociny / kwasu → [węzeł 2D, kula 3D]
var _boulders := {}                      ## id głazu Wołka → [węzeł 2D, model 3D]
var _fp := 0.0                           ## 0..1: przejście kamery do widoku z oczu gracza (oględziny broni)
var _fp_hidden: Node3D                   ## model gracza schowany na czas oględzin (do przywrócenia)
var _fp_last: Node2D                     ## ostatni gracz w oględzinach (kamera wraca od jego oczu)
var _fp_player: Node2D                   ## lokalny gracz w oględzinach (jego model jest wtedy schowany)
var _rp := 0.0                           ## 0..1: najazd kamery na drzwi strzelnicy (wejście do tunelu FPP i wyjście z niego)
var _rp_door: Node2D                     ## drzwi strzelnicy, na które najeżdża kamera (range_door.gd)
var _rp_player: Node2D                   ## lokalny gracz na strzelnicy (jego model znika, gdy kamera przez niego przechodzi)
const RP_TIME := 0.6                     ## s — najazd na drzwi (range_view.IN_T kończy go czernią)
const RP_Z := 1.1                        ## m — oko przed płaszczyzną gry: drzwi w tylnej ścianie wypełniają kadr
var _fp_item: Node                       ## broń na stojaku oglądana teraz albo przed chwilą (obraca się i ma własne światła)
var _fp_lights: Array = []               ## światło kluczowe i kontra oględzin (SpotLight3D)
var _sp := 0.0                           ## 0..1: najazd kamery na stół stanowiska warsztatu (R1, WORKSHOP_IMMERSION_PLAN.md)
var _sp_station: Node2D                  ## stanowisko otwartego panelu albo ostatnie (kamera z niego odjeżdża po zamknięciu)
var _sp_band := Vector2.ZERO             ## pas ekranu wolny od karty (workshop_ui.gd `focus_band`), zapamiętany na odjazd
var _sp_expo := 1.0                      ## bieżący mnożnik ekspozycji zbliżenia stanowiska (`_station_exposure`)
var _sp_over := 1.0                      ## bieżący mnożnik wiszącej lampy nad stanowiskiem podczas zbliżenia (`_station_overhead`)
var _sp_over_id := 0                     ## id stanowiska, którego lampa wisząca jest przygaszona zbliżeniem
var _sp_work := 0.0                      ## 0..1: ujęcie trybu pracy (czyszczenie na stole konserwacji, SERVICE_WORK_PLAN.md E1)
var _strip_dof: CameraAttributesPractical ## głębia ostrości przy broni rozłożonej na części (`_strip_shot`)
var _sp_light: SpotLight3D               ## lampa robocza nad stołem — zapala się z najazdem
var _ws_ui: Node                         ## panel stanowisk (grupa „workshop_ui”)
const SP_LIGHT := 0.8                    ## jasność lampy roboczej przy pełnym najeździe
var _rack_probe: ReflectionProbe         ## sonda odbić przy stojakach kryjówki
var _dots_mi: MeshInstance3D             ## świecące punkty (lampki, diody, oczy w mroku) i znaczniki na podłodze — jedna siatka
var _hid2d: Array = []                   ## węzły 2D schowane przez `self_modulate` (do przywrócenia w widoku 2D)
var _worldfx := {}                       ## id obiektu → {"src", "nodes": [węzły 3D], …} (dym generatora, tablica wyników)
## Węzły z main.gd szukane po nazwie (`_named_node`): nazwa → [węzeł, klatka ostatniego szukania].
var _named := {}
const NAMED_RETRY_FRAMES := 30
var _surf_t := 0.0                       ## do następnego odświeżenia tekstur z rysunkiem 2D [s]
var _nestfx := {}                        ## id gniazda → [węzeł 2D, żar 3D]
var _ring_mi: MeshInstance3D             ## wiązki leczenia Kapłana (jedna siatka na wszystkie)
var _alarmfx := {}                       ## id wroga → kula fali alarmu (pulse3d.gd)
var _telefx := {}                        ## id Kapłana → kula zapowiedzi jego fali (sonar o stałym zasięgu)
var _shieldfx := {}                      ## id Podsłuchacza → [bańka pola, s od krzyku, s od opadnięcia (−1 — pole stoi), ostatni `hit_seq`, s do końca kręgu, s do końca pola, ostatnia jasność, `resets`]
var _screamfx := {}                      ## id gracza → kula fali krzyku (pulse3d.gd)
var _sonar: MeshInstance3D               ## fala skanera „Sowa” lokalnego gracza (pulse3d.gd)
var _scan_marks: MeshInstance3D          ## romby znajdziek i pudła wrogów bez modelu na skanerze
var _scan_mk := Pulse3D.Marks.new()
var _scan_labels: Array = []             ## napisy głębokości cennych znajdziek na skanerze (K2), pula Label3D
var _xray := {}                          ## id wroga 2D → [model 3D, siatki z nakładką prześwietlenia, materiał] (skaner)
var _xray_mat: Array[ShaderMaterial] = []   ## [spokojny, zagrożenie]
var _leechfx := {}                       ## id Pijawki → [węzeł 2D, korzeń 3D ze znacznikiem kwasu, woda areny (leech_water.gd), faza kropli kwasu]
var _lampfx := {}                        ## id lampy → [węzeł 2D, poświata żarówki]
var _winfx := {}                         ## id okna (window_glass.gd) → [węzeł 2D, model, szyba, resztki szkła]
var _bossfx := {}                        ## id Żyły → [węzeł 2D, `VeinFx`]
var _vein_gate3d: Node3D                  ## brama z korzeni hali Żyły (level.gd `vein_gate_closed`)
var _vein_gate_k := 0.0                   ## 0 = korzenie w ziemi, 1 = brama zamknięta (wzrost w VEIN_GATE_GROW s)
const VEIN_GATE_GROW := 0.4
var _mine_dust: Array = []               ## pył finału kopalni: [drobny pył, strużki] (CPUParticles3D)
var _mine_dust_key := Vector2i(-999, -999)   ## kafel kamery, dla którego wyznaczono punkty stropu
var _rain_open := 0.0                    ## 0..1: gracz jest nad poziomem podziemi (deszcz widać)
var _roof_key := "?"                     ## mapa, dla której policzono wysokości dachów
var _rain_splash: GPUParticles3D         ## plusk kropel na poziomych powierzchniach pod niebem (`SPLASH_PROCESS`)
var _leaves: GPUParticles3D              ## liście i igliwie niesione wiatrem (W3)
var _roof_tex: ImageTexture              ## wysokość wierzchu pierwszej bryły w kolumnie (deszcz, plusk, mokry świat, kręgi na wodzie, mgła przy gruncie)
var _fog_drift := Vector3.ZERO           ## dryf ławic mgły (W7) — narasta z wiatrem pogody
var _wet := -1.0                         ## mokry świat 0..1 wysłany do `weather_wet` (−1 — jeszcze nie)
var _rain_g := -1.0                      ## siła deszczu wysłana do `weather_rain` (kręgi na wodzie)
var _char_wet := {}                      ## id gracza → przemoczenie stroju 0..1 (char3d.gd `set_rain_wet`)
var _fog_scale := 1.0                    ## skala renderu świata przy bryle symetrycznej mgły (W7: pas nad kadrem bez dodatkowej pamięci)
var _wind_push := Vector3.ZERO           ## przyspieszenie boczne dymu od wiatru pogody [m/s²] (W3)
static var dev_bolt := false             ## dev (--shotbolt): kanał pioruna stale widoczny przy `--shotflash` (zrzuty)
var _sky_drift := Vector2.ZERO           ## przesunięcie chmur nieba (narasta z wiatrem pogody, `SKY_WIND`)
var _blood: Array = []                   ## kałuże krwi: [MeshInstance3D, promień docelowy, promień bieżący, wiek]
var _blood_shader: Shader
var _burn := {}                          ## id węzła 2D (plama ognia, płonące ciało, chmura dymu) → [węzeł, Node3D, rodzaj, koniec]
var _fires := {}                         ## id flary 2D → [węzeł, Node3D ognia, rodzaj, pierścień strefy albo null]
var _drawn := {}                         ## id węzła rysowanego kodem (radiostacja, mur) → [węzeł 2D, Node3D]
var _damage_shader: Shader = null        ## wspólna nakładka masek uszkodzeń (`damage_mask.gd`)
var _span: Array = []                    ## trasa drezyny (_rail_span)
var _span_map := ""
var _item_tuned := {}                    ## nazwy modeli z już dostrojonymi materiałami
var _item_scenes := {}                   ## nazwa przedmiotu → PackedScene modelu 3D albo null
var _item_pending := {}                  ## nazwa przedmiotu → ścieżka: model wczytuje się w tle (`_item_ready`)
var _items := {}                         ## id sprite'a przedmiotu HD → [Sprite2D, MeshInstance3D, materiał, z, ukryte węzły 2D]
var _cache_piles := {}                   ## id sprite'a skrzyni z mapy → klucze broni, z których zbudowano jej stertę (_build_cache_pile)
var _scan_t := 0.0
var _spawn_burst_until := 2.0           ## s `_life`: do tej chwili modele wrogów powstają bez limitu (start widoku, nowa mapa)
var _life := 0.0
var _saved := false
var _imark: Control                        ## znacznik celu [E] (interact_mark.gd) w warstwie ekranu `_bars_layer`
var ekey_force := {}                          ## dev: nadpisanie oferty celu dla zrzutów znacznika (tools/shot_interact_key.gd)
var _imark_src: Node = null                ## cel, dla którego zebrano siatki modelu (`_target_box`)
var _imark_meshes: Array = []              ## MeshInstance3D modeli tego celu
var _imark_scan := 0.0                     ## s do ponownego szukania modelu, gdy go nie ma (zwłoki, otwór) albo jest w drodze
var label_fade := 1.0                     ## 1 = paski i plakietki nad postaciami widoczne; gasną w widoku z oczu (oględziny, strzelnica)
var _bars_layer: CanvasLayer              ## warstwa ekranu z paskami życia i plakietkami (world_bars.gd), tuż pod HUD-em

func setup(level: Node2D, players: Node2D) -> void:
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)
	_enemy_scan = true
	_probe_q.collision_mask = Layers.WORLD
	_level = level
	_players = players
	name = "View3D"
	if level.has_signal("map_changed"):
		level.connect("map_changed", func(_id: String) -> void: clear_marks())     # ślady poprzedniej mapy nie przechodzą na następną
	if level.has_signal("world_cleared"):
		level.connect("world_cleared", clear_marks)                                  # wipe i nowa misja na tej samej mapie
	_vp_bg = SubViewport.new()
	_vp_bg.name = "VpWorld"
	_vp_bg.transparent_bg = false
	_vp_bg.msaa_3d = Viewport.MSAA_2X
	_vp_bg.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp_bg)
	_vp_fg = SubViewport.new()
	_vp_fg.name = "VpActors"
	_vp_fg.transparent_bg = true
	_vp_fg.msaa_3d = Viewport.MSAA_2X
	_vp_fg.world_3d = _vp_bg.world_3d                     # ten sam świat 3D: wspólne światła i cienie
	_vp_fg.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp_fg)
	SessionLog.watch_viewports([_vp_bg, _vp_fg])              # czas GPU świata i graczy w próbkach `perf` dziennika sesji
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--curtainshot="):
			_curtain_shot = a.substr("--curtainshot=".length())
	_hold = curtain_enabled and not NoiseMgr.has_network()
	if _hold:
		_vp_bg.render_target_update_mode = SubViewport.UPDATE_DISABLED     # menu i lobby zasłaniają obraz: pusty świat nie musi się rysować
		_vp_fg.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_apply_render_scale()
	Settings.changed.connect(_apply_render_scale)
	_world = Node3D.new()
	_world.name = "World"
	_vp_bg.add_child(_world)
	_cam_a = Camera3D.new()
	_cam_a.fov = FOV
	_cam_a.near = 0.3
	_cam_a.far = 160.0
	# las ma dodatkową warstwę (światło `MoonRim` tylko na nim); cienie roju: do mapy cieni trafia tylko to, czego warstwę widzi kamera
	_cam_a.cull_mask = LAYER_WORLD | Level3D.LAYER_FOREST | MothShade.LAYERS
	_cam_a.current = true
	_vp_bg.add_child(_cam_a)
	# Mgła wolumetryczna Godota (fog.cpp) wiąże atlas cieni świateł w zestawie uniformów raz, przy tworzeniu swoich buforów, i odtwarza go
	# dopiero, gdy przestanie być ważny. Atlas cieni viewportu powstaje leniwie, przy pierwszym świetle z cieniem: mgła utworzona wcześniej
	# (start mapy przed zapaleniem latarki) dostawała czarną teksturę zastępczą i nie brała cieni snopu ani lamp, dopóki jej bufory nie powstały
	# od nowa (zmiana rozmiaru viewportu). Maleńkie światło z cieniem tuż przed kamerą (w jego zasięgu nic nie ma) tworzy atlas w pierwszej
	# klatce, zanim kamera dostanie środowisko z mgłą; potem znika, a atlas zostaje. Odtworzenie buforów mgły w trakcie gry dawało mignięcie
	# (jasność mgły spadała do ok. 40% na kilka klatek), więc atlas musi być pierwszy.
	_atlas_warm = OmniLight3D.new()
	_atlas_warm.name = "ShadowAtlasWarm"
	_atlas_warm.position = Vector3(0.0, 0.0, -1.5)
	_atlas_warm.omni_range = 0.3
	_atlas_warm.light_energy = 0.001
	_atlas_warm.light_volumetric_fog_energy = 0.0
	_atlas_warm.light_cull_mask = LAYER_WORLD
	_atlas_warm.shadow_enabled = true
	_cam_a.add_child(_atlas_warm)
	# sylwetka i poświata szkła roju (`_moth_shade`) rysują się w tych klatkach raz, żeby ich shadery nie powstawały przy pierwszej ćmie na latarce
	var ms := _moth_shade_make(_atlas_warm)
	ms.position = Vector3(0.0, 0.0, 0.2)
	ms.fit(ms.position, Vector3.RIGHT, TORCH_ANGLE, [PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 1.0])])
	_cam_b = Camera3D.new()
	_cam_b.fov = FOV
	_cam_b.near = 0.3
	_cam_b.far = 160.0
	_cam_b.cull_mask = LAYER_ACTORS | LAYER_MOTH | Front3D.LAYER_FRONT | Front3D.LAYER_WALL | Front3D.LAYER_TREE   # pierwszy plan (front3d.gd) w obrazie graczy: przed nimi z testem głębi
	_cam_b.current = true
	_vp_fg.add_child(_cam_b)
	_new_geo()
	Settings.changed.connect(_apply_brightness)
	Settings.changed.connect(func() -> void: Front3D.apply_settings(Settings.front_idx, Settings.quality_idx == 0))
	# szczątki wczytane z góry: przy pierwszym zabójstwie w sesji modele (z teksturami) wczytywały się synchronicznie — przestój ok. 0,3–0,4 s
	for names in GIB_MODELS:
		for gn in names:
			Level3D.model_mesh(String(gn))
	# światło tylko dla graczy (warstwa 2): prawie sama kontra (dwa światła zza postaci) — obrys czytelny w ciemności, a bryłę modeluje światło sceny
	# (aura, latarka, flara, ognisko), więc postać nie świeci własnym światłem
	for spec in [[Vector3(-0.35, -0.6, -0.7), Color(0.9, 0.88, 0.8), 0.14], [Vector3(0.25, -0.35, 0.9), Color(0.72, 0.82, 1.0), 0.85], [Vector3(-0.6, -0.15, 0.75), Color(0.6, 0.7, 1.0), 0.35]]:
		var dl := DirectionalLight3D.new()
		dl.basis = Basis.looking_at(spec[0], Vector3.UP)
		dl.light_color = spec[1]
		dl.light_energy = float(spec[2]) * ACTOR_LIGHT
		dl.light_cull_mask = LAYER_ACTORS | Front3D.LAYER_FRONT       # kontra postaci rysuje też krawędź rur pierwszego planu
		dl.light_volumetric_fog_energy = 0.0               # mgła wolumetryczna nie zna masek warstw — kontra postaci nie może jej rozświetlać
		dl.layers = LAYER_WORLD | LAYER_ACTORS             # Forward+: kamera odcina też same światła maską warstw — światło musi być widoczne dla obu kamer
		_world.add_child(dl)
		_actor_dl.append([dl, dl.light_energy, dl.light_color])
	_flat_aura = "--flatactorlight" in OS.get_cmdline_user_args()
	_old_torch = "--oldtorch" in OS.get_cmdline_user_args()
	_spr_bg = Sprite2D.new()
	_spr_bg.name = "WorldImage"
	_spr_bg.z_index = Z_BG
	_spr_bg.texture = _vp_bg.get_texture()
	_spr_bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_spr_bg.material = Lights.unshaded()                      # bez mnożenia przez CanvasModulate „ciemności” 2D (3D ma własne światło)
	add_child(_spr_bg)
	_spr_fg = Sprite2D.new()
	_spr_fg.name = "ActorsImage"
	Vfx.view3d = self
	_spr_fg.z_index = Z_FG
	_spr_fg.texture = _vp_fg.get_texture()
	_spr_fg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_spr_fg.material = Lights.unshaded()                      # bez mnożenia przez CanvasModulate „ciemności” 2D (3D ma własne światło)
	add_child(_spr_fg)
	# paski życia i plakietki nad postaciami: osobna warstwa ekranu nad efektami obrazu (winieta, aberracja), tuż pod HUD-em
	_bars_layer = CanvasLayer.new()
	_bars_layer.name = "WorldBars"
	var bars := WorldBars.new()
	bars.view = self
	_bars_layer.add_child(bars)
	_attach_bars.call_deferred()

# ---------------------------------------------------------------- cykl życia

## Warstwa pasków w głównej scenie (rodzic widoku) tuż przed warstwą HUD-u „UI”: nad winietą i aberracją, pod interfejsem.
func _attach_bars() -> void:
	var host := get_parent()
	if host == null or _bars_layer == null or not is_instance_valid(_bars_layer):
		return
	host.add_child(_bars_layer)
	var ui := host.get_node_or_null("UI")
	if ui != null:
		host.move_child(_bars_layer, ui.get_index())

func _free_bars() -> void:
	if _bars_layer != null and is_instance_valid(_bars_layer):
		_bars_layer.queue_free()
	_bars_layer = null

## Punkt świata 3D → współrzędne warstwy ekranu (jednostki okna, jak HUD): kamera świata → piksel obrazu 3D → sprite tego obrazu
## w świecie 2D → przekształcenie płótna (Camera2D). Punkt za kamerą: NAN.
func screen_point(p: Vector3) -> Vector2:
	if _cam_a == null or _cam_a.is_position_behind(p):
		return Vector2(NAN, NAN)
	var px := _cam_a.unproject_position(p)
	var mid := _spr_bg.region_rect.get_center() if _spr_bg.region_enabled else Vector2(_vp_bg.size) * 0.5     # środek kadru gry w obrazie świata
	return get_viewport().get_canvas_transform() * (_spr_bg.global_transform * (px - mid))

## Wrogowie, bossowie i gniazda z modelami: pary [węzeł 2D, Enemy3D albo null] (world_bars.gd).
func bar_targets() -> Array:
	return _enemies.values()

## Char3D gracza, którego model stoi w scenie (z kośćmi do czubka głowy), albo null.
func player_model(p: Node) -> Node:
	return p.get("c3d") if _rigs.has(p) else null

## Zmiana języka w czasie gry (menu pauzy): napisy grafiti na ścianach po polsku albo po angielsku (`Decal3D.relocalize_decals`).
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		Decal3D.relocalize_decals()
		Rockskin3D.relocalize()

func _exit_tree() -> void:
	_free_bars()
	GunModel.drain()                                   # wczytywanie broni w tle odebrane przed zamknięciem (inaczej wyciek przy wyjściu)
	Cave3D.finish()                                    # to samo dla siatek jaskini liczonych w tle
	for nm in _item_pending.keys():
		_item_scene(String(nm))                            # to samo dla modeli przedmiotów

func release() -> void:
	Vfx.view3d = null
	_free_bars()
	if _fp_hidden != null and is_instance_valid(_fp_hidden):
		_fp_hidden.visible = true
	for ci in [_level, _players]:
		if ci is CanvasItem:
			(ci as CanvasItem).modulate.a = 1.0
	for id in _proj.keys():
		var pr: Array = _proj[id]
		if is_instance_valid(pr[0]):
			(pr[0] as CanvasItem).self_modulate = Color.WHITE
	_proj.clear()
	for id in _props.keys():
		var pp: Array = _props[id]
		if is_instance_valid(pp[0]):
			(pp[0] as CanvasItem).modulate = Color.WHITE
	_props.clear()
	_crate_holds.clear()
	for id in _drawn.keys():
		if is_instance_valid(_drawn[id][0]):
			(_drawn[id][0] as CanvasItem).modulate = Color.WHITE
	_drawn.clear()
	_fires.clear()
	for h2 in _hid2d:
		if is_instance_valid(h2):
			(h2 as CanvasItem).self_modulate = Color.WHITE
	_hid2d.clear()
	for id in _worldfx.keys():
		for wn in _worldfx[id]["nodes"]:
			if is_instance_valid(wn):
				(wn as Node).queue_free()
	_worldfx.clear()
	for id in _nestfx.keys():
		if is_instance_valid(_nestfx[id][1]):
			(_nestfx[id][1] as Node).queue_free()
	_nestfx.clear()
	for tab in [_globs, _boulders, _bossfx, _leechfx, _lampfx]:
		for id in tab.keys():
			if is_instance_valid(tab[id][0]):
				(tab[id][0] as CanvasItem).self_modulate = Color.WHITE
			if is_instance_valid(tab[id][1]):
				(tab[id][1] as Node).queue_free()
		tab.clear()
	for dp in _mine_dust:
		if is_instance_valid(dp):
			(dp as Node).queue_free()
	_mine_dust.clear()
	_mine_dust_key = Vector2i(-999, -999)
	for id in _burn.keys():
		if is_instance_valid(_burn[id][0]) and String(_burn[id][2]) != "host":
			(_burn[id][0] as CanvasItem).self_modulate = Color.WHITE
	_burn.clear()
	for id in _casings.keys():
		if is_instance_valid(_casings[id][0]):
			(_casings[id][0] as CanvasItem).modulate = Color.WHITE
		if is_instance_valid(_casings[id][1]):
			(_casings[id][1] as Node).queue_free()
	_casings.clear()
	_guns.clear()
	for id in _items.keys():
		var itv: Array = _items[id]
		var hid: Array = itv[4]
		if not hid.is_empty() and is_instance_valid(hid[0]):
			(hid[0] as CanvasItem).self_modulate = Color.WHITE
		for k in range(1, hid.size()):
			if is_instance_valid(hid[k]):
				(hid[k] as CanvasItem).visible = true
	_items.clear()
	for p in _rigs.keys():
		_release_rig(p)
	_rigs.clear()
	for id in _enemies.keys():
		var pr: Array = _enemies[id]
		if is_instance_valid(pr[0]):
			for c in (pr[0] as Node).get_children():
				if c is AnimatedSprite2D:
					(c as AnimatedSprite2D).self_modulate = Color.WHITE
		if pr[1] != null and is_instance_valid(pr[1]):
			(pr[1] as Node).queue_free()
	_enemies.clear()
	_estate.clear()
	_resting_ids.clear()
	_rag_space = null
	_corpses.clear()
	queue_free()

## Dev (--perf): łączny czas `_process` widoku 3D w µs — synchronizacja świata 3D z symulacją 2D to praca wątku głównego, której nie ma
## w trybie headless (dev/dev_perf.gd zeruje i dzieli przez liczbę klatek w wierszu [PERF]).
static var stat_usec := 0
static var stat_near := 0                ## dev (--perf): wrogowie w promieniu kamery, zliczani co klatkę
static var stat_screen := 0              ## dev (--perf): z nich w kadrze

func _process(delta: float) -> void:
	if _load_t0 != 0:
		_load_frame_mark()
	if _curtain_shot != "" and curtain_up() and _curtain.progress() >= 0.5:
		_curtain_shot_n += 1
		if _curtain_shot_n >= 3:                         # plansza z tym postępem jest już narysowana w poprzedniej klatce
			get_viewport().get_texture().get_image().save_png(_curtain_shot)
			print("[CURTAIN-SHOT] %s (%.0f%%)" % [_curtain_shot, _curtain.progress() * 100.0])
			_curtain_shot = ""
			Audio.quit_game()
	if _building:
		_build_frame.emit()
	var t0 := Time.get_ticks_usec()
	var before: Dictionary = stat_parts.duplicate() if OS.is_stdout_verbose() else {}
	var warm_before := _warm_stage
	_crowd_kept = false
	_crowd_keep = true
	_tick(delta)
	_crowd_keep = false
	var us := Time.get_ticks_usec() - t0
	if warm_before >= 0 and _load_t0 != 0:
		var wk := "warm%d" % warm_before
		_load_steps[wk] = float(_load_steps.get(wk, 0.0)) + us / 1000.0
	stat_usec += us
	SessionLog.v3d_us += us
	if us > 20000 and OS.is_stdout_verbose():
		# dev (--verbose): wolna klatka widoku 3D z najdroższymi częściami — obok [SPIKE-MARK] z dziennika sesji
		var d := {}
		for k in stat_parts:
			d[k] = int(stat_parts[k]) - int(before.get(k, 0))
		var keys := d.keys()
		keys.sort_custom(func(a, b) -> bool: return d[a] > d[b])
		print("[V3D-SLOW] %.0f ms: " % (us / 1000.0), ", ".join(keys.slice(0, 4).map(func(k) -> String: return "%s %.0f" % [k, d[k] / 1000.0])))

## Widoczne węzły grupy „enemies” (wrogowie, skrzynie, beczki), jeden przegląd na klatkę: pierwszy plan, trzcina, ślady, kręgi i krzyki robiły go
## każde osobno, a na mapie jest ponad 120 takich węzłów. Poza `_tick` (testy) lista jest zawsze świeża.
func _crowd() -> Array:
	if _crowd_kept:
		return _crowd_seen
	var out := []
	for n in get_tree().get_nodes_in_group("enemies"):
		var b := n as Node2D
		if b != null and b.is_visible_in_tree():
			out.append(b)
	_crowd_seen = out
	_crowd_kept = _crowd_keep
	return out

var _crowd_seen := []
var _crowd_kept := false
var _crowd_keep := false                 ## trwa `_tick`: przegląd wystarczy na całą klatkę

## Dev (--perf): czas części `_tick` w µs (klucz = nazwa `_sync_*` bez przedrostka); dev/dev_perf.gd drukuje najdroższe w wierszu [PERF-V3D].
static var stat_parts := {}

func _tp(part: String, t0: int) -> int:
	var t := Time.get_ticks_usec()
	stat_parts[part] = int(stat_parts.get(part, 0)) + t - t0
	return t

func _tick(delta: float) -> void:
	if _level == null or not is_instance_valid(_level):
		return
	# bez sesji sieciowej widać menu główne albo lobby, a `_level` to tylko domyślna mapa pod spodem
	SessionLog.frame(delta, String(_level.get("map_id")) if NoiseMgr.has_network() else "menu", curtain_up())
	_gun_warm_t -= delta
	if _gun_warm_t <= 0.0:
		_guns_ready = _warm_loadouts()
		_gun_warm_t = 1.0 if _guns_ready else 0.0
	if GunModel.pending():
		GunModel.poll()
	_life += delta
	if _life > 3.0 and "--view3dtoggle" in OS.get_cmdline_user_args():
		release()                                       # dev: sprawdzenie, że wyłączenie przywraca obraz 2D
		return
	if _life > 2.5 and not _saved:
		for ar in OS.get_cmdline_user_args():
			if ar.begins_with("--view3dsave="):                 # dev: zapis obrazu warstwy graczy (PNG z alfą) do oceny jasności modeli
				_saved = true
				_vp_fg.get_texture().get_image().save_png(ar.substr(13))
			elif ar.begins_with("--view3dsavebg="):                 # dev: zapis obrazu świata 3D (bez interfejsu i warstw 2D) — ocena materiałów w nocnym oświetleniu
				_saved = true
				_vp_bg.get_texture().get_image().save_png(ar.substr("--view3dsavebg=".length()))
	if _hold:
		return                                            # menu / lobby bez sesji: świat powstanie dopiero dla mapy sesji (E1)
	_tick_curtain(delta)
	_destr_warm_sync()
	var tp := Time.get_ticks_usec()
	_sync_camera()
	_front_tick(delta)
	tp = _tp("camera", tp)
	_geo_t -= delta
	var pre := _curtain_key == PRE_CURTAIN_KEY and curtain_up()
	if _geo_t <= 0.0 or pre:
		_geo_t = 0.25
		_sync_geometry()
		tp = _tp("geometry", tp)
		if _curtain_key != _geo_key and curtain_up():
			if _curtain_key == PRE_CURTAIN_KEY:
				_pre_curtain_t -= delta
				if _pre_curtain_t <= 0.0:                 # zmiana mapy nie przyszła: plansza schodzi
					_curtain.close(false)
					_curtain_key = _geo_key
					_pre_map = ""
					_load_t0 = 0
					if _geo_key == "" and not NoiseMgr.has_network():
						_hold_world()                         # sesja nie ruszyła: z powrotem menu bez świata
			return                                        # klatka zasłony: lekka, żeby plansza pojawiła się od razu (wrogowie i przedmioty w następnej)
	if _building:
		return                                            # świat nowej mapy jeszcze się buduje (kroki pod planszą)
	var warm := _warm_stage
	if warm >= 0:
		_warm_stage = warm + 1 if warm < WARM_LAST else -1
		if curtain_up():
			_curtain.set_progress(lerpf(PROG_BUILD.y, PROG_WARM, float(warm + 1) / float(WARM_LAST + 1)))
	_sync_decoys(delta)
	_sync_rigs()
	tp = _tp("rigs", tp)
	_sync_enemies(delta)
	_sync_lurker(delta)
	_sync_corpses()
	_sync_downed()
	_sweep_decoys()
	tp = _tp("enemies", tp)
	if warm == 0:
		return
	_sync_reeds(delta)
	tp = _tp("reeds", tp)
	_sync_mud_prints()
	_sync_wakes()
	tp = _tp("mud_prints", tp)
	_sync_projectiles()
	tp = _tp("projectiles", tp)
	_sync_props(delta)
	tp = _tp("props", tp)
	_sync_dig_zones()
	_tick_dig_dust(delta)
	_tick_dig_drips(delta)
	_sync_damp(delta)
	_sync_items()
	_sync_loot_glints()
	_sync_interact_mark(delta)
	tp = _tp("items", tp)
	if warm == 1:
		return
	_build_rails()
	_sync_drawn()
	_sync_doors()
	tp = _tp("drawn", tp)
	_sync_launch_doors()
	tp = _tp("launch_doors", tp)
	_sync_range_doors()
	tp = _tp("range_doors", tp)
	_sync_hub_props()
	tp = _tp("hub_props", tp)
	if warm == 2:
		return
	_sync_station_props()
	_sync_station_state(delta)
	tp = _tp("station_props", tp)
	if warm == 3:
		return
	_sync_world_notes()
	tp = _tp("world_notes", tp)
	_sync_guns()
	tp = _tp("guns", tp)
	_sync_cabinets(delta)
	tp = _tp("cabinets", tp)
	_sync_fires()
	tp = _tp("fires", tp)
	_sync_weapon_fx()
	tp = _tp("weapon_fx", tp)
	_sync_casings()
	_tick_dropped_mags(delta)
	tp = _tp("casings", tp)
	_sync_burning()
	tp = _tp("burning", tp)
	_sync_blood(delta)
	tp = _tp("blood", tp)
	_sync_drag_trails()
	tp = _tp("drag_trails", tp)
	_sync_weather(delta)
	_sync_moon_depth()
	tp = _tp("weather", tp)
	_sync_mine_dust()
	tp = _tp("mine_dust", tp)
	_sync_globs(delta)
	tp = _tp("globs", tp)
	_sync_boulders(delta)
	tp = _tp("boulders", tp)
	_sync_boss_fx(delta)
	_sync_vein_gate(delta)
	tp = _tp("boss_fx", tp)
	_sync_leech_fx(delta)
	tp = _tp("leech_fx", tp)
	_sync_lamps()
	_sync_windows()
	tp = _tp("lamps", tp)
	_sync_nests()
	tp = _tp("nests", tp)
	_sync_enemy_rings()
	tp = _tp("enemy_rings", tp)
	_sync_screams()
	_sync_scanner()
	tp = _tp("pulses", tp)
	_sync_world_fx(delta)
	tp = _tp("world_fx", tp)
	# widok z oczu gracza: jego własny model znika z kadru (stałby tuż przed kamerą) i wraca, gdy kamera odjeżdża
	var hide_me: Node3D = null
	if _fp > 0.35 and _fp_last != null and is_instance_valid(_fp_last) and _rigs.has(_fp_last):
		hide_me = _rigs[_fp_last].get("actor") as Node3D
	elif _rp > 0.35 and _rp_player != null and is_instance_valid(_rp_player) and _rigs.has(_rp_player):
		hide_me = _rigs[_rp_player].get("actor") as Node3D          # najazd na drzwi strzelnicy: kamera przechodzi przez miejsce postaci
	elif _sp > 0.35 and _sp_station != null and is_instance_valid(_sp_station) and String(_sp_station.get("mode")) in HIDE_ME_MODES:
		# szafka (LOCKER_PLAN.md L1): jedyna postać na ekranie to podgląd w karcie — lokalny gracz znika z ujęcia szafki (koledzy go widzą);
		# montaż na ławie (SERVICE_WORK_PLAN.md E5): ujęcie 3/4 na imadło przechodzi przez miejsce pracy — postać zasłaniała broń;
		# stół konserwacji (SERVICE_CLARITY_PLAN.md K1): ujęcie karty 3/4 na płótno — tak samo; tokarka, pracownia, prasa i pirotechnika
		# (LATHE_CLARITY_PLAN.md L1, D6): ujęcie od frontu przechodzi przez miejsce pracy — postać stała tuż przed maszyną
		for p in _rigs.keys():
			if is_instance_valid(p) and p.get("is_bot") == false and (p as Node).is_multiplayer_authority():
				hide_me = _rigs[p].get("actor") as Node3D
	if _fp_hidden != null and is_instance_valid(_fp_hidden) and _fp_hidden != hide_me:
		_fp_hidden.visible = true
	_fp_hidden = hide_me
	if _fp_hidden != null and is_instance_valid(_fp_hidden):
		_fp_hidden.visible = false
	_scan_t -= delta
	if _scan_t <= 0.0 or Lights.GameLight.lit:
		_scan_t = 0.5
		_scan_lights()
		tp = _tp("scan_lights", tp)
	_sync_lights()
	_sync_actor_light(delta)
	_atlas_warm_sync()
	tp = _tp("lights", tp)
	_sway_lamps(delta)

## `_atlas_warm` znika po ATLAS_WARM_FRAMES klatkach, w których kamera świata ma już środowisko (mgła powstała przy istniejącym atlasie).
func _atlas_warm_sync() -> void:
	if _atlas_warm == null:
		return
	if _cam_a.environment != null:
		_atlas_warm_frames += 1
	if _atlas_warm_frames >= ATLAS_WARM_FRAMES:
		_atlas_warm.queue_free()
		_atlas_warm = null

# ---------------------------------------------------------------- kamera i obraz

## Rozmiar viewportów świata i graczy względem okna z „Effects quality”: LOW 50% (obraz rozciąga sprite), MEDIUM i HIGH 100%.
## MEDIUM renderuje 75% przez `scaling_3d_scale` (`_quality_3d_scale`) — FSR 1 w świecie zamiast rozciągania: ostrzej i o 0,2 ms taniej
## (z1_m2, 4K, RTX 3080). LOW zostaje przy rozciąganiu, bo FSR przy 50% kosztował +0,3 ms GPU (obróbka obrazu w pełnej rozdzielczości).
func _res_scale() -> float:
	return 0.5 if Settings.quality_idx == 0 else 1.0

## Skala renderu 3D wewnątrz viewportu z „Effects quality” (MEDIUM 75%); mnoży się z „Render scale”.
func _quality_3d_scale() -> float:
	return 0.75 if Settings.quality_idx == 1 else 1.0

## Kadr kamery świata po najeździe na jedno ujęcie (_focus_shot).
class FocusFrame:
	var xf: Transform3D
	var dist: float
	var fsize: float
	var foff: Vector2

## Najazd kamery świata na ujęcie z wagą `w` (0..1, już po smoothstep; WORKSHOP_IMMERSION_PLAN.md R0.4): oko przechodzi z kadru gry do
## `eye`, odległość płaszczyzny gry do `dist_to`, kąt widzenia z FOV do `fov_to`, a „shift” obiektywu (EYE_UP_M) znika. Źródła: oględziny
## broni i gablota (`_fp`), drzwi strzelnicy (`_rp`) i stół stanowiska warsztatu (`_sp`, R1) — nakładane po kolei. `basis_to` — obrót
## kamery w ujęciu (stanowisko patrzy lekko z góry); bez niego kamera patrzy prosto w głąb sceny jak w kadrze gry.
func _focus_shot(xf: Transform3D, dist: float, foff: Vector2, near: float, eye: Vector3, dist_to: float, fov_to: float, w: float,
		basis_to := Basis.IDENTITY) -> FocusFrame:
	var fr := FocusFrame.new()
	fr.xf = xf
	fr.xf.origin = xf.origin.lerp(eye, w)
	if basis_to != Basis.IDENTITY or xf.basis != Basis.IDENTITY:
		fr.xf.basis = xf.basis.slerp(basis_to, w)                # stanowisko (R1): kamera pochyla się nad blat
	fr.dist = lerpf(dist, dist_to, w)
	fr.fsize = 2.0 * near * tan(deg_to_rad(lerpf(FOV, fov_to, w) * 0.5))
	fr.foff = foff * (1.0 - w)
	return fr

func _sync_camera() -> void:
	var c2 := get_viewport().get_camera_2d()
	if c2 == null:
		return
	var vis := get_viewport().get_visible_rect().size
	var win := Vector2(get_window().size)
	var scale := minf(win.x / maxf(vis.x, 1.0), win.y / maxf(vis.y, 1.0))
	var h_px := win.y / (maxf(scale, 0.01) * maxf(c2.zoom.y, 0.01))        # wysokość kadru 2D na płaszczyźnie gry [px świata]
	var dist := (h_px * PX * 0.5) / tan(deg_to_rad(FOV * 0.5))
	var ctr := c2.get_screen_center_position()
	# oko kamery stoi EYE_UP_M ponad środkiem kadru, a bryła widzenia jest przesunięta w dół o tyle samo (obiektyw „shift”): płaszczyzna gry
	# pokrywa się z kadrem 2D jak dotąd (celowanie bez zmian), ale punkt zbiegu leży nad głowami — widać wierzch gruntu i kładek zamiast ich spodów
	_eye_up = SectionCamera.eye_up_for(_level)
	var xf := Transform3D(Basis.IDENTITY, Vector3(ctr.x * PX, -ctr.y * PX + _eye_up, dist))
	var near := 0.3
	var fsize := 2.0 * near * tan(deg_to_rad(FOV * 0.5))
	var foff := Vector2(0.0, -_eye_up * near / dist)
	# oględziny broni ([H], weapon_controller.gd): kamera dojeżdża do oczu lokalnego gracza i patrzy w głąb sceny (stojak, ściana, las);
	# bryła widzenia przechodzi z przesuniętej na zwykłą perspektywę o szerszym kącie. Tło rozmywa ekran oględzin (weapon_inspect.gd).
	_fp_player = null
	for p in _rigs.keys():
		if is_instance_valid(p) and p.get("is_bot") == false and (p as Node).is_multiplayer_authority() and p.get("weapons") != null and p.weapons.inspect_item != null:
			_fp_player = p
	_fp = move_toward(_fp, 1.0 if _fp_player != null else 0.0, get_process_delta_time() * 3.2)
	if _fp <= 0.0:                                          # po oględzinach światła oględzin gasną do zera
		for sl in _fp_lights:
			(sl as SpotLight3D).light_energy = 0.0
	var fe := smoothstep(0.0, 1.0, _fp)
	if _fp_player != null:
		_fp_last = _fp_player
		_fp_item = _fp_player.weapons.inspect_item
	if fe > 0.0 and _fp_last != null and is_instance_valid(_fp_last):
		var eye := Level3D.px_to_m(_fp_last.global_position) + Vector3(0.0, FP_EYE_M, FP_Z)
		if _fp_item != null and is_instance_valid(_fp_item) and _fp_item.has_meta("cab_x"):
			# gablota: kamera na wprost gabloty, na wysokości jej środka — cała gablota w kadrze (jak na zdjęciach-wzorach)
			eye = Level3D.px_to_m(Vector2(float(_fp_item.get_meta("cab_x")), (_fp_item as Node2D).global_position.y + 2.0)) + Vector3(0.0, CAB_H * 0.52, FP_Z)
		var fr := _focus_shot(xf, dist, foff, near, eye, FP_Z + 0.5, FP_FOV, fe)
		xf = fr.xf
		dist = fr.dist
		fsize = fr.fsize
		foff = fr.foff
		if _fp_item != null and is_instance_valid(_fp_item) and _fp_item.has_meta("cab_x"):
			# ARMORY_CLARITY_PLAN.md D10 / S6: karta zbrojowni stoi z prawej — przesunięcie obiektywu (bez obrotu, gablota dalej na wprost)
			# stawia gablotę na środku wolnego pasa z lewej, a tablica pogody obok gabloty III wypada poza kadr
			var wi := get_tree().get_first_node_in_group("weapon_inspect")
			var band: float = float(wi.call("free_band")) if wi != null else 1.0
			foff.x += (0.5 - band * 0.5) * fsize * (win.x / maxf(win.y, 1.0)) * fe
	# strzelnica FPP (range_door.gd, range_view.gd): lokalny gracz wchodzi do tunelu — kamera najeżdża na drzwi na wysokości oczu, a obraz
	# tunelu wyłania się z czerni; przy wyjściu odjeżdża od drzwi z powrotem do kadru gry
	var in_range := false
	for p in _rigs.keys():
		if is_instance_valid(p) and p.get("is_bot") == false and (p as Node).is_multiplayer_authority() and p.get("fp") != null:
			in_range = true
			_rp_player = p
			var best := INF
			for dn in get_tree().get_nodes_in_group("range_door"):
				var dd := (dn as Node2D).global_position.distance_squared_to((p as Node2D).global_position)
				if dd < best:
					best = dd
					_rp_door = dn
	_rp = move_toward(_rp, 1.0 if in_range else 0.0, get_process_delta_time() / RP_TIME)
	var re := smoothstep(0.0, 1.0, _rp)
	if re > 0.0 and _rp_door != null and is_instance_valid(_rp_door):
		var fr := _focus_shot(xf, dist, foff, near, Level3D.px_to_m(_rp_door.global_position) + Vector3(0.0, FP_EYE_M, RP_Z), RP_Z + 1.8, FP_FOV, re)
		xf = fr.xf
		dist = fr.dist
		fsize = fr.fsize
		foff = fr.foff
	# stanowisko warsztatu (WORKSHOP_IMMERSION_PLAN.md R1): po [E] kamera dojeżdża do stołu w StationShot.TIME, karta stoi z boku, a stół trafia
	# w wolny od niej pas ekranu (station_shot.gd); lampa robocza zapala się razem z najazdem. „Reduce effects” — cięcie zamiast najazdu;
	# zamknięcie panelu w trakcie najazdu — odwrót od bieżącej wagi.
	var ws_st := _focus_station()
	if ws_st != null:
		_sp_station = ws_st
		_sp_band = _ws_ui.call("focus_band")
	var sp_want := 1.0 if ws_st != null else 0.0
	_sp = StationShot.step(_sp, sp_want, minf(get_process_delta_time(), 1.0 / 30.0), Settings.fx_mult() <= 0.0)   # I2: przycięcie przy otwarciu nie przeskakuje najazdu
	_sp_work = StationShot.step(_sp_work, 1.0 if ws_st != null and bool(_ws_ui.call("work_mode")) else 0.0,
		minf(get_process_delta_time(), 1.0 / 30.0), Settings.fx_mult() <= 0.0)
	var se := smoothstep(0.0, 1.0, _sp)
	if se > 0.0 and _sp_station != null and is_instance_valid(_sp_station):
		var sf: Dictionary = _sp_station.call("focus_frame", win.x / maxf(win.y, 1.0), _sp_band, smoothstep(0.0, 1.0, _sp_work))
		var sp_eye: Vector3 = sf["eye"]
		var fr := _focus_shot(xf, dist, foff, near, sp_eye, sp_eye.z, float(sf["fov"]), se, sf["basis"])
		xf = fr.xf
		dist = fr.dist
		fsize = fr.fsize
		foff = fr.foff
	var sp_ok := _sp_station != null and is_instance_valid(_sp_station)
	_station_exposure(float(_sp_station.call("shot_exposure")) if sp_ok and _sp_station.has_method("shot_exposure") else 1.0, se)
	_station_overhead(_sp_station if sp_ok else null, float(_sp_station.call("overhead_light")) if sp_ok and _sp_station.has_method("overhead_light") else 1.0, se)
	_place_work_light(_sp_station.call("focus_target") if sp_ok else Vector3.ZERO, se * (float(_sp_station.call("work_light")) if sp_ok and _sp_station.has_method("work_light") else 1.0))
	_strip_shot(_sp_station.call("strip_view") as Node3D if sp_ok and _sp_station.has_method("strip_view") else null)
	var hide_2d := maxf(maxf(fe, re), se)
	label_fade = 1.0 - hide_2d
	for ci in [_level, _players]:                              # etykiety i paski 2D nad postaciami nie pasują do widoku z oczu — gasną
		if ci is CanvasItem and absf((ci as CanvasItem).modulate.a - (1.0 - hide_2d)) > 0.001:
			(ci as CanvasItem).modulate.a = 1.0 - hide_2d
	# rozmiar viewportów (`_res_scale`; skalę renderu 3D w środku robi `scaling_3d_scale`, _apply_render_scale) i dopasowanie sprite'ów do
	# kadru: środek na środku kamery, wysokość = wysokość kadru
	var rs := _res_scale()
	var sz := Vector2i(maxi(int(win.x * rs), 64), maxi(int(win.y * rs), 64))
	# Mgła wolumetryczna Godota (fog.cpp, volumetric_fog_process.glsl) układa komórki z `Projection.get_viewport_half_extents`, czyli zakłada
	# bryłę symetryczną. Przy „shifcie” o EYE_UP_M liczyła światło 2–4 m wyżej, niż je widać: snop latarki we mgle nie brał cienia ściany ani
	# deski (cień leżał nad nimi), a poświaty lamp wisiały pod lampami. Przy włączonej mgle wolumetrycznej bryła jest więc symetryczna wokół
	# oka, a obraz świata wyższy o pas nad kadrem (`_fog_rows`); sprite pokazuje tylko kadr gry — w kadrze ten sam obraz co z „shiftem”.
	# Pas rośnie skokami po 32 wiersze (zmiana zoomu nie przebudowuje viewportu co klatkę); resztę (< 0,5 px) wyrównuje szczątkowe przesunięcie.
	# Warstwa graczy nie ma mgły wolumetrycznej — zostaje przy „shifcie” i rozmiarze kadru (pas kosztowałby ją tyle samo co świat).
	var orb := _shot_orbit()
	if orb != Vector2.INF:                                      # dev `--shotorbit=YAW,PITCH`: kamera z ukosa na środek kadru (zrzuty konstrukcji)
		var tgt := Vector3(ctr.x * PX, -ctr.y * PX, -0.6)
		var eye := tgt + Basis(Vector3.UP, deg_to_rad(orb.x)) * Basis(Vector3.RIGHT, -deg_to_rad(orb.y)) * Vector3(0.0, 0.0, 8.0)
		xf = Transform3D(Basis.looking_at(tgt - eye, Vector3.UP), eye)
		foff = Vector2.ZERO
	_cam_b.set_frustum(fsize, foff, near, 160.0)
	if _vp_fg.size != sz:
		_vp_fg.size = sz
	# Na misjach zawsze: bez tego smuga latarki zaczynała się 2–3 m przed graczem i leżała ponad metr za nisko, a poświaty lamp i znajdziek
	# świeciły pod podłogą (raport `reports/materialy-aaa-2026-12-20`). W kryjówce tylko w gęstej mgle: najazd na stanowisko zmienia
	# przesunięcie obiektywu w każdej klatce, a powietrze jest tam czyste.
	var env_a := _cam_a.environment
	var need := float(sz.y) * -foff.y / (fsize * 0.5)        # wierszy nad kadrem dla bryły symetrycznej
	if _fog_dens >= FOG_SYM_DENS:
		_fog_sym_on = true
	elif _fog_dens < FOG_SYM_DENS * 0.75:
		_fog_sym_on = false
	var hub := _level != null and String(_level.get("objective")) == "hub"
	var sym := fog_sym == 2 or (fog_sym == 1 and (_fog_sym_on or not hub))
	var skew := -foff.y / near                               # przesunięty frustum: mgła wolumetryczna liczy się jak dla symetrycznego
	_fog_rows = SectionCamera.fog_rows(_fog_rows, need, fe > 0.0 or re > 0.0) if sym and env_a != null and env_a.volumetric_fog_enabled else 0
	if _fog_rows > 0:
		_fog_top = roundi((float(_fog_rows) + need) * 0.5)
		var px_n := fsize / float(sz.y)                        # wiersz obrazu na płaszczyźnie bliskiej
		var fsize_s := px_n * float(sz.y + _fog_rows)
		foff = Vector2(foff.x, foff.y + fsize * 0.5 + float(_fog_top) * px_n - fsize_s * 0.5)
		fsize = fsize_s
	else:
		_fog_top = 0
	_sync_fog_mask(fsize, foff, near, sz)
	# HIGH na misjach: pełna ostrość (skała z modeli ma szczegół wielkości piksela); pas kosztuje wtedy w 4K ok. +250 MB pamięci wideo i +0,5–0,6 ms
	# GPU, bo światło i materiały liczą się tylko w kadrze gry — resztę zasłania `_sync_fog_mask`.
	# MEDIUM i kryjówka (W7): świat z pasem renderuje się w mniejszej skali tak, żeby liczba pikseli renderu 3D była taka jak bez pasa. Skalowanie dwuliniowe, nie FSR 1: FSR trzyma dwa dodatkowe bufory w pełnym rozmiarze
	# viewportu z pasem (pomiar 4K: +190 MB zamiast +38 MB); we mgle i tak nie ma ostrych krawędzi, a postacie są na osobnej warstwie
	var full := Settings.quality_idx >= 2 and not hub
	var fsc := sqrt(float(sz.y) / float(sz.y + _fog_rows)) if _fog_rows > 0 and not full else 1.0
	if absf(fsc - _fog_scale) > 0.002:
		_fog_scale = fsc
		_apply_render_scale()
	_cam_a.set_frustum(fsize, foff, near, 160.0)
	_cam_a.global_transform = xf
	_fog_skew = 0.0 if _fog_rows > 0 else skew
	_fog_cam_z = xf.origin.z
	if env_a != null:                                       # mgła głębi zaczyna się tuż za płaszczyzną gry
		env_a.fog_depth_begin = dist + FOG_BEGIN_M
		env_a.fog_depth_end = dist + FOG_END_M
		env_a.volumetric_fog_length = dist + 14.0
	_cam_b.global_transform = xf
	var vsz := Vector2i(sz.x, sz.y + _fog_rows)
	if _vp_bg.size != vsz:
		_vp_bg.size = vsz
	var k := h_px / float(sz.y)
	for s in [_spr_bg, _spr_fg]:
		(s as Sprite2D).global_position = ctr
		(s as Sprite2D).scale = Vector2(k, k)
	_spr_bg.region_enabled = _fog_rows > 0
	_spr_bg.region_rect = Rect2(0.0, float(_fog_top), float(sz.x), float(sz.y))

## Pasy obrazu świata poza kadrem gry (bryła symetryczna mgły, `_fog_rows`) zasłaniają czarne płytki tuż przed kamerą: gracz tych wierszy nie
## widzi, a karta nie liczy w nich materiałów ani światła. `size`, `ofs`, `near` — bryła kamery z pasem, `sz` — rozmiar kadru gry.
func _sync_fog_mask(size: float, ofs: Vector2, near: float, sz: Vector2i) -> void:
	if _fog_rows <= 0 and _fog_mask.is_empty():
		return
	if _fog_mask.is_empty():
		var qm := QuadMesh.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color.BLACK
		m.disable_fog = true
		m.disable_receive_shadows = true
		qm.material = m
		for i in 2:
			var mi := MeshInstance3D.new()
			mi.name = "FogMask%d" % i
			mi.mesh = qm
			mi.layers = LAYER_WORLD
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_cam_a.add_child(mi)
			_fog_mask.append(mi)
	var all := float(sz.y + _fog_rows)
	var px := size / all                                       # wiersz obrazu na płaszczyźnie bliskiej
	var up := ofs.y + size * 0.5
	var w := size * float(sz.x) / all
	var bands := [Vector2(-FOG_MASK_PAD, float(_fog_top) - FOG_MASK_PAD), Vector2(float(_fog_top + sz.y) + FOG_MASK_PAD, all + FOG_MASK_PAD)]
	for i in 2:
		var b: Vector2 = bands[i]
		_fog_mask[i].visible = _fog_rows > 0 and b.y - b.x > 8.0
		if _fog_mask[i].visible:
			_fog_mask[i].position = Vector3(ofs.x, up - (b.x + b.y) * 0.5 * px, -near) * FOG_MASK_Z
			_fog_mask[i].scale = Vector3(w * 1.05, (b.y - b.x) * px, 1.0) * FOG_MASK_Z

## Jasność z ustawień (ekran kalibracji): ta sama ekspozycja dla świata i warstwy graczy, inaczej postacie odklejałyby się od tła.
## Zbliżenie stanowiska może ją przygasić (`_sp_expo`, `_station_exposure`).
func _apply_brightness() -> void:
	for cam in [_cam_a, _cam_b]:
		var env := (cam as Camera3D).environment
		if env != null:
			env.tonemap_exposure = Settings.exposure_mult() * _sp_expo

## Ekspozycja zbliżenia stanowiska: `want` przy pełnym najeździe `k`, płynnie (zmiana zakładki bez skoku jasności); bez zmiany — nic.
func _station_exposure(want: float, k: float) -> void:
	var target := lerpf(1.0, want, k)
	var e := move_toward(_sp_expo, target, get_process_delta_time() * 1.5)
	if absf(e - _sp_expo) < 0.0001:
		return
	_sp_expo = e
	_apply_brightness()

## Broń rozłożona na części w kadrze pracy (strip_view.gd): głębia ostrości rozmywa warsztat za częściami, bursztynowa gradacja kryjówki
## przechodzi w neutralną (horror_fx.gd `work`), a warstwa graczy gaśnie — kolega przechodzący przed stołem nie zasłania części. `v` = null — bez zmian obrazu.
func _strip_shot(v: Node3D) -> void:
	var k := smoothstep(0.0, 1.0, float(v.get("k"))) if v != null else 0.0
	HorrorFx.work = k
	if k <= 0.0:
		if _strip_dof != null and _cam_a.attributes == _strip_dof:
			_cam_a.attributes = null
			_cam_a.cull_mask &= ~StripView.LAYER_LIT
			_spr_fg.modulate.a = 1.0
		return
	if _strip_dof == null:
		_strip_dof = CameraAttributesPractical.new()
		_strip_dof.dof_blur_far_enabled = true
		_strip_dof.dof_blur_far_transition = 0.25
	_strip_dof.dof_blur_far_distance = float(v.call("focus_far"))
	_strip_dof.dof_blur_amount = 0.12 * k
	_cam_a.attributes = _strip_dof
	_cam_a.cull_mask |= StripView.LAYER_LIT
	_spr_fg.modulate.a = 1.0 - k

## Przygaszenie wiszącej lampy nad stanowiskiem podczas zbliżenia kamery (`station.overhead_light()`): z daleka stanowisko świeci pełnym
## stożkiem, z bliska reflektor 9,0 nie przepala już jasnej stali broni (Meshy) — światło przejmuje łagodniejsza lampa robocza `_sp_light`.
func _station_overhead(st: Node2D, want: float, k: float) -> void:
	var st_id := st.get_instance_id() if st != null else 0
	if _sp_over_id != 0 and _sp_over_id != st_id:
		var prev = _ws_lamps.get(_sp_over_id)
		if prev != null and is_instance_valid(prev):
			for ch in (prev as Node3D).get_children():
				if ch is SpotLight3D and ch.has_meta("e0"):
					(ch as Light3D).light_energy = float(ch.get_meta("e0"))
		_sp_over_id = 0
		_sp_over = 1.0
	var target := lerpf(1.0, want, k) if st_id != 0 else 1.0
	_sp_over = move_toward(_sp_over, target, get_process_delta_time() * 1.5)
	if st_id == 0:
		return
	_sp_over_id = st_id
	if st.has_method("dormant") and bool(st.call("dormant")):
		return
	var wl = _ws_lamps.get(st_id)
	if wl != null and is_instance_valid(wl):
		for ch in (wl as Node3D).get_children():
			if ch is SpotLight3D and ch.has_meta("e0"):
				(ch as Light3D).light_energy = float(ch.get_meta("e0")) * _sp_over

# ---------------------------------------------------------------- świat statyczny

func _show_curtain(key: String) -> void:
	_curtain_key = key
	_curtain_frames = CURTAIN_FRAMES
	_curtain_left = CURTAIN_HOLD
	if _curtain == null:
		_curtain = LoadCurtain.new()
		add_child(_curtain)
	var map_id := _pre_map if key == PRE_CURTAIN_KEY else key.get_slice(":", 0)
	var info := LoadCurtain.info_for(map_id if map_id != "" else String(_level.get("map_id")), _level, get_parent())
	var first := GfxReady.state(String(info["map"])) != GfxReady.State.READY
	if first and not _hold:
		_set_blind(true)
	if _curtain.is_up():
		_curtain.set_info(info)                           # plansza przed zmianą mapy przechodzi na klucz mapy: postęp zostaje
	else:
		_curtain.open(info)
	if key != PRE_CURTAIN_KEY:
		_curtain.set_progress(PROG_BUILD.x)               # poziom 2D już wczytany, zaraz budowa świata
	if _load_t0 == 0:
		_load_t0 = Time.get_ticks_usec()
		_load_from = "menu" if _geo_key == "" else _geo_key.get_slice(":", 0)
		_load_steps = {}
		_load_after = 0.0
		_load_first = first
		_load_pipes = pipelines()
		_load_frame = 0
		_load_tick = _load_t0
	if OS.is_stdout_verbose():
		print("[LOAD-CURTAIN] on (%s)" % key.get_slice(":", 0))

## Plansza przed zmianą mapy (main._curtain_first): wisi pod kluczem, którego żadna geometria nie ma, aż `_sync_geometry` zobaczy nową mapę
## i przejmie ją pod jej klucz — dzięki temu przebudowa poziomu 2D idzie już pod planszą, a nie na zamrożonym obrazie poprzedniej mapy.
## Do tego czasu `_tick` sprawdza mapę co klatkę i nie synchronizuje reszty: inaczej modele nowej mapy (stanowiska, przedmioty, bronie kryjówki)
## powstawały wszystkie w jednej klatce na starym świecie — 2,8 s, z pominięciem rozłożenia na etapy `_warm_stage`. Gdy mapa się
## nie zmieni (PRE_CURTAIN_MAX), plansza schodzi.
const PRE_CURTAIN_MAX := 3.0
var _pre_curtain_t := 0.0

func pre_curtain(map_id := "") -> void:
	if not curtain_enabled:
		return
	want_world()
	_pre_map = map_id
	_show_curtain(PRE_CURTAIN_KEY)
	_pre_curtain_t = PRE_CURTAIN_MAX
	_geo_t = 0.0

const PRE_CURTAIN_KEY := "pending"

## Plansza zasłania obraz i trwa wczytywanie (bez przenikania przy zejściu) — hitch_test, dziennik sesji, wczytywanie modeli od razu.
func curtain_up() -> bool:
	return _curtain != null and _curtain.is_up()

## Cokolwiek z planszy jest jeszcze na ekranie (także przenikanie) — narzędzia zrzutów czekają, aż zniknie.
func curtain_visible() -> bool:
	return _curtain != null and _curtain.visible

## Klient (main._load_map_rpc): mapa sesji przyszła od serwera — świat może powstać (E1).
func want_world() -> void:
	if not _hold:
		return
	_hold = false
	_draw_world(true)
	_geo_t = 0.0

func _hold_world() -> void:
	_hold = true
	_draw_world(false)

func _draw_world(on: bool) -> void:
	var mode := SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	_vp_bg.render_target_update_mode = mode
	_vp_fg.render_target_update_mode = mode

func _set_blind(on: bool) -> void:
	if _blind == on:
		return
	_blind = on
	_draw_world(not on and not _hold)

## Czy świat 3D jakiejś mapy już stoi (main._begin_hosting: plansza także dla mapy domyślnej, gdy świata nie ma).
func has_world() -> bool:
	return _geo_key != ""

## Zasłona znika dopiero, gdy geometria tej mapy już stoi i minęło kilka lekkich klatek (czas liczony bez klatki budowy).
func _tick_curtain(delta: float) -> void:
	if not curtain_up():
		_set_blind(false)                                 # plansza zeszła bez świata (zmiana mapy nie przyszła)
		return
	if _geo_key != _curtain_key or _building or _warm_stage >= 0 or _warm_next_kind() or not _guns_ready:
		return
	if _blind:
		_set_blind(false)                                 # ta klatka czeka na resztę shaderów, dopiero po niej „SYGNAŁ” i zejście
		return
	_curtain.set_progress(1.0)                            # świat stoi, modele weszły: sygnał złapany, plansza trzyma CURTAIN_HOLD
	_curtain_frames -= 1
	_curtain_left -= minf(delta, 0.05)
	if _curtain_frames <= 0 and _curtain_left <= 0.0:
		_curtain.close(true)
		_destr_warm_drop()                                # rozgrzewka rozbicia była rysowana tylko pod planszą
		_load_report()
		if OS.is_stdout_verbose():
			print("[LOAD-CURTAIN] off")
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--loadshot="):
				_load_shot(a.substr("--loadshot=".length()))

## Potoki (pipeline), które karta skompilowała od startu gry, ze wszystkich źródeł. Liczba zależy od tego, co scena wymaga, a nie od pamięci
## shaderów sterownika: nowy komputer ma ich tyle samo, tylko dłużej na nie czeka. Tryb zgodności i headless zwracają 0.
static func pipelines() -> int:
	var n := 0
	for k in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += RenderingServer.get_rendering_info(k)
	return n

func _load_frame_mark() -> void:
	var t := Time.get_ticks_usec()
	_load_frame = maxi(_load_frame, t - _load_tick)
	_load_tick = t

## Koniec wczytywania (E0): czas od wejścia planszy, trzy najdroższe kroki, potoki i najdłuższa klatka do dziennika sesji (zdarzenie `load`).
func _load_report() -> void:
	if _load_t0 == 0:
		return
	_load_frame_mark()
	var s := float(Time.get_ticks_usec() - _load_t0) / 1000000.0
	_load_t0 = 0
	var keys := _load_steps.keys()
	keys.sort_custom(func(a, b) -> bool: return float(_load_steps[a]) > float(_load_steps[b]))
	var top := {}
	for k in keys.slice(0, 3):
		top[k] = roundi(float(_load_steps[k]))
	var map_id := String(_level.get("map_id"))
	GfxReady.done(map_id)
	var pipes := pipelines() - _load_pipes
	SessionLog.load_done(map_id, _load_from, s, top, roundi(_load_after), pipes, roundi(_load_frame / 1000.0), _load_first)
	print("[LOAD] %s <- %s %.2f s %s%s, potoki %d, najdłuższa klatka %.0f ms%s" % [map_id, _load_from, s, str(top),
		", po zawale %.0f ms" % _load_after if _load_after > 0.0 else "", pipes, _load_frame / 1000.0, ", pierwszy raz na tej karcie" if _load_first else ""])

## Dev (--loadshot=PLIK): zrzut okna 1 s po zejściu planszy i koniec — obraz świata zbudowanego krokami pod planszą (zwykłe --shot
## buduje wszystko w jednej klatce, bez planszy). CI: krok zrzutów pod xvfb.
func _load_shot(path: String) -> void:
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(path)
	print("[LOAD-SHOT] %s" % path)
	Audio.quit_game()

func _sync_geometry() -> void:
	if _building:
		return                                            # następna zmiana mapy po zakończeniu bieżącej budowy (klucz się nie zgodzi)
	if _curtain_key == PRE_CURTAIN_KEY and _pre_map != "" and String(_level.get("map_id")) != _pre_map:
		return                                            # plansza czeka na nową mapę — bez budowy bieżącej (w menu: domyślnej) pod nią
	var rows: Array = _level.get("_map")
	if rows == null or rows.is_empty():
		return
	var key := _world_key(rows)
	if key == _geo_key:
		return
	if _worlds.has(key):                                  # zawał z danych mapy albo powrót do mapy sprzed niego
		var rows0 := _rows
		_use_world(key)
		_free_buried(rows0)
		return
	if curtain_enabled and (_curtain_key != key or not curtain_up()):      # nowa mapa, a także każda inna przebudowa tej samej: nie na widoku
		_show_curtain(key)
		_geo_t = 0.0                                      # budowa w następnej klatce — ta jeszcze narysuje planszę
		return
	_geo_key = key
	_span_map = ""
	_new_geo()
	_warm_destruction("hitfx")                            # odpryski i ślady po kulach (D4) pod planszą, nie przy pierwszym strzale
	_rebuild_geometry(rows, curtain_enabled)

## Klucz wersji świata: mapa, wiersze i drezyna (koryto toru, `_rail_span`).
func _world_key(rows: Array) -> String:
	return "%s:%d:%s" % [String(_level.get("map_id")), str(rows).hash(), str(get_tree().get_first_node_in_group("handcar") != null)]

## Pusty świat: nowy węzeł zamiast czyszczenia starego. Zwalniane dzieci stoją w drzewie do końca klatki, więc światła nowej mapy budowane
## w tej samej klatce pod starym węzłem dostawałyby inne nazwy i pogoda by ich nie znajdowała.
func _new_geo() -> void:
	if _geo != null and is_instance_valid(_geo):
		_geo.name = "GeometryOld"
		_geo.queue_free()
	_worlds = {}
	_shown = {}
	_geo = Node3D.new()
	_geo.name = "Geometry"
	_world.add_child(_geo)

## Węzeł świata mapy (las, pogoda, pierwszy plan; środowisko i węzły dokładane w grze leżą wprost w `_geo`) albo null. Mapa z zawałem ma
## w nim też obie wersje tego, co zawał zmienia (`CollapseBefore`, `CollapseAfter`); widać jedną.
func world_root() -> Node3D:
	var root = _shown.get("shared")
	return root as Node3D if root != null and is_instance_valid(root) else null

## Węzeł widocznej wersji świata po nazwie (z `_build_world`) albo null.
func _world_node(nm: String) -> Node:
	var root := world_root()
	return root.get_node_or_null(nm) if root != null else null

## Węzły widocznej wersji świata o nazwie z przedrostkiem — lista liczona raz na wersję (`_sync_weather` pyta o trzy co klatkę, a 1.1 ma ich
## ok. 580).
func _world_nodes(prefix: String) -> Array:
	var root := world_root()
	if root == null:
		return []
	var named: Dictionary = _shown["named"]
	if not named.has(prefix):
		named[prefix] = root.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with(prefix))
	return named[prefix]

## Pokazuje wersję świata `key`: widoczność, stan statyczny builders i stan widoku. Niczego nie buduje ani nie zwalnia.
func _use_world(key: String) -> void:
	_geo_key = key
	_span_map = ""
	_shown = _worlds[key]
	for k: String in _worlds:
		_show_world(_worlds[k]["root"], k == key)
	_set_static_lists(_shown["lists"])
	Front3D.apply_settings(Settings.front_idx, Settings.quality_idx == 0)      # ustawienie i język mogły się zmienić, gdy ta wersja była ukryta
	Decal3D.relocalize_decals()
	Rockskin3D.relocalize()
	_apply_geo_state(_shown)
	if curtain_up() and _curtain_key != PRE_CURTAIN_KEY:
		_curtain_key = key                                # zawał przyszedł w trakcie wczytywania: plansza czeka na świat, który widać

func _show_world(root: Node3D, on: bool) -> void:
	root.visible = on
	root.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED

## Po podmianie wersji świata węzły dołożone w grze (plamy krwi, resztki przegród, znaki stref) zostają — poza tymi w kaflach, które były
## wolne w wierszach `rows0`, a teraz są skałą.
func _free_buried(rows0: Array) -> void:
	for n in _geo.get_children():
		if not n is Node3D:
			continue
		var at := (n as Node3D).position
		var c := floori(at.x / Level3D.T)
		var r := floori(-(at.y + 0.05) / Level3D.T)               # węzeł stojący na podłodze: kafel nad nią
		if Level3D.is_solid_ch(Level3D._ch(_rows, c, r)) and not Level3D.is_solid_ch(Level3D._ch(rows0, c, r)):
			n.queue_free()

## Środowisko, kamery i świat mapy od zera. `spread`: kroki świata po jednym na klatkę (pod planszą wczytywania); bez planszy (zrzuty,
## pomiary, nagrania) — wszystko w tej klatce, jak dawniej.
func _rebuild_geometry(rows: Array, spread: bool) -> void:
	_building = spread
	var amb: Color = _level.get("ambient") if _level.get("ambient") != null else Color(0.0245, 0.0266, 0.0406)
	var hub := String(_level.get("objective")) == "hub"
	Atmos3D.build_environment(_geo, amb, not hub, Settings.quality_idx)
	var we := _geo.get_node("Env") as WorldEnvironment
	var env_a := we.environment
	we.queue_free()                                       # środowisko przypisujemy kamerom (osobno dla tła i graczy)
	_cam_a.environment = env_a
	var env_b := env_a.duplicate() as Environment         # warstwa graczy: bez nieba i glow (przezroczyste tło), to samo światło otoczenia i mgła
	env_b.background_mode = Environment.BG_CLEAR_COLOR
	env_b.sky = _actor_reflection_sky(hub)                 # tło zostaje przezroczyste; niebo służy tylko odbiciom na metalu trzymanej broni
	env_b.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env_b.glow_enabled = false
	env_b.ssao_enabled = false
	env_b.ssil_enabled = false
	env_b.volumetric_fog_enabled = false
	# jasność postaci: osobne, łagodne światło otoczenia i słabsza mgła tylko dla warstwy graczy (modele leżą w płaszczyźnie gry, kilkanaście metrów od kamery)
	env_b.ambient_light_color = Color(0.50, 0.56, 0.70)
	env_b.ambient_light_energy = ACTOR_AMBIENT
	env_b.fog_enabled = false
	_cam_b.environment = env_b
	_apply_brightness()
	# mapa z zawałem w danych: świat raz, z wierszy sprzed zawału, i obie wersje tego, co zawał zmienia (kafle, podłoże i runo w oknie
	# zawału — COLLAPSE_LOAD_PLAN.md E2); wersja niewidoczna stoi bez przetwarzania. Także wtedy, gdy zawał już był (gracz dołączył po
	# nim): powrót do mapy sprzed zawału też ma być gotowy
	var key := _geo_key
	var todo: Array = [rows]
	var cr = _level.get("collapse_rects")
	if cr is Array and not (cr as Array).is_empty() and _level.has_method("rows_before"):
		var before: Array = _level.call("rows_before")
		var after: Array = _level.call("rows_after", cr)
		if before != after and (rows == before or rows == after):
			todo = [before, after]
	var keys := todo.map(_world_key)
	var shared := Node3D.new()
	shared.name = "World"
	_geo.add_child(shared)
	if todo.size() == 1:
		var st: Dictionary = await _build_world(shared, rows, hub, spread, PROG_BUILD)
		st["root"] = shared
		st["shared"] = shared
		st["named"] = {}
		st["lists"] = _static_lists()                        # builders zapisują materiały wiatru, mgły i napisów statycznie
		_worlds[keys[0]] = st
	else:
		var pair := {"before": Node3D.new(), "after": Node3D.new(), "rows_after": todo[1]}
		for i in 2:
			var vr := pair["before" if i == 0 else "after"] as Node3D
			vr.name = "CollapseBefore" if i == 0 else "CollapseAfter"
			_show_world(vr, keys[i] == key)
			shared.add_child(vr)
		var st: Dictionary = await _build_world(shared, todo[0], hub, spread, PROG_BUILD, pair)
		_load_after = float(st["after_ms"])
		var lists := _static_lists()
		for i in 2:
			var v := st.duplicate()
			v["root"] = pair["before" if i == 0 else "after"]
			v["shared"] = shared
			v["named"] = {}
			var l := lists.duplicate()
			l["front"] = pair["front_before" if i == 0 else "front_after"]            # podłoże i jego wygaszanie: każda wersja swoje
			v["lists"] = l
			if i == 1:
				v["rows"] = pair["rows_after"]
			_worlds[keys[i]] = v
	world_builds += 1
	_use_world(key)
	_spawn_burst_until = _life + 1.5                      # nowa mapa: wrogowie mapy powstają razem z nią (pod planszą, zaraz po świecie)
	# po jednym niewidocznym obłoczku zwykłym i cieniowanym przy budowie mapy: wariant shadera cząstek powstaje przy pierwszym użyciu materiału
	# (9–18 ms), a wspólny materiał (`_burst_material`) trzyma go do końca sesji — pierwszy pyłek przy ciosie w rój ćm nie zacina klatki
	for sh in [false, true]:
		spawn_burst(Vector2.ZERO, {"amount": 1, "life": 0.05, "color": Color(0.0, 0.0, 0.0, 0.0), "shaded": sh})
	spawn_burst(Vector2.ZERO, {"amount": 1, "life": 0.05, "color": Color(0.0, 0.0, 0.0, 0.0), "mesh": "streak"})      # iskry z płyty Łupacza
	spawn_burst(Vector2.ZERO, {"amount": 1, "life": 0.05, "color": Color(0.0, 0.0, 0.0, 0.0), "mesh": "gore", "shaded": true})      # bryzgi z jego brzucha
	if spread:
		_warm_stage = 0
		_warm_kinds = _level.late_kinds() if _level.has_method("late_kinds") else []
	_building = false
	_geo_t = 0.0                                          # w trakcie budowy klucz mógł się zmienić (zawał, inna mapa) — sprawdź od razu

## Statyczne listy builders (materiały wiatru kart lasu i runa, materiały konstrukcji tła pod mgłę, punkty trzcin, napisy na ścianach,
## pierwszy plan). Mapa z zawałem: wspólne dla obu wersji poza stanem podłoża pierwszego planu (`Front3D.world_state`); runo obu wersji
## dostaje wiatr razem.
func _static_lists() -> Dictionary:
	return {"cards": Forest3D._wind_cards.duplicate(), "grass": Forest3D._wind_grass.duplicate(), "reeds": Wetland3D.reed_spots, "bd": Backdrop3D._mats.duplicate(),
		"decals": Decal3D._decal_mats, "skin_decals": Level3D.skin_decals, "front": Front3D.world_state()}

func _set_static_lists(l: Dictionary) -> void:
	Forest3D._wind_cards = l["cards"]
	Forest3D._wind_grass = l["grass"]
	Wetland3D.reed_spots = l["reeds"]
	Backdrop3D._mats = l["bd"]
	Decal3D._decal_mats = l["decals"]
	Level3D.skin_decals = l["skin_decals"]
	Front3D.use_world_state(l["front"])
	for m in Forest3D._wind_cards + Forest3D._wind_grass:                 # wiatr mógł się zmienić od zbudowania tej geometrii
		(m as ShaderMaterial).set_shader_parameter("amp", Forest3D._wind.x)
		(m as ShaderMaterial).set_shader_parameter("lean", Forest3D._wind.y)

## Geometria mapy z wierszy `rows` pod węzłem `root` (teren, kładki, ciecze, dekale, runo, dekoracje, las, tło, mgła); zwraca stan widoku z niej
## wyliczony (`_apply_geo_state`). Bez środowiska i kamer — te ustawia `_rebuild_geometry` raz na mapę. `pair` (mapa z zawałem, E2):
## {"before", "after": węzły wersji, "rows_after": wiersze po zawale} — kafle obu wersji w całości, podłoże i runo okna zawału osobno
## (`_build_steps`); czas wersji „po zawale” (`after_ms`) nie wchodzi do `_load_steps`.
func _build_world(root: Node3D, rows: Array, hub: bool, spread := false, prog := Vector2(-1.0, -1.0), pair := {}) -> Dictionary:
	rows = Level3D.sky_edges(rows)                         # bez ściany świata nad gruntem na krawędziach mapy (tylko widok)
	if not pair.is_empty():
		pair["rows_after"] = Level3D.sky_edges(pair["rows_after"])
		pair["cols"] = Forest3D.patch_window(rows, pair["rows_after"])
		LogStep3D.widen(pair["cols"], rows, pair["rows_after"])
	var verbose := OS.is_stdout_verbose()
	var steps := _build_steps(root, rows, hub, pair)
	var total := 0.0
	for step in steps:
		total += float(STEP_W.get(step[0], 1.0))
	var done := 0.0
	var after_ms := 0.0
	for step in steps:
		var t0 := Time.get_ticks_usec()
		(step[1] as Callable).call()
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		if verbose:
			print("[V3D-BUILD] %s %.0f ms" % [step[0], ms])
		if String(step[0]) in AFTER_STEPS:
			after_ms += ms
		elif _load_t0 != 0:
			_load_steps[step[0]] = float(_load_steps.get(step[0], 0.0)) + ms
		done += float(STEP_W.get(step[0], 1.0))
		if spread and prog.x >= 0.0 and curtain_up():
			_curtain.set_progress(lerpf(prog.x, prog.y, done / maxf(total, 0.001)))
		if spread:
			await _build_frame                             # klatka obrazu między krokami: plansza stoi, system widzi żywe okno
	var mud: Array = []
	var water: Array = []
	for mi in root.get_children():
		if mi is MeshInstance3D and String(mi.name).begins_with("LiquidTop_m_"):
			mud.append((mi as MeshInstance3D).material_override)
		elif mi is MeshInstance3D and String(mi.name).begins_with("LiquidTop_~_"):
			water.append((mi as MeshInstance3D).material_override)
	var reeds := root.get_node_or_null("ShoreReeds") as MeshInstance3D
	return {"rows": rows, "reeds": reeds.material_override as ShaderMaterial if reeds != null else null, "mud": mud, "water": water, "after_ms": after_ms}

## Pierwszy plan (front3d.gd): sylwetki do wygaszenia co klatkę — wszyscy gracze (także w co-op), potem wrogowie w kadrze od najbliższego
## środka kadru (prostokąt trafień z zapasem); waga każdej sylwetki narasta i gaśnie przez `Front3D.FADE_T`, więc rura nie mruga, kiedy
## wróg pojawia się albo znika. Celownik niczego nie wygasza (rura pod kursorem nie zasłania postaci). Środek i wysokość kadru dla REDUCED.
var _front_w := {}                           ## id węzła → [Vector4 prostokąt sylwetki, waga 0–1]

func _front_tick(delta: float) -> void:
	if _level == null or ((_level.get("front") as Array).is_empty() and Shell3D.buildings.is_empty()):
		return
	Front3D.set_camera_y(_cam_a.global_position.y, _cam_a.global_position.x, _cam_a.global_position.z)             # pod ziemią las i podłoże gasną (także przy „Foreground: OFF”)
	var c2 := get_viewport().get_camera_2d()
	if c2 == null:
		return
	var ctr := c2.get_screen_center_position()
	var vis := get_viewport().get_visible_rect().size
	var half := vis * 0.5 / Vector2(maxf(c2.zoom.x, 0.01), maxf(c2.zoom.y, 0.01))
	var now := {}
	if _players != null:
		for p in _players.get_children():
			if p is Node2D:
				var g := _vis_pos(p as Node2D)                        # stopy (widoczne); sylwetka 22 px nad nimi
				now[p.get_instance_id()] = Vector4(g.x * PX, -(g.y - 11.0) * PX, Front3D.PLAYER_HALF.x, Front3D.PLAYER_HALF.y)
	var en := []
	for n: Node2D in _crowd():
		var g2 := n.global_position
		if absf(g2.x - ctr.x) > half.x + 48.0 or absf(g2.y - ctr.y) > half.y + 48.0:
			continue                                                 # poza kadrem: pierwszy plan go nie zasłania
		en.append([g2.distance_squared_to(ctr), n])
	en.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for e in en:
		if now.size() >= Front3D.MAX_PTS:
			break
		var n2 := e[1] as Node2D
		var d: Variant = n2.get("_def")
		var sz := Vector2(14.0, 20.0)
		if d is Dictionary and (d as Dictionary).has("size"):
			sz = (d as Dictionary)["size"]
			sz.y = maxf(sz.y, float((d as Dictionary).get("hurt_h", 0.0)))
		var g3 := n2.global_position
		now[n2.get_instance_id()] = Vector4(g3.x * PX, -(g3.y - sz.y * 0.5) * PX, sz.x * 0.5 * PX + Front3D.ENEMY_PAD, sz.y * 0.5 * PX + Front3D.ENEMY_PAD)
	var step := delta / Front3D.FADE_T
	for id in now.keys():
		var prev: Array = _front_w.get(id, [now[id], 0.0])
		_front_w[id] = [now[id], minf(float(prev[1]) + step, 1.0)]
	for id in _front_w.keys():
		if not now.has(id):
			var w := float(_front_w[id][1]) - step                   # zniknął (zginął, wyszedł z kadru): wygaszenie gaśnie w miejscu
			if w <= 0.0:
				_front_w.erase(id)
			else:
				_front_w[id][1] = w
	var pts := []
	for id in now.keys():                                            # najpierw obecni (gracze, potem wrogowie od środka kadru)
		pts.append(_front_w[id])
	for id in _front_w.keys():
		if not now.has(id):
			pts.append(_front_w[id])
	var frame_h := vis.y / maxf(c2.zoom.y, 0.01) * PX
	Front3D.update(pts, -ctr.y * PX, frame_h, Settings.front_idx)

## Wpisy przekroju i pierwszego planu mapy (`FRONT`); dev `--nofront`: mapa bez nich (porównanie A/B, `FOREGROUND_PLAN.md`).
func _front_defs() -> Array:
	if _level == null or _level.get("front") == null or "--nofront" in OS.get_cmdline_user_args():
		return []
	return _level.get("front")

## Kroki wersji „po zawale” (`_build_world` z `pair`): poza `_load_steps`, osobno jako `after_ms`.
const AFTER_STEPS := ["level_after", "falls", "patch"]

## Kroki `_build_world` w kolejności (nazwa do pomiaru, wywołanie). Kolejność ma znaczenie: ciecze potrzebują strumieni, las — dna lasu itd.
## `pair` (mapa z zawałem, COLLAPSE_LOAD_PLAN.md E2): kafle sprzed zawału pod `pair.before`, wszystko inne raz pod `root` z wierszy sprzed
## zawału — runo, krawędź przekroju i podłoże pierwszego planu z podziałem okna zawału (tryb 1, elementy okna pod `pair.before`), tło z wierszy
## po zawale (D2: grunt, las i maszt za zasypanym wykopem stoją od startu tam, gdzie po zawale); na końcu kafle po zawale i łatka okna
## (tryb 2) pod `pair.after`.
func _build_steps(root: Node3D, rows: Array, hub: bool, pair := {}) -> Array:
	var span := _rail_span()
	var trench := {}
	if not span.is_empty():
		trench = {"row": int(float(span[2]) / 16.0), "c0": int(float(span[0]) / 16.0), "c1": int(float(span[1]) / 16.0)}
	var niches: Array = _level.get("niches") if _level != null and _level.get("niches") != null else []
	if "--noniches" in OS.get_cmdline_user_args():
		niches = []                                         # dev: mapa bez wnęk (porównanie A/B, `DEPTH_PLAN.md`)
	var front := _front_defs()
	var caves: Array = _level.get("caves") if _level != null and _level.get("caves") != null else []
	Cave3D.start(caves, rows)                               # rzeźba wnętrza jaskini (1.1: ok. 0,3 s) liczy się w tle; krok „caves” po pierwszym planie tylko je wstawia
	var front_skip: Array = _level.get("front_skip") if _level != null and _level.get("front_skip") != null else []
	var nat_steps: Array = _level.get("steps") if _level != null and _level.get("steps") != null else []
	if "--nosteps" in OS.get_cmdline_user_args():
		nat_steps = []                                      # dev: pomosty na nogach jak dawniej (porównanie A/B, `STEPS_PLAN.md`)
	var paired := not pair.is_empty()
	var falls: Dictionary = _level.get("falls") if _level != null and _level.get("falls") != null else {}      # ślady zawału (`falls3d.gd`)
	var rows_after: Array = pair.get("rows_after", rows)
	# tło (D2): z wierszy po zawale; `--bgbefore` — z wierszy sprzed zawału (dev, porównanie A/B)
	var rows_bg: Array = rows if "--bgbefore" in OS.get_cmdline_user_args() else rows_after
	var steps := [
		["level", func() -> void: _level_step(pair["before"] if paired else root, rows, trench, niches, caves, front, nat_steps)],
		["niches", func() -> void: Niches3D.build(root, rows, niches, Settings.quality_idx)],
		["frames", func() -> void:
			var wt: Dictionary = _level.get("watchtower") if _level != null and _level.get("watchtower") != null else {}
			if not Watchtower3D.disabled() and not wt.is_empty():
				Watchtower3D.build(root, rows, wt)
			if "--towerlit" in OS.get_cmdline_user_args() and not wt.is_empty():
				Watchtower3D.preview_lights(root, wt)
			Backdrop3D.build_frames(root, rows)],
		["steps", func() -> void:
			Crag3D.trim(nat_steps, caves, (Heap3D.SETS if _has_rubble_zone() else []) + Falls3D.sets(falls))
			Step3D.build(root, rows, nat_steps)],
		["liquids", func() -> void:
			Liquid3D.set_streams(_level.get("streams") if _level.get("streams") != null else [])
			Wetland3D.set_bogs(rows)
			Liquid3D.build_liquids(root, rows)],
		["liquid_props", func() -> void: Wetland3D.build_liquid_props(root, rows)],
		["wade_veils", func() -> void: Wetland3D.build_wade_veils(root, rows, LAYER_ACTORS)],
		["decals", func() -> void:
			Shell3D.decal_skip = _decal_skip()
			Decal3D.build_decals(root, rows, roundi(float(_level.get("underground_y")) * PX / Level3D.T))],
		["undergrowth", func() -> void: _with_patch(pair, 1, func() -> void: Forest3D.build_undergrowth(root, rows))],
		["front_edge", func() -> void: _with_patch(pair, 1, func() -> void: Forest3D.build_front_edge(root, rows))],
		["deco", func() -> void: _build_deco(root)],
		["oil_spills", func() -> void: _build_oil_spills(root, rows)],
		["fog_volumes", func() -> void: Atmos3D.build_fog_volumes(root, rows, 0.02 if hub else 0.035)],
		["front", func() -> void:
			var ents: Array = []                           # wejścia stref wydobycia: pierwszy plan ich nie zasłania (DIG_ENTRANCE_PLAN.md E4)
			if _level.has_method("dig_zones"):
				for dz in _level.dig_zones():
					ents.append_array(dz.entrances())          # zawał (G5): oba czoła
			_with_patch(pair, 1, func() -> void: Front3D.build(root, front, front_skip, Settings.quality_idx == 0, rows, Front3D.dig_blocks(ents)))
			Front3D.build_walls(root)                      # ściany przekroju do SHELL_Z (F3; poza ustawieniem „Foreground”)
			Front3D.build_cut_cols(root, rows)             # słupy przekroju budynków 3D: gasną na sylwetkach jak ściany przekroju
			Front3D.apply_settings(Settings.front_idx, Settings.quality_idx == 0)
			if paired:
				pair["front_before"] = Front3D.world_state()],
		["caves", func() -> void: Cave3D.build(root, caves, rows)],
	]
	if Rockskin3D.on():                                     # skała z modeli; raz na mapę, ściany po zawale dokłada `_level_step` (`test_rockring.gd`)
		steps.insert(steps.find_custom(func(s: Array) -> bool: return s[0] == "decals") + 1, ["rock", func() -> void:
			Rockskin3D.build(root, rows, front, niches)        # ściana tła; po dekalach, bo pod napisami jest równiejsza
			Rockskin3D.build_graffiti(root)
			Rockring3D.build(root, rows, front)])              # strop, boki, podłoga i krawędź przekroju
	if not hub:
		steps.append_array([
			["forest_floor", func() -> void:
				Forest3D.build_forest_floor(root, rows_bg)
				if _level.get("map_id") == "z1_m1":
					# Chłodna plama na skraju polany pokazuje drogę do brodu. Tylko oprawa.
					var rim := OmniLight3D.new()
					rim.name = "PatrolClearing"
					rim.light_color = Color(0.48, 0.65, 1.0)
					rim.light_energy = 1.25
					rim.omni_range = 5.5
					rim.light_volumetric_fog_energy = GUIDE_FOG_ENERGY
					rim.light_cull_mask = LAYER_WORLD | Level3D.LAYER_FOREST
					rim.position = Level3D.px_to_m(_level.spawn_for(1) + Vector2(100, -26)) + Vector3(0, 0, -0.5)
					root.add_child(rim)
					# Skarpa po drugiej stronie brodu (W na 1.1). Kontra za sylwetką,
					# nieruchoma nawet po przebudzeniu Wołka. Nie jest źródłem dla AI.
					var bank := OmniLight3D.new()
					bank.name = "FordBank"
					bank.light_color = rim.light_color
					bank.light_energy = 1.6
					bank.omni_range = 5.0
					bank.light_volumetric_fog_energy = GUIDE_FOG_ENERGY
					bank.light_cull_mask = rim.light_cull_mask
					bank.position = Level3D.px_to_m(Vector2(34.5 * 16.0, 19.0 * 16.0 - 20.0)) + Vector3(0, 0, -2.0)
					root.add_child(bank)],
			["streams", func() -> void: Liquid3D.build_streams(root, rows_bg)],
			["forest", func() -> void: Forest3D.build_forest(root, rows_bg)],
			["canopy_haze", func() -> void: Atmos3D.build_canopy_haze(root, rows_bg)],
			["backdrop", func() -> void: Backdrop3D.build(root, rows_bg, _level.get("backdrop") if _level.get("backdrop") != null else [])],
			["ground_fog", func() -> void: Atmos3D.build_ground_fog(root, rows_bg)],
			["flash_shade", func() -> void: Atmos3D.build_flash_shade(root, rows_bg)],
		])
	if paired:
		var ra: Node3D = pair["after"]
		steps.append_array([
			["level_after", func() -> void: _level_step(ra, rows_after, trench, niches, caves, front, nat_steps, rows)],
			["falls", func() -> void: Falls3D.build(ra, falls, _timber_mat(SUPPORT_TINT))],
			["patch", func() -> void:
				Falls3D.start(falls)                                # skopana ziemia: runo i rekwizyty łatki jej ustępują
				_with_patch(pair, 2, func() -> void:
					Forest3D.build_undergrowth(ra, rows_after)
					Forest3D.build_front_edge(ra, rows_after)
					Front3D.build(ra, front, front_skip, Settings.quality_idx == 0, rows_after))
				Falls3D.build_scar(ra, falls, rows_after, _timber_mat(SUPPORT_TINT))
				Falls3D.finish()
				pair["front_after"] = Front3D.world_state()],
		])
	return steps

## Kafle mapy z `rows` pod `root` i stan statyczny, z którego korzystają dalsze kroki (wnęki, przekrój, pomosty, strażnica, drzwi).
## `rows_rock` — siatka, z której powstała skała z modeli (`rock`): przy wersji „po zawale” wiersze sprzed zawału, bo skała jest jedna dla obu;
## ściany, które zamknął zawał, dostają wtedy własne pasy (`Rockring3D.fall_segments`, węzeł `RockFall` pod `root`).
func _level_step(root: Node3D, rows: Array, trench: Dictionary, niches: Array, caves: Array, front: Array, nat_steps: Array, rows_rock := rows) -> void:
	Level3D.set_grime_offset(String(_level.get("map_id")) if _level != null and _level.get("map_id") != null else "")
	Shell3D.set_niches(Niches3D.cells(niches), Niches3D.forest_holes(niches) + Cave3D.forest_holes(caves))
	Shell3D.rock_rects = Cave3D.rock_rects(caves)
	Shell3D.cave_cells = Caveskin3D.cells(rows, caves)     # wnęki w płycie: ściana z modeli zamiast płyt
	Shell3D.set_shells(front, rows)
	Building3D.door_cols = _door_cols()                    # ościeżnice drzwi do wyważenia (DESTRUCTION_CONTENT_PLAN.md W1)
	Level3D.set_steps(Step3D.cells(rows, nat_steps), Step3D.hidden_posts(rows, nat_steps), Step3D.trunk_cells(rows, nat_steps))
	var wt0: Dictionary = _level.get("watchtower") if _level != null and _level.get("watchtower") != null else {}
	Timber3D.tower_skip = Watchtower3D.rect(wt0) if not Watchtower3D.disabled() and not wt0.is_empty() else Rect2i()   # strażnica (TOWER_PLAN.md) zamiast ogólnych reguł
	Shell3D.rail_trench = trench                           # `Rockring3D` omija koryto torów; `build_level` ustawia to samo
	var digs: Array = _level.get("_dig_defs") if _level != null and _level.get("_dig_defs") != null else []
	var falls: Array = _level.get("collapse_rects") if _level != null and _level.get("collapse_rects") != null else []
	Rockskin3D.prepare(rows_rock, front, digs, falls)
	var boxes := Rockring3D.boxes(rows_rock, front)
	Floor3D.prepare(rows, boxes)                           # posadzki hal: beton pod nimi kończy się niżej
	Plaster3D.prepare(rows)                                # tynk kryjówki i B1: mur za nim stoi głębiej
	LogStep3D.prepare(rows, boxes)                         # stopnie z kłód: kafel stopnia cofnięty za lico, kafel pod nim w pełnej skrzynce
	var fall: Array[Dictionary] = []                       # wersja po zawale: ściany, które zamknął zawał, z modułów jak reszta pasów
	if not is_same(rows, rows_rock):
		fall = Rockring3D.fall_segments(rows_rock, rows, front)
		Rockring3D.cut(rows, fall, boxes)
	Level3D.set_skin(Rockskin3D.cells(front, rows_rock), boxes, Rockring3D.plates(rows_rock, front))   # płyty muru w szybach pod przyciętym betonem
	var pool: Array = _level.call("leech_pool") if _level != null and _level.has_method("leech_pool") else []
	var loose := LeechPlanks.runs(rows, pool)              # niskie kładki nad basenem Pijawki: pękają pod nią
	Timber3D.loose_decks = {}
	for q: Vector3i in loose:
		Timber3D.loose_decks[Vector2i(q.x, q.z)] = true
	Level3D.build_level(root, rows, trench)
	LeechPlanks.build(root, rows, loose)
	Rockring3D.build_fall(root, fall)
	Building3D.build(root, rows)
	Floor3D.build(root, rows)
	Plaster3D.build(root, rows, niches)
	LogStep3D.build(root, rows)

## Łatka zawału (E2): `f` buduje w trybie `mode` (1 — cała mapa z oknem pod `pair.before`, 2 — samo okno pod `pair.after`); bez `pair`
## zwykła budowa. Okno pierwszego planu (`Front3D.patch_cols`) liczy tryb 1 i zostaje do trybu 2.
func _with_patch(pair: Dictionary, mode: int, f: Callable) -> void:
	if not pair.is_empty():
		var vr: Node3D = pair["before" if mode == 1 else "after"]
		Forest3D.patch_mode = mode
		Forest3D.patch_parent = vr
		Forest3D.patch_cols = pair.get("cols", {})
		Front3D.patch_mode = mode
		Front3D.patch_parent = vr
		Front3D.patch_rows = pair["rows_after"]
	f.call()
	Forest3D.patch_mode = 0
	Forest3D.patch_parent = null
	Forest3D.patch_cols = {}
	Front3D.patch_mode = 0
	Front3D.patch_parent = null
	Front3D.patch_rows = []

## Stan widoku zależny od zbudowanej geometrii (materiały trzcin i błota, ślady stóp w błocie, mapa brodzenia).
func _apply_geo_state(st: Dictionary) -> void:
	_reeds_mat = st.get("reeds")
	_mud_mats.clear()
	_mud_mats.append_array(st.get("mud", []))
	_prints = PackedVector4Array()
	_prints.resize(MUD_PRINTS)
	_print_i = 0
	_print_last.clear()
	_water_mats.clear()
	_water_mats.append_array(st.get("water", []))
	_wakes = PackedVector4Array()
	_wakes.resize(Liquid3D.WAKES)
	_wake_i = 0
	_wake_last.clear()
	_wake_air.clear()
	_rows = st.get("rows", [])
	_wade = Wetland3D.wade_map(_rows)

# ---------------------------------------------------------------- gracze (modele 3D)

## Mimik przed demaskacją jako gracz: model, światło i cień z `_sync_rigs`. Demaskację przejmuje `_sync_enemies` (stojący)
## albo `_sync_downed` (powalony); niczyj udawany gracz znika na końcu klatki (`_sweep_decoys`).
func _sync_decoys(delta: float) -> void:
	if _mimics.is_empty() or not Char3D.available():
		return
	var me := Vector2.INF
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and p.is_multiplayer_authority():
			me = (p as Node2D).global_position
	var cam_x := _cam_a.global_position.x
	for id in _mimics.keys():
		var n = _mimics[id]
		if not is_instance_valid(n) or (n as Node).is_queued_for_deletion():
			_mimics.erase(id)
			_drop_decoy(id)
			continue
		var vi: Dictionary = n.view_info()
		var late := _came_late(id, vi)
		if not bool(vi["alive"]) or not bool(vi.get("disguised", false)) and not late:
			continue
		var lit := float(vi.get("lit", 0.0)) > 0.0
		if lit and not _mimic_lit.has(id):
			lights_changed()                       # oczy błyszczą dopiero w snopie, który już widać, a nie do 0,5 s przed nim
		if lit:
			_mimic_lit[id] = true
		else:
			_mimic_lit.erase(id)
		var lie := bool(vi.get("as_downed", false))
		var d = _decoys.get(id)
		if d != null and (d.dead != lie or bool(vi.get("as_corpse", false)) or bool(vi.get("hidden", false))):
			_drop_decoy(id)
			d = null
		if bool(vi.get("as_corpse", false)) or bool(vi.get("hidden", false)):
			continue
		if d == null:
			d = MimicDecoy.new()
			add_child(d)
			if not d.setup(n, lie, vi.get("mate"), int(vi.get("mate_id", 0))):
				d.queue_free()
				_mimics.erase(id)
				continue
			_decoys[id] = d
			lights_changed()                       # światło pod nogami od razu, nie po przeglądzie co 0,5 s
		d.step(vi, delta, _rigs.has(d), absf((n as Node2D).global_position.x * PX - cam_x) < DECOY_NEAR_M, me.distance_to((n as Node2D).global_position), _life < _spawn_burst_until)

## Mimik zdemaskowany, zanim ten gracz dołączył: przebranie powstaje na jedną klatkę, tylko po to, żeby oddać modelowi wroga strój i dodatki kolegi.
func _came_late(id: int, vi: Dictionary) -> bool:
	if not bool(vi["alive"]) or float(vi.get("since_reveal", -1.0)) < LATE_S or _was_corpse(vi) or not _enemies.has(id) or (_estate.get(id, {}) as Dictionary).has("taken"):
		return false
	var c := _mimic_body(id, _mimics[id])
	if c != null and float(c.get("rise_u")) >= 0.0:
		return false                                                  # wstał przed chwilą na oczach tego gracza
	var mate = vi.get("mate")
	return mate == null or MimicDecoy._char_of(mate) != null

func _was_corpse(vi: Dictionary) -> bool:
	return bool(vi.get("from_corpse", false)) and not bool(vi.get("rise_down", false))

const LATE_S := 0.9                          ## s od demaskacji: dalej to dołączający (reszta przejęła przebranie w pierwszej klatce)
const DECOY_NEAR_M := 40.0                   ## m od środka kadru: dalej udawany gracz nie liczy pozy

func _decoy_shown(id: int) -> bool:
	return _decoys.has(id) and _rigs.has(_decoys[id]) and _decoys[id].ready_to_show()

## Model gracza, którym rysuje się przebrany Mimik `id` (world_bars.gd: imię nad jego głową), albo null.
func decoy_model(id: int) -> Node:
	return _decoys[id].c3d if _decoy_shown(id) and not _decoys[id].dead else null

func _drop_decoy(id: int) -> void:
	if not _decoys.has(id):
		return
	var d: Node = _decoys[id]
	_decoys.erase(id)
	_char_wet.erase(d.get_instance_id())
	_release_rig(d)
	_rigs.erase(d)
	d.queue_free()

func _sweep_decoys() -> void:
	for id in _decoys.keys():
		if not is_instance_valid(_mimics.get(id)) or bool(_mimics[id].get("active")) or not bool(_mimics[id].get("alive")):
			_drop_decoy(id)

## Kopie cienia i sprzęt udawanego gracza przechodzą do jego następcy, więc widok przestaje je prowadzić.
func _free_gear(d: Node) -> Node2D:
	var rig: Dictionary = _rigs[d]
	ShadowCasts.clear(rig.get("casts", []))
	rig["casts"] = []
	for slot: String in Char3D.RIG_SLOTS:
		rig.erase(slot)
	rig["gun"] = null
	return d.c3d

func _sync_rigs() -> void:
	var alive := {}
	for p in _players.get_children() + _decoys.values():
		if p.is_queued_for_deletion():
			continue
		alive[p] = true
		var c3 = p.get("c3d")
		if c3 == null or not is_instance_valid(c3) or not c3.ready_ok:
			continue                                 # model jeszcze niegotowy
		if not _rigs.has(p):
			_make_rig(p, c3)
		var rig: Dictionary = _rigs[p]
		var actor: Node3D = rig["actor"]
		c3.rag_space = _corpse_space()             # ragdoll powalonego (PLAYER_RAGDOLL_PLAN.md): ściany i pomosty z kafli mapy, zwłoki wrogów
		var model_now = c3._char_node                      # zmiana wyglądu (warsztat): Char3D buduje nowy model w swoim świecie — przepinamy go do aktora
		if model_now != null and is_instance_valid(model_now) and (model_now as Node).get_parent() != actor:
			(model_now as Node).reparent(actor, false)
			for mi in (model_now as Node).find_children("*", "MeshInstance3D", true, false):
				var m := mi as MeshInstance3D
				if m.layers == 2:
					m.visible = false                          # kopie z przebiegu normalnych sprite'a 2D
				else:
					m.layers = LAYER_ACTORS
			rig["model"] = model_now
			rig["casts"].append_array(ShadowCasts.add(model_now, LAYER_ACTORS, LAYER_WORLD))
			_ready_to_fall(p, c3)                         # nowy wygląd: otoczka powalonego od razu, razem z budową modelu
		# Części, które Char3D buduje we własnym świecie i wymienia w grze: broń w dłoniach, kilof (B1), broń na plecaku, kabura i pistolet,
		# rekwizyt w dłoni, pas nośny (pola `_<nazwa>`, dla broni i kilofa też kopia do normalnych `_<nazwa>_n`) — przepinane do aktora z kopiami cienia
		for slot: String in Char3D.RIG_SLOTS:
			var part = c3.get("_" + slot)
			if part == null or not is_instance_valid(part) or (part as Node).get_parent() == actor:
				continue
			(part as Node).reparent(actor, false)
			for mi in (part as Node).find_children("*", "MeshInstance3D", true, false) + ([part] if part is MeshInstance3D else []):     # kabura to sama siatka
				(mi as MeshInstance3D).layers = LAYER_ACTORS
			rig[slot] = part
			rig["casts"].append_array(ShadowCasts.add(part, LAYER_ACTORS, LAYER_WORLD))
			var twin = c3.get("_" + slot + "_n")
			if twin != null and is_instance_valid(twin):
				(twin as Node3D).visible = false
		# na drezynie: tor leży w korycie przed peronem, a pokład jest równo z peronem — pasażer przesuwa się tylko na oś toru (ku kamerze)
		var want_lift := 0.0
		for hc in get_tree().get_nodes_in_group("handcar"):
			if (not is_nan(float(p.deck_dx(hc))) if p.has_method("deck_dx") else hc.aboard(p)):   # zdalny gracz: według właściciela (player.gd `ride_dx`)
				want_lift = TRACK_ZC
		rig["lift"] = lerpf(float(rig.get("lift", 0.0)), want_lift, 0.25)
		var vis := _vis_pos(p)                     # zdalny gracz: pozycja wygładzona między paczkami sieci (player.gd view_pos)
		rig["wade"] = _wade_step(float(rig.get("wade", 0.0)), vis)
		var w_cur := float(rig.get("wade_wet", 0.0))
		var w_want := clampf(float(rig["wade"]) / 0.16, 0.0, 1.0)
		var dt_w := get_process_delta_time()
		var w_next := move_toward(w_cur, w_want, dt_w * (2.5 if w_want > w_cur else 1.0 / 25.0))
		rig["wade_wet"] = w_next
		if c3.has_method("set_wade_wet"):
			c3.set_wade_wet(w_next)
		var laid: Basis = p.call("drag_laid") if p.has_method("drag_laid") else Basis.IDENTITY      # ciągnięty przez Żercę: pochylenie do gruntu
		c3.wade_depth = float(rig["wade"])
		c3.ground_front = Shell3D.rail_trench.is_empty()
		var stand := Level3D.px_to_m(vis) + Vector3(float(c3.ground_x_m), float(c3.ground_m) - float(rig["wade"]), float(rig["lift"]))
		c3.care_for(_care_patient(p, c3), stand)
		actor.position = stand + laid.y * float(c3.drag_sit) + Vector3(float(c3.work_x_m), -float(c3.sink_m), (float(p.call("drag_z")) if p.has_method("drag_z") else 0.0) + float(c3.mantle_z) + float(c3.work_z_m))   # mantle_z: podciąganie przed krawędzią pomostu; work_z_m: krok ku stołowi warsztatu (R2); ground_m: model na linii terenu (schody, zbocza); ground_x_m: cofnięty znad krawędzi progu
		_splash_update(actor, vis, absf(float(p.get("velocity").x)) if p.get("velocity") != null else 0.0, LAYER_ACTORS, float(rig["wade"]))
		rig["casts"] = ShadowCasts.sync(rig["casts"])
		_actor_contact(rig, p, actor)
		if p is MimicDecoy:
			actor.visible = p.ready_to_show()
			if not actor.visible:
				(rig["contact"] as Node3D).visible = false
		actor.basis = laid * Basis(Vector3.UP, float(c3.model_yaw))         # zwrot postaci: obrót z animacją (Char3D.TURN_TIME), nie odbicie lustrzane
		# pusty magazynek: licznik jest własnością modelu broni (nowa broń, część albo nacięcie = nowy licznik od zera)
		var pose = c3._parts_pose
		if pose != null:
			var same: bool = rig.get("mag_pose") == pose
			if same and int(pose.mag_dropped_seq) > int(rig["mag_seq"]) and _drops_mag(p, rig):
				_spawn_dropped_mag(pose.loose_mag(), actor.global_transform * (pose.mag_drop_xform as Transform3D), p)
			rig["mag_pose"] = pose
			rig["mag_seq"] = int(pose.mag_dropped_seq)
		c3._on_screen = true                       # poza liczymy zawsze (bez powiadomień o ekranie 2D)
	for p in _rigs.keys():
		if not alive.has(p) or not is_instance_valid(p):
			_release_rig(p)
			_rigs.erase(p)

## Model kolegi, przy którym `p` klęka (char3d.gd CARE_KINDS): przy apteczce najbliższy stojący, przy podnoszeniu i defibrylatorze najbliższy
## leżący. Zakres rąk sprawdza `care_for`; każdy gracz liczy to u siebie, bo cel czynności nie jest replikowany.
func _care_patient(p: Node2D, c3: Node) -> Node:
	if not (c3.work_kind in Char3D.CARE_KINDS):
		return null
	var lying: bool = c3.work_kind != "heal_ally"
	var best: Node = null
	var best_d := INF
	for q in _rigs:
		if q == p or not is_instance_valid(q) or bool(q.dead) != lying or absf(q.global_position.y - p.global_position.y) > 30.0:
			continue
		if q is MimicDecoy and (c3.work_kind != "revive" or bool(p.get("is_bot"))):
			continue                                               # defibrylator, apteczka i bot wybierają tylko prawdziwych graczy (player.gd `_defib_target`)
		if not lying and int(q.hp) >= int(q.max_hp()):         # zdrowego nikt nie opatruje (player.gd `_medkit_target`)
			continue
		var d := absf(q.global_position.x - p.global_position.x)
		if d < best_d and q.get("c3d") != null and is_instance_valid(q.c3d):
			best_d = d
			best = q.c3d
	return best

func _make_rig(p: Node, c3: Node) -> void:
	var actor := Node3D.new()
	actor.name = "Actor_" + String(p.name)
	_world.add_child(actor)
	var model: Node = c3._char_node
	var gun: Node = c3._gun
	var root: Node = c3._root3d
	model.reparent(actor, false)
	if gun != null:
		gun.reparent(actor, false)
	# kopie siatek z warstwy normalnych (przebieg normalnych sprite'a 2D) chowamy; siatki modelu i broni przenosimy na warstwę graczy
	for mi in actor.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.layers == 2:
			m.visible = false
		else:
			m.layers = LAYER_ACTORS
	if c3._gun_n != null:
		c3._gun_n.visible = false
	c3._vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	c3._vpn.render_target_update_mode = SubViewport.UPDATE_DISABLED
	c3._sprite.visible = false
	# cień gracza w świecie: kopie siatek „tylko cień” w warstwie świata (lampy z cieniem świecą tylko na nią) — `shadow_casts.gd`
	_rigs[p] = {"actor": actor, "model": model, "gun": gun, "root": root, "casts": ShadowCasts.add(actor, LAYER_ACTORS, LAYER_WORLD)}
	_ready_to_fall(p, c3)                         # otoczka skóry ragdolla powalonego teraz (zwykle pod planszą), nie przy pierwszym upadku w walce

## Otoczka ragdolla modelu gracza (`prepare_rag_hull`). Stojący udawany gracz nie upada: po demaskacji ciało przejmuje model wroga.
func _ready_to_fall(p: Node, c3: Node) -> void:
	if not (p is MimicDecoy) or p.dead:
		c3.prepare_rag_hull()

func _release_rig(p) -> void:
	if not _rigs.has(p):
		return
	var rig: Dictionary = _rigs[p]
	if rig.has("wfx"):                                         # efekty strzału 3D: zwolnij i przywróć rysunek 2D
		if is_instance_valid(rig["wfx"]["root"]):
			(rig["wfx"]["root"] as Node).queue_free()
	ShadowCasts.clear(rig.get("casts", []))                       # kopie cienia nie wracają do świata Char3D
	if rig.get("contact") != null and is_instance_valid(rig["contact"]):
		(rig["contact"] as Node).queue_free()
	var c3 = p.get("c3d") if is_instance_valid(p) else null
	if c3 != null and is_instance_valid(c3):
		var root: Node = rig["root"]
		if is_instance_valid(rig["model"]) and is_instance_valid(root):
			(rig["model"] as Node).reparent(root, false)
		for slot: String in Char3D.RIG_SLOTS:
			var part = rig.get(slot)
			if part != null and is_instance_valid(part) and is_instance_valid(root):
				(part as Node).reparent(root, false)
		if is_instance_valid(root):
			for mi in root.find_children("*", "MeshInstance3D", true, false):
				var m := mi as MeshInstance3D
				if not m.visible and m.layers == 2:
					m.visible = true
				elif m.layers == LAYER_ACTORS:
					m.layers = 1
		c3._vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		c3._vpn.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		c3._sprite.visible = true
		if c3._gun_n != null:
			c3._gun_n.visible = true
	if is_instance_valid(rig["actor"]):
		(rig["actor"] as Node).queue_free()

## Kosmetyczne puste magazynki / zbiorniki spadające na ziemię przy przeładowaniu z pustego (obrót, odbicie od podłogi, stuk, leżą na boku).
var _dropped_mags: Array = []            ## [{node, v (m/s), w (rad/s), floor (m), t (s), bounces, p2 (px, dźwięk)}]
const DROPPED_MAG_MAX := 12
const DROPPED_MAG_SECS := 7.5

## Czy magazynek gracza ma upaść w tym świecie: nie na strzelnicy (`range_fx.gd` upuszcza własny), nie na jadącej drezynie i nie wtedy, gdy
## broń z ustawieniem REALISTIC zostawiła już podnoszalny magazynek (`pickup.gd` „mag”).
func _drops_mag(p: Node, rig: Dictionary) -> bool:
	if p.get("in_range") == true or float(rig.get("lift", 0.0)) > 0.1:
		return false
	var wc = p.get("weapons")                             # u klienta znajdźka przychodzi z serwera później niż ten moment animacji
	if wc != null and wc.is_owner() and wc.mag_on_ground:
		return false
	for it in get_tree().get_nodes_in_group("pickups"):
		if String(it.get("kind")) == "mag" and (int(it.get("arg")) & 0xff) == int(p.get("weapon")) and float(it.get("_t")) < 1.0 \
				and (it as Node2D).global_position.distance_to((p as Node2D).global_position) < 48.0:
			return false
	return true

func _spawn_dropped_mag(mag: Node3D, xf: Transform3D, p: Node2D) -> void:
	if mag == null:
		return
	mag.name = "DroppedMag"
	for mi: MeshInstance3D in mag.get_children():
		mi.layers = LAYER_ACTORS
		for s in mi.mesh.get_surface_count():                    # matowy: kontra postaci dawała na leżącym magazynku biały pasek
			var mat := mi.get_active_material(s)
			if mat is BaseMaterial3D:
				mat = mat.duplicate()
				mat.metallic = 0.0
				mat.metallic_specular = 0.1
				mi.set_surface_override_material(s, mat)
	_world.add_child(mag)
	mag.global_transform = Transform3D(xf.basis.orthonormalized(), xf * (mag.get_meta("at") as Vector3))
	var vel := Vector3(randf_range(-0.5, 0.5), randf_range(-0.6, -0.15), randf_range(0.15, 0.45))
	var ang := Vector3(randf_range(-6.0, 6.0), randf_range(-4.0, 4.0), randf_range(-8.0, 8.0))
	# podłoga pod miejscem upadku (strzelec może być w skoku, na schodach albo przy krawędzi): 0,45 s lotu
	var feet := Level3D.px_to_m(p.global_position)
	var at := p.global_position + Vector2((mag.global_position.x + vel.x * 0.45 - feet.x) / PX, -10.0)
	var hit := p.get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(at, at + Vector2(0.0, 600.0), Layers.FLOOR))
	var fl := Level3D.px_to_m(hit["position"] as Vector2).y if not hit.is_empty() else feet.y
	_dropped_mags.append({"node": mag, "v": vel, "w": ang, "floor": fl, "t": 0.0, "bounces": 0, "p2": p.global_position})
	while _dropped_mags.size() > DROPPED_MAG_MAX:
		var old: Dictionary = _dropped_mags.pop_front()
		if is_instance_valid(old["node"]):
			(old["node"] as Node).queue_free()

func _tick_dropped_mags(delta: float) -> void:
	for i in range(_dropped_mags.size() - 1, -1, -1):
		var m: Dictionary = _dropped_mags[i]
		m["t"] = float(m["t"]) + delta
		if not is_instance_valid(m["node"]) or float(m["t"]) > DROPPED_MAG_SECS:
			if is_instance_valid(m["node"]):
				(m["node"] as Node).queue_free()
			_dropped_mags.remove_at(i)
			continue
		var n: Node3D = m["node"]
		var v: Vector3 = m["v"]
		var w: Vector3 = m["w"]
		if w.length_squared() > 0.001:
			n.basis = Basis(w.normalized(), w.length() * delta) * n.basis
		if int(m["bounces"]) > 0:
			GunModel.settle(n, delta)
		var fl: float = float(m["floor"]) + GunModel.rest_height(n)
		if v == Vector3.ZERO:                                    # opada, w miarę jak kładzie się na płask
			n.position.y = fl
			continue
		v.y -= 9.81 * delta
		var p := n.position + v * delta
		if p.y <= fl and v.y < 0.0:
			p.y = fl
			v = Vector3(v.x * 0.55, -v.y * 0.28, v.z * 0.55)
			w *= 0.45
			var bc := int(m["bounces"])
			if bc < 2 and v.y > 0.25:
				Audio.play_variant_at("shell", 3, m["p2"] as Vector2, Audio.BUS_WEAPONS, -14.0 - 4.0 * float(bc), randf_range(0.54, 0.66))
			m["bounces"] = bc + 1
			if v.y < 0.18:
				v = Vector3.ZERO
				w = Vector3.ZERO
		p.y = maxf(p.y, fl)                                      # po odbiciu może się obracać szybciej, niż wznosić
		n.position = p
		m["v"] = v
		m["w"] = w

# ---------------------------------------------------------------- billboardy (wrogowie i reszta animowanych sprite'ów)

## Nowy węzeł z kontraktem widoku wroga (`view_info`): w najbliższej klatce przegląd grup (`_sync_enemies`) dobierze mu model.
func _on_node_added(n: Node) -> void:
	if n.has_method("view_info"):
		_enemy_scan = true

## Rodzaj wroga, jeśli ma model 3D (`enemy3d.gd`), inaczej "".
func _enemy_kind(n: Node) -> String:
	var k = n.call("view_info").get("kind") if n.has_method("view_info") else n.get("kind")        # rekwizyty w grupie „enemies” (skrzynie, beczki) nie mają kontraktu ani modelu
	return String(k) if k != null and Enemy3D.has_model(String(k)) else ""

const ENEMY_Z := 0.3                      ## m: modele wrogów przed płaszczyzną gry
const CLASH_NEAR_PX := 14.0               ## px do ciała gracza, od których twardy wróg schodzi do płaszczyzny gry (0 przy styku)…
const CLASH_DEEP_PX := 6.0                ## …i px zachodzenia, przy których jest już w głębi
const CLASH_BACK_Z := -0.45               ## m: pół szerokości Łupacza i gracza
const LANE_PROBE := [0.0, 24.0, -10.0]     ## px od środka wilka wzdłuż biegu: gdzie pod łapami sprawdza, czy grunt jest szeroki (`_lane_ground`)
const LANE_POST_PX := 20.0                 ## px od osi stempla: tu obiegający mija go przodem

## Skąd zabita Ćma szuka gruntu [px od `at`]: tuż nad sobą, spod stropu (szkło uniesione w skałę nad głową gracza) niżej, a ze szkła wsuniętego
## w ścianę — obok niej. Najpierw po stronie najbliższego gracza, żeby nie wypaść za cienką ścianą; druga strona, gdy po jego jest sama skała.
static func _moth_free(co: CollisionObject2D, space: PhysicsDirectSpaceState2D, mask: int, at: Vector2) -> Vector2:
	var side := -1.0
	var near := 80.0
	var tries: Array[Vector2] = [Vector2(0.0, -1.0), Vector2(0.0, 1.0)]
	var over := false                                                # nad tułowiem gracza: skała nad nią to strop
	for p in co.get_tree().get_nodes_in_group("players"):
		var to: Vector2 = (p as Node2D).global_position - at
		if to.length() < near and not (p as Node).is_queued_for_deletion():
			near = to.length()
			side = signf(to.x) if absf(to.x) > 1.0 else side
			over = to.y > 9.0
	if over:
		for d in MOTH_CLEAR_PX:
			tries.append(Vector2(0.0, d))
	for s in [side, -side]:
		for d in MOTH_CLEAR_PX:
			for dy in [-1.0, 1.0]:
				tries.append(Vector2(d * s, dy))
	var q := PhysicsPointQueryParameters2D.new()
	q.collision_mask = mask
	for t in tries:
		q.position = at + t
		if space.intersect_point(q, 1).is_empty():
			return t
	return Vector2(0.0, -1.0)

## m spadania zwłok spod stóp `at` (px świata 2D) do gruntu, którego trzyma się wróg `src` (CORPSE_DROP_MAX_PX bez gruntu; 0 — stoi).
## Promienie spod środka i obu krańców kształtu ruchu (`CollisionShape2D`, 1 px od boków): najbliższy grunt pod ciałem podpiera zwłoki,
## więc wróg na krawędzi kładki albo stopnia, z kształtem jeszcze na niej, nie zsuwa się w dół w ścianę stopnia.
## Raz na śmierć, więc zapytanie bez wspólnego obiektu (test_enemy_motion.gd woła bez widoku 3D).
static func corpse_drop(src: Node2D, at: Vector2) -> float:
	var co := src as CollisionObject2D
	if co == null or not co.is_inside_tree():
		return 0.0
	var half := 0.0
	var cs := co.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if cs != null and cs.shape is RectangleShape2D:
		half = maxf((cs.shape as RectangleShape2D).size.x * 0.5 * absf(cs.global_scale.x) - 1.0, 0.0)
	var space := co.get_world_2d().direct_space_state
	var mask := co.collision_mask & ~(1 << 9)                        # bez muru ognia (enemy.gd FIRE_BIT 10): ogień nie podtrzymuje zwłok
	var up := 6.0
	if co.is_in_group("moths"):
		var free := _moth_free(co, space, mask, at)                  # lata tuż pod stropem: promień zaczęty 6 px wyżej tkwił w skale i zwłoki zostawały w powietrzu
		at.x += free.x
		up = -free.y
		mask |= 1 << 4                                               # żywa ćma przelatuje przez kładki (enemy_moth.gd), martwa na nich leży
	var px := CORPSE_DROP_MAX_PX
	for dx in [0.0, -half, half]:
		var foot := at + Vector2(dx, 0.0)
		var q := PhysicsRayQueryParameters2D.create(foot + Vector2(0.0, -up), foot + Vector2(0.0, CORPSE_DROP_MAX_PX),
				mask, [co.get_rid()])
		q.hit_from_inside = true                                     # zaczęty w bryle: trafia od razu, zwłoki nie spadają
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			px = minf(px, float((hit["position"] as Vector2).y) - at.y)
		if half == 0.0:
			break
	return px * Level3D.PX if px > CORPSE_DROP_MIN_PX else 0.0

var _front_lane: Array[Vector3] = []       ## wilki na pasie bliżej kamery niż ENEMY_Z: [px x, px y stóp, m przed ENEMY_Z] (krew z trafień, `_lane_lift`)
var _front_nest := Vector3.ZERO            ## tak samo gniazdo przed Żyłą, ale na całą jego wysokość (strefa trafień 30 px)
const NEST_FRONT_Z := 1.25                 ## m: gniazdo w hali stoi 16 px od śpiącej Żyły, więc przy ENEMY_Z całe siedziało w jej ciele i nie było widać celu misji
const NEST_BOSS_PX := 48.0                 ## …tyle od niej w poziomie to jeszcze jej ciało
const NEST_LIGHT_Z := 0.8                  ## m bliżej kamery niż zwykłe światło: przy 1 m stało w samej skórze i dół gniazda świecił jak lawa
const NEST_FLAMES := 64                    ## języki ognia w pierścieniu przy pełnej jakości efektów
const NEST_FIRE_R := 0.92                  ## m: pierścień płomieni tuż za skorupą
const NEST_FRONT_S := 0.6                  ## s po zniszczeniu: bryzg pęknięcia też przed Żyłą, a potem jej krew zostaje przy niej

## Głębokość gniazda, liczona raz: Żyła przenosi się dopiero po zniszczeniu wszystkich, a kikut nie może przeskoczyć. Tylko widok.
static func nest_z(src: Node2D, bosses: Array) -> float:
	for b in bosses:
		var d: Vector2 = (b as Node2D).global_position - src.global_position
		if absf(d.x) < NEST_BOSS_PX and absf(d.y) < 24.0:
			return NEST_FRONT_Z
	return ENEMY_Z

## Grunt pod wilkiem biegnącym w stronę `run` (enemy3d.gd `Ground`): lita bryła na całą głębokość, wąsko (pomost, skrzynia, krawędź) albo peron
## przy torowisku, którego przednia część jest obniżona.
func _lane_ground(feet: Vector2, run: float) -> int:
	if _level == null or not _level.has_method("cell_shape"):
		return Enemy3D.Ground.SOLID
	var r := int(floorf((feet.y + 3.0) / 16.0))
	var out: int = Enemy3D.Ground.SOLID
	for at in LANE_PROBE:
		var c := int(floorf((feet.x + float(at) * run) / 16.0))
		if Shell3D.in_trench(c, r):
			return Enemy3D.Ground.TRENCH
		if float(_level.call("cell_shape", c, r)) < 1.0:
			out = Enemy3D.Ground.NARROW
	return out

func _post_near(feet: Vector2) -> bool:
	for n in get_tree().get_nodes_in_group("supports"):
		var at: Vector2 = (n as Node2D).global_position
		if absf(at.x - feet.x) < LANE_POST_PX and absf(at.y - feet.y) < 24.0:
			return true
	return false

## m, o które wybuch cząsteczek w `pos` (px) wychodzi ku kamerze: krew z wilka na przednim pasie nie może zostać w jego ciele.
func _lane_lift(pos: Vector2) -> float:
	for w in _front_lane:
		if absf(w.x - pos.x) < 14.0 and pos.y < w.y + 4.0 and pos.y > w.y - 18.0:
			return w.z
	if absf(_front_nest.x - pos.x) < 14.0 and pos.y < _front_nest.y + 4.0 and pos.y > _front_nest.y - 34.0:
		return _front_nest.z
	return 0.0

## m, o które to gniazdo stoi przed ENEMY_Z (światła, płomienie, iskry). Po węźle, nie po pozycji: wilk na przednim pasie biegnący obok
## przesuwałby je na chwilę ku kamerze.
func _nest_lift(id: int) -> float:
	var st: Dictionary = _estate.get(id, {})
	if st.has("cz"):
		return float(st["cz"]) - ENEMY_Z
	var n := instance_from_id(id) as Node2D                      # daleko od kamery widok jeszcze go nie postawił
	return nest_z(n, get_tree().get_nodes_in_group("boss")) - ENEMY_Z if n != null and n.is_inside_tree() else 0.0

static func clash_z(gap: float) -> float:
	if gap >= CLASH_NEAR_PX:
		return ENEMY_Z
	return ENEMY_Z * gap / CLASH_NEAR_PX if gap > 0.0 else CLASH_BACK_Z * minf(-gap / CLASH_DEEP_PX, 1.0)

## Wrogowie z modelem 3D: model stoi na pozycji węzła 2D, poza z nazwy animacji sprite'a (`Body`), sprite'y 2D są przezroczyste.
func _sync_enemies(delta: float) -> void:
	Enemy3D.wound_budget = WOUND_BUDGET
	_moth_lamps.clear()
	_moth_seats.clear()
	_moth_clock += delta
	while not _moth_scares.is_empty() and _moth_clock - float(_moth_scares[0][1]) > 0.15:
		_moth_scares.pop_front()
	_crate_grips.clear()
	# model wroga kosztuje ok. 10–20 ms (scena GLB, szkielet, materiały): przy budowie mapy wszystkie naraz, w grze (finał 1.1 wypuszcza
	# 6 wrogów w jednej klatce, gniazda, wędrowcy) najwyżej ENEMY_MODELS_PER_FRAME na klatkę
	var budget := 1000 if _life < _spawn_burst_until else ENEMY_MODELS_PER_FRAME
	# grupy przeglądamy tylko, gdy coś mogło przybyć (`_on_node_added`) albo model czeka w kolejce, plus zapas co ENEMY_RESCAN_EVERY klatek:
	# co klatkę było to ok. 0,5 ms w walce (127 węzłów, skrzynie i beczki bez modelu sprawdzane za każdym razem)
	var scan := _enemy_scan or Engine.get_process_frames() % ENEMY_RESCAN_EVERY == 0
	_enemy_scan = false
	for g in (["enemies", "roamers", "boss", "nests"] if scan else []):
		for n in get_tree().get_nodes_in_group(g):
			if not (n is Node2D) or n.is_queued_for_deletion():
				continue
			var id: int = n.get_instance_id()
			if _enemies.has(id) or _no_model.has(id):
				continue
			var k := _enemy_kind(n)
			if k == "":
				if not n.has_method("view_info"):
					_no_model[id] = true                  # rekwizyt na stałe; wróg z `view_info` bez modelu może jeszcze dostać rodzaj
				continue
			for c in n.get_children():
				if c is AnimatedSprite2D:
					(c as AnimatedSprite2D).self_modulate = Color(1, 1, 1, 0)
			if budget <= 0:
				_enemy_scan = true
				continue                                  # model w następnej klatce (sprite 2D już przezroczysty)
			budget -= 1
			var e := Enemy3D.new()
			e.life_seed = hash(String(n.name)) & 0x7fffffff          # oddech i tiki w spoczynku (IDLE_PLAN.md A1): ziarno z nazwy wroga, nie wspólna faza
			e.pack_no = Enemy3D.pack_number(String(n.name))              # wataha: pas w głębi i układ blizn (enemy3d.gd `lane_step`)
			var about: Dictionary = n.call("view_info") if n.has_method("view_info") else {}
			e.leader = bool(about.get("leader", false))
			var outfit := String(about.get("outfit_model", ""))
			if Corpse3D.OUTFITS.has(outfit):
				e.model_path = String(Corpse3D.OUTFITS[outfit])     # Mimik-zwłoki wstaje w stroju ciała, które udawał (MIMIC_PLAN.md M7)
			elif outfit.begins_with("res://") and ResourceLoader.exists(outfit):
				e.model_path = outfit                               # Mimik jako powalony kolega wstaje w modelu kolegi (M9)
			e.set_meta("outfit", outfit)
			if not e.setup(k, k == "stalker" or (Enemy3D.SPEC.get(k, {}) as Dictionary).has("veil")):
				e.free()
				_enemies[id] = [n, null]                  # bez modelu nic nie widać (wszystkie rodzaje mają modele)
				continue
			# świat wokół modelu (CLEARANCE_PLAN.md): dłonie pod stropem i przed ścianą, schylanie wysokich (enemy3d `_cap_hand`, `_clamp_reach`,
			# `_squeeze_pose`); Stalker przenika przeszkody — dostaje zajętość kafli do krawędzi przenikania (`cells`, `_phase_update`), a strop tylko ze skały (ST4.1)
			if n.has_method("headroom_at"):
				e.ceiling = Callable(n, "headroom_at")
			if n.has_method("wall_at"):
				e.wall = Callable(n, "wall_at")
			e.rag_space = _corpse_space()         # pełny ragdoll zwłok: ściany i pomosty z kafli mapy, inne zwłoki (enemy_ragdoll.gd)
			if EnemyDefs.DEFS.has(k):
				e.body_half = ((EnemyDefs.DEFS[k] as Dictionary).get("size", Vector2(16, 16)) as Vector2).x * 0.5
			if k == "stalker" and _level != null and _level.has_method("cell_shape"):
				e.cells = Callable(_level, "cell_shape")
			_set_layer(e, LAYER_WORLD)
			e.eye_light_layers(LAYER_WORLD, LAYER_ACTORS)
			_world.add_child(e)
			_enemies[id] = [n, e]
			if k == "mimik":
				_mimics[id] = n
	var cam_x := _cam_a.global_position.x
	var planes := _cam_a.get_frustum()
	var frame_no := Engine.get_process_frames()
	var enemy_i := 0
	_front_lane.clear()
	_front_nest = Vector3.ZERO
	for id in _enemies.keys():
		enemy_i += 1
		var pair: Array = _enemies[id]
		var src_v = pair[0]
		var e_v = pair[1]
		if not is_instance_valid(src_v) or (src_v as Node).is_queued_for_deletion():
			if e_v != null and is_instance_valid(e_v):
				(e_v as Node).queue_free()
			_enemies.erase(id)
			_estate.erase(id)
			_resting_ids.erase(id)
			continue
		if e_v == null:
			continue
		# poza kadrem nie widać ani pozy, ani pozycji modelu: reszta tej pętli (view_info, klipy, zegary) wystarczy co kilka klatek, po kolei. Wejście w kadr
		# spóźnia się najwyżej o 3 klatki, a promień testu kadru (ENEMY_CULL_R) ma zapas większy niż droga wroga w tym czasie.
		var st_skip: Dictionary = _estate.get(id, {})
		if bool(st_skip.get("off", false)) and not bool(st_skip.get("moth_on", false)) and (frame_no + enemy_i) % OFFSCREEN_ENEMY_EVERY != 0 and not (src_v.has_method("just_shown") and src_v.just_shown()):
			st_skip["off_dt"] = float(st_skip.get("off_dt", 0.0)) + delta
			continue
		var enemy_dt: float = delta + float(st_skip.get("off_dt", 0.0))
		var e: Node3D = e_v
		var src: Node2D = src_v
		# Śpiący daleko za kadrem nie potrzebuje kolejnego opisu pozy. Zachowaj
		# sprawdzenia śmierci, pobudki i powrotu kamery. AI nadal pracuje w 2D.
		if st_skip.get("off", false) and not _mimics.has(id) and not e.visible and absf(src.global_position.x * PX - cam_x) > 95.0 \
				and st_skip.get("alive", false) and src.get("alive") == true and src.get("active") == false:
			st_skip["off_dt"] = 0.0
			continue
		var body := src.get_node_or_null("Body") as AnimatedSprite2D
		# zdarzenia z symulacji 2D → klipy modelu: śmierć (alive = false; węzeł jest tylko chowany), trafienie (błysk), atak (koniec zapowiedzi)
		var st: Dictionary = _estate.get(id, {"alive": true, "wind": false, "py": NAN, "vy": 0.0})
		st["off_dt"] = 0.0
		var info: Dictionary = src.call("view_info")                          # kontrakt widoku (enemy.gd: view_info) — wszystkie rodzaje z modelem go mają
		var pos := Level3D.px_to_m(body.global_position if body != null else src.global_position)      # po `view_info`: Ćma u klienta wraca w nim po restarcie do gniazda
		if info.has("outfit_model") and bool(info["alive"]) and String(info["outfit_model"]) != String(e.get_meta("outfit", "")):
			e.queue_free()                                                     # Mimik zmienił przebranie (co-op ↔ solo, M9; dołączający przed pierwszą paczką): model od nowa w tym stroju
			_enemies.erase(id)
			_estate.erase(id)
			_resting_ids.erase(id)
			_enemy_scan = true
			continue
		var kd := String(info["kind"])
		var alive: bool = bool(info["alive"])
		var winding: bool = bool(info["winding"])
		if _mimics.has(id):
			_take_disguise(id, e, src, info, st, pos)
		if bool(st["alive"]) and not alive:
			if info.has("shell"):
				e.call("plates_now", info)                                 # Łupacz: wybuch rozbija płyty i zabija w tej samej chwili
			# upadek od strony zabójczego trafienia; zabity w powietrzu albo pod sufitem spada na grunt (enemy3d.gd `die`)
			var died := body.global_position if body != null else src.global_position
			if st.has("moth_goal"):
				# Ćma spada stamtąd, gdzie ją widać: w chwili ciosu symulacja jest już o krok zamachu dalej, a u klienta wraca do spóźnionej pozycji z sieci.
				# Poza kadrem model stoi tam, gdzie widziano go ostatnio, więc tam liczy się symulacja
				if e.visible:
					st["moth_dead"] = e.position
					died = Vector2(e.position.x, -e.position.y) / PX
					_moth_scares.append([e.position, _moth_clock])
					var fling := _moth_fling(src, died, float(info.get("hit_from", 0)), int(info.get("seat", 0)))
					st["moth_fling"] = fling
					died.x += fling / PX
				_moth_layer(e, st, false)
			var drop := corpse_drop(src, died)
			if drop <= 0.01 and float(st.get("moth_fling", 0.0)) != 0.0:                   # nie ma dokąd spaść (przy ziemi albo odrzut na stopień): bez ślizgu po gruncie
				died.x -= float(st["moth_fling"]) / PX
				st["moth_fling"] = 0.0
				drop = corpse_drop(src, died)
			if kd == "cma" and drop > 0.0:
				drop += minf(Wetland3D.wade_at(_wade, died + Vector2(0.0, drop / PX)), Liquid3D.LIQUID_SINK)      # opada na taflę, a nie na krawędź kafla nad nią
			e.call("die", float(info.get("hit_from", 0)), drop, float(st["vy"]))
			if bool(info.get("gone", false)) or st.has("lay"):              # `lay`: zginął, leżąc (`_lay_down`)
				e.set("finished", true)                                    # zniszczone, zanim ten gracz dołączył (nest.gd): bez spóźnionej śmierci
		elif not bool(st["alive"]) and alive:
			_resting_ids.erase(id)
			st.erase("rested")
			st.erase("lay")
			for k in ["moth_goal", "moth_rest", "moth_host", "moth_dead", "moth_fling", "moth_scare", "moth_glow", "moth_glass"]: st.erase(k)          # Ćma zaczyna u siebie, także zabita tam, gdzie widok jej już nie prowadził
			e.call("revive")
		var dying: bool = not alive and not bool(e.get("finished"))
		var flash: bool = body != null and bool(info["flash"])
		if kd == "zerca":
			_drag_info(src, info, st, enemy_dt)                            # ciągnie porwanego: przodem do niego, idzie tyłem (enemy3d.gd `_drag_to`)
		var crate_grip_id := 0
		var crate_grip_prog := 0.0
		if alive and winding and int(info.get("sp", 0)) == 3 and kd == "wolek":
			var cname := String(info.get("throw_crate", ""))
			if cname != "":
				var target_prop := _find_prop_by_name(cname)
				if target_prop != null and target_prop.visible and not bool(target_prop.get("exploded")):
					var rel: Vector2 = target_prop.global_position - src.global_position
					if absf(rel.x) <= 34.0 and absf(rel.y) <= 18.0 and not _prop_has_player(target_prop):
						crate_grip_id = target_prop.get_instance_id()
						var wdur := maxf(float(info.get("windup_duration", 0.8)), 0.001)
						crate_grip_prog = clampf(1.0 - float(info.get("windup_remaining", 0.0)) / wdur, 0.0, 1.0)
					else:
						info["throw_crate_rel"] = rel
		if kd == "stalker":
			e.set("climb_sink", float(st.get("wade", 0.0)))                    # podpory na krawędzi schodzą pod taflę razem z ciałem (ST2.5)
		e.call("motion_context", info)
		e.call("track_hits", info)                                         # reakcja na każde trafienie (`hit_seq`, A6); bez licznika — na początek błysku
		var near: bool = absf(pos.x - cam_x) < 90.0
		var broke := false
		if alive and body != null:
			if attack_began(info, st, winding, near):
				e.call("trigger", "attack", String(info.get("attack_action", "")))
				if String(info.get("attack_action", "")) == "throw":
					for cid in _crate_holds:                               # rzut skrzynią (L5): skrzynia w jego dłoniach przechodzi w lot (`_crate_hold`)
						if int(_crate_holds[cid]["enemy"]) == id:
							_crate_holds[cid]["thrown"] = true
				if String(info.get("attack_action", "")) == "smash" and int(st.get("attack_seq", -1)) >= 0:
					# pięści Wołka w grunt (raport Wolek-AAA L6): huk, pył, okruchy, ślad, pył ze stropu i wstrząs — u każdego peera z kontraktu widoku
					var at := src.global_position + Vector2((-1.0 if body.flip_h else 1.0) * EnemyFx.SMASH_REACH, 0.0)
					EnemyFx.smash(src.get_parent(), at, -1.0 if body.flip_h else 1.0, feet_surface(at))
				elif String(info.get("attack_action", "")) == "cleave":
					_cleave_fx(e, src)
				elif String(info.get("attack_action", "")) == "summon_break":
					broke = near
		st["alive"] = alive
		st["wind"] = winding
		st["attack_seq"] = int(info.get("attack_seq", 0))
		st["near"] = near
		_estate[id] = st
		var show: bool = (src.is_visible_in_tree() or dying) and body != null and not bool(info.get("as_corpse", false)) 				and not bool(info.get("as_downed", false)) and not bool(info.get("hidden", false)) and float(info.get("rise", -1.0)) < 0.0 and not _decoys.has(id)     # Mimik-zwłoki i powalony (także wstający, M7, M9): `_sync_corpses`, `_sync_downed`
		if dying and not near:
			_resting_ids.erase(id)
			e.set("finished", true)
		if not (show and near and not (not alive and bool(e.get("finished")))):
			if alive and near and not show and e.visible and kd == "lupacz" and int(info["sp"]) == EnemyDefs.Mole.SP_UNDER:
				if e.call("burrow_sink", enemy_dt):
					continue
			if alive and near and not show and e.visible and e.call("fades") and e.call("ghost_fade", enemy_dt):
				continue                                                       # rozpływa się w mroku tam, gdzie go widziano (ST2.4; Żerca po posiłku: raport Zerca-AAA O8)
			e.visible = false
			if alive and bool(info.get("hidden", false)) and kd == "lupacz":
				e.call("burrow_gone")
			st["off"] = not dying and not (near and _mimics.has(id)) and not _decoys.has(id) and not src.is_in_group("boss") and kd != "stalker" and float(info.get("rise", -1.0)) < 0.0      # wstający Mimik: model wroga gotowy w klatce, w której ciało znika
			continue
		# poza kadrem kamery świata model jest ukryty, a szkielet nie jest liczony (klipy, IK, podparcie stóp: ok. 0,3 ms na wroga) —
		# biegną tylko zegary klipów i prędkości, więc po wejściu w kadr poza toczy się dalej. W walce na z1_m2 pozowano 46 wrogów
		# na klatkę, w kadrze było kilkunastu. Promień sfery z zapasem na wysokość modelu i wychylenia (bossowie są więksi).
		var on_screen := _in_frustum(pos + Vector3(0.0, 1.2, 0.0), ENEMY_CULL_R * (3.0 if src.is_in_group("boss") else 1.0), planes)
		e.visible = on_screen
		e.set("skip_skeleton", not on_screen)
		st["off"] = not on_screen and not dying and not src.is_in_group("boss") and kd != "stalker"
		stat_near += 1
		stat_screen += 1 if on_screen else 0
		SessionLog.screen_enemies += 1 if on_screen else 0
		var sp_v2 = float(st.get("vx", 0.0))
		var moth := kd == "cma"                                        # rój to dziesiątki modeli: bez brodzenia, kroków i podpór stóp, których nie ma
		var wades: bool = not moth and kd != "nest" and kd != "vein" and kd != "leech"
		st["wade"] = _wade_step(float(st.get("wade", 0.0)), src.global_position) if wades else 0.0
		if kd == "stalker":
			e.set("climb_sink", float(st["wade"]))
		# kontakt z graczem (`clash_gap`, enemy_mole.gd): modele wrogów stoją 0,3 m przed płaszczyzną gry i z bliska łapa mijała nogę gracza.
		# Twardy wróg wchodzi w jego płaszczyznę, a gdy gracz przeciska się obok — ustępuje w głąb (gracz rysuje się zawsze przed wrogami)
		if moth:
			st["cz"] = ENEMY_Z
		elif (Enemy3D.SPEC.get(kd, {}) as Dictionary).has("lanes"):
			var run := signf(pos.x - e.position.x)
			st["cz"] = e.call("lane_step", info, pos.x, _lane_ground(src.global_position, run), bool(info.get("arcing", false)) and _post_near(src.global_position))
			if alive and on_screen and float(st["cz"]) > ENEMY_Z:
				_front_lane.append(Vector3(src.global_position.x, src.global_position.y, float(st["cz"]) - ENEMY_Z))
		elif kd == "nest":
			if not st.has("cz"):
				st["cz"] = nest_z(src, get_tree().get_nodes_in_group("boss"))
			if float(st["cz"]) > ENEMY_Z and (alive or float(e.get("_dead_t")) < NEST_FRONT_S):
				_front_nest = Vector3(src.global_position.x, src.global_position.y, float(st["cz"]) - ENEMY_Z)
		else:
			st["cz"] = lerpf(float(st.get("cz", ENEMY_Z)), clash_z(float(info.get("clash_gap", INF))), 1.0 - exp(-10.0 * enemy_dt))
		var desired := pos + Vector3(0.0, -float(st["wade"]) - float(e.call("death_drop")), float(st["cz"]))     # brodzenie: tafla (warstwa świata) sama zakrywa zanurzone nogi; zwłoki spadają
		if moth:
			desired = _moth_place(e, src, st, info, desired, enemy_dt)
		# Serwer po trafieniu natychmiast odsuwa Stalkera. Model najpierw pokazuje kontakt,
		# potem płynnie odtwarza cofnięcie; klienci już interpolują pozycję symulacji.
		# Tylko chwyt: gesty (odrzut, wabik, cios w barykadę) też są klipem „attack”, a model wlókłby się za ciałem i skakał na końcu gestu.
		if st.has("ds"):
			desired += Vector3((st["ds"] as Vector3).x * PX, -(st["ds"] as Vector3).y * PX, (st["ds"] as Vector3).z)      # chwyt i obrót pary (`_drag_info`)
		if kd == "stalker" and NoiseMgr.is_server() and String(e.get("_clip")) == "attack" and String(e.get("_motion_name")) == "grab" \
				and e.position.distance_to(desired) < 4.0:
			var retreat_weight := 0.0 if bool(e.get("_contact_frame")) else 1.0 - exp(-14.0 * delta)
			e.position = e.position.lerp(desired, retreat_weight)
		else:
			e.position = desired
		if wades and on_screen:
			_splash_update(e, src.global_position, sp_v2, LAYER_WORLD, float(st["wade"]))
		var sf := body.sprite_frames
		var anim: StringName = info.get("anim", body.animation)      # rodzaj może podać stan, którego arkusz 2D nie ma (szarża Ślepca: „run”)
		var nfr := sf.get_frame_count(anim) if sf != null and sf.has_animation(anim) else 1
		var lp := sf.get_animation_loop(anim) if sf != null and sf.has_animation(anim) else true
		var md: Color = body.modulate if alive else Color.WHITE
		# sygnały z 2D przekazywane kolorem (biały błysk trafienia, czerwone pulsowanie zapowiedzi ciosu) w 3D pokazuje animacja modelu:
		# klip trafienia i krew, poza zapowiedzi / wstanie z siadu i rozżarzone oczy — model nie zmienia koloru
		if flash or winding:
			md = Color(1.0, 1.0, 1.0, md.a)
		if info.has("skin"):                                              # Pijawka: zakrwawienie skóry od fazy zostaje przy trafieniu, w zapowiedzi i po śmierci
			md = Color(info["skin"] as Color, md.a)
		# prędkość pionowa z przesunięcia (u klientów węzeł wroga ma tylko pozycję): skok / spadanie → poza lotu w modelu 3D
		var ypx := body.global_position.y if body != null else src.global_position.y
		var vy_now := 0.0
		if not is_nan(float(st["py"])) and enemy_dt > 0.0 and enemy_dt < 0.1:
			vy_now = (ypx - float(st["py"])) / enemy_dt
		st["py"] = ypx
		var xpx := body.global_position.x if body != null else src.global_position.x
		var vx_now := 0.0 if moth else GaitSpeed.update(st, xpx, enemy_dt)      # z drogi między krokami symulacji, nie z jednej klatki obrazu (gait_speed.gd)
		st["vx"] = lerpf(float(st.get("vx", 0.0)), vx_now, 0.5)
		st["vy"] = lerpf(float(st["vy"]), vy_now, 0.45)
		_estate[id] = st
		var ground := {}
		if alive and on_screen and not moth and absf(float(st["vy"])) < 55.0:
			var probes: Dictionary = e.call("ground_probes")
			var space := src.get_world_2d().direct_space_state
			var reach: bool = e.call("edge_feet")
			_probe_q.hit_from_inside = reach
			_probe_q.collision_mask = EDGE_MASK if reach else 1
			for side in probes:
				var point: Vector3 = probes[side]
				var origin := Vector2(point.x / Level3D.PX, -e.position.y / Level3D.PX)
				if reach:
					_edge_foot(space, side, origin, e.position, ground)       # Żerca: stopa nad pustką albo w ścianie stopnia staje na gruncie obok
					continue
				_probe_q.from = origin + Vector2(0, -8)
				_probe_q.to = origin + Vector2(0, 8)
				var hit := space.intersect_ray(_probe_q)
				if not hit.is_empty():
					var height: float = -float(hit["position"].y) * Level3D.PX - e.position.y
					if absf(height) <= 0.45:
						var normal: Vector2 = hit["normal"]
						ground[side] = {"height": height, "normal": Vector3(normal.x, -normal.y, 0.0)}
			_probe_q.hit_from_inside = false
			_probe_q.collision_mask = Layers.WORLD
		e.set("ground_profile", ground)
		e.set("heed", info.get("heed", Vector3.ZERO))                     # śpiący „prawie usłyszał” hałas: głowa w stronę źródła (IDLE_PLAN.md A5)
		e.call("pose", enemy_dt, anim, body.flip_h, md, float(body.frame) + body.frame_progress, nfr, lp, float(st["vy"]), int(info["sp"]), bool(info.get("alert", false)), vx_now, float(st.get("gd", 0.0)))      # faza kroku z przebytej drogi, także u obserwatora sieciowego
		if broke and on_screen:
			_priest_fx.shatter(id, info, e)                              # dopiero z pozą tej klatki: dłonie modelu sprzed niej mogły być gdzie indziej
		if alive and bool(e.get("fx_on")):
			_enemy_fx(e, src, body.flip_h, on_screen)
		if alive and on_screen and not Settings.reduce_fx and kd == "stalker":
			_damp_node().follow(e, _damp_cfg(), enemy_dt, winding)
		elif alive and on_screen and not Settings.reduce_fx and (Enemy3D.SPEC.get(kd, {}) as Dictionary).has("spit_fx"):
			_damp_node().spit(e, (Enemy3D.SPEC[kd] as Dictionary)["spit_fx"], enemy_dt, bool(e.call("drools")))      # Trzosek: ślina w postawie bojowej
		if dying:
			if e.call("take_death_contact") and (corpse_heard(kd, on_screen) or kd == "leech"):
				var feet := body.global_position + Vector2.DOWN * float(e.call("death_drop")) / Level3D.PX
				if kd == "leech":
					_leech_fall(e, src, on_screen)
				else:
					_corpse_sound(kd, feet)
			if not on_screen or bool(e.get("finished")):
				if _resting_ids.has(id):
					e.call("shorten_corpse")
					_resting_ids.erase(id)
			elif bool(e.get("_death_rest")) and not bool(st.get("rested", false)):
				st["rested"] = true
				e.set("corpse_hold", 6.0 if kd in ["wolek", "rzeznik", "lupacz", "zerca"] else 4.0)
				_resting_ids.append(id)
				if (Enemy3D.SPEC.get(String(info["kind"]), {}) as Dictionary).has("corpse_hold"):
					e.set("corpse_hold", float(Enemy3D.SPEC[String(info["kind"])]["corpse_hold"]))      # czas z danych modelu (Kapłan: 6 s jak inne duże ciała)
				if _resting_ids.size() > MAX_RESTING_BODIES:
					var old: Variant = _resting_ids.pop_front()
					if _enemies.has(old) and is_instance_valid(_enemies[old][1]):
						_enemies[old][1].call("shorten_corpse")
		if crate_grip_id != 0 and on_screen:
			_crate_grips[crate_grip_id] = [e, crate_grip_prog, id]

## Demaskacja: model wroga staje w pozie, stroju i ze sprzętem udawanego gracza (stojący) albo ciała, które właśnie wstało.
func _take_disguise(id: int, e: Node3D, src: Node2D, info: Dictionary, st: Dictionary, pos: Vector3) -> void:
	var alive := bool(info["alive"])
	if bool(info.get("disguised", false)) and alive:
		st.erase("taken")
		return
	if st.has("taken"):
		return
	if not alive and _lay_down(id, src, info, st):
		return
	var from: Node3D = null
	if not _decoy_shown(id):
		if alive and float(info.get("rise", -1.0)) >= 0.0:
			return
		from = _mimic_body(id, src)
		if from != null and float(from.get("rise_u")) < 0.0:
			from = null
	elif bool(info.get("rise_down", false)) and float(info.get("rise", -1.0)) >= 0.0:
		return                                                     # powalony najpierw wstaje (`_sync_downed`)
	var late: bool = from == null and float(info.get("since_reveal", -1.0)) >= LATE_S
	if from == null and not _decoy_shown(id):
		# dołączający po demaskacji: nie widział przebrania, ale strój ma ten sam co u reszty, a sprzęt już dawno leży gdzie indziej
		var c := _mimic_body(id, src)
		var worn: bool = _was_corpse(info) and c != null
		if worn:
			e.call("take_look", c._model)
		else:
			_wear_mate(e, info)
		if late:
			e.call("gear_gone")                                        # po stroju: `take_look` kopiuje też widoczność plecaka
		if not worn:
			if late and alive and info.get("mate") != null:
				return                                                 # model kolegi jeszcze się nie zbudował: strój i dodatki w następnej klatce (`_came_late`)
		st["taken"] = true
		_drop_decoy(id)
		return
	st["taken"] = true
	st["cz"] = 0.0                                                 # gracz stoi w płaszczyźnie gry, wróg przed nią: przechodzi tam płynnie
	st["wade"] = _wade_step(float(st.get("wade", 0.0)), src.global_position)
	e.position = pos + Vector3(0.0, -float(st["wade"]), 0.0)
	if from != null:
		e.call("take_corpse", from, 1.0 if absf(from.rotation.y) < 1.0 else -1.0)
		return
	var d: Node = _decoys[id]
	e.set("_lit_w", float(d.get("_lit")))
	e.set("_beam_t", float(d.get("_lit_t")))
	e.set("_beam_back", bool(d.get("_lit_back")))
	st["wade"] = float(_rigs[d].get("wade", 0.0))
	e.position.y = pos.y - float(st["wade"])
	e.call("take_over", _free_gear(d), signf(float(d.c3d.px_flip)))
	if late:
		e.call("gear_gone")
	else:
		d.call("hand_aura")
	_drop_decoy(id)

## Leżące ciało Mimika `id` (powalony kolega albo zwłoki), które widok ma zbudowane; null = brak.
func _mimic_body(id: int, src: Node2D) -> Node3D:
	var cp = src.get("_beh").corpse
	for pr in [_downed.get(id), _corpses.get(cp.get_instance_id()) if cp != null and is_instance_valid(cp) else null]:
		if pr is Array and pr[1] != null and is_instance_valid(pr[1]):
			return pr[1]
	return null

const LAY_RISE := 0.8                        ## zabity przed tą częścią wstawania opada z powrotem; później stoi i pada jak każdy wróg

## Mimik zginął, leżąc albo wstając: zostaje to samo ciało (corpse3d.gd `fall_back`), a model wroga się nie pokazuje. Bez tego trup z ziemi
## w jednej klatce stawał na nogi i padał drugi raz.
func _lay_down(id: int, src: Node2D, info: Dictionary, st: Dictionary) -> bool:
	var c := _mimic_body(id, src)
	if c == null or bool(info.get("gone", false)) or float(c.get("rise_u")) >= LAY_RISE or _decoys.has(id) and not _decoys[id].dead:
		return false
	if _decoy_shown(id):
		c.position = Level3D.px_to_m(src.global_position)
		c.call("lie_like", _free_gear(_decoys[id]))
	_drop_decoy(id)
	c.call("fall_back", float(info.get("since_reveal", -1.0)))
	st["taken"] = true
	st["lay"] = true
	return true

## Strój kolegi, którego Mimik udaje, na modelu `m` tej samej postaci (corpse3d.gd, enemy3d.gd).
func _wear_mate(m: Node3D, info: Dictionary) -> void:
	var mate = info.get("mate")
	var c3 = mate.get("c3d") if mate != null and is_instance_valid(mate) else null
	if c3 != null and is_instance_valid(c3) and c3.ready_ok and String(info.get("outfit_model", "")).get_file().get_basename() == String(c3._char_name):
		m.call("take_look", c3._char_node)

## Wspólna przestrzeń zwłok widoku (enemy_ragdoll.gd `Space`): zajętość kafli z poziomu (`cell_shape`: lite kafle, pomosty) i lista
## ciał, które opierają się o siebie. Świat 3D widoku leży w początku układu, płaszczyzna gry: x = px · PX, y = −px · PX.
func _corpse_space() -> EnemyRagdoll.Space:
	if _rag_space == null:
		_rag_space = EnemyRagdoll.Space.new()
		_rag_space.max_active = MAX_ACTIVE_RAGDOLLS
		_rag_space.max_starts = MAX_RAGDOLL_STARTS
	if not _rag_space.cells.is_valid() and is_instance_valid(_level) and _level.has_method("cell_shape"):
		_rag_space.cells = Callable(_level, "cell_shape")
	if _world != null and _world.is_inside_tree():
		_rag_space.plane = _world.global_transform.affine_inverse()
	return _rag_space

## Czy słychać upadek ciała: w kadrze każde, zza kadru tylko elitę z własnym dźwiękiem (`fall_snd`, Rzeźnik).
static func corpse_heard(k: String, on_screen: bool) -> bool:
	return on_screen or (Enemy3D.SPEC.get(k, {}) as Dictionary).has("fall_snd")

## Oddzielny od trafienia, wyłącznie lokalny dźwięk pierwszego kontaktu z podłożem.
func _corpse_sound(k: String, feet: Vector2) -> void:
	var surface := feet_surface(feet)
	var heavy := k in ["wolek", "rzeznik", "lupacz"]
	var own: Array = (Enemy3D.SPEC.get(k, {}) as Dictionary).get("fall_snd", [])
	if not own.is_empty():                                                    # Rzeźnik: cielsko i wypuszczony tasak zamiast wspólnego łomotu
		Audio.play_variant_at(String(own[0]), int(own[1]), feet, Audio.BUS_WORLD, float(own[2]) - (4.0 if surface == "water" else 0.0), float(own[3]))
		Audio.play_variant_at("step_" + surface, 5, feet, Audio.BUS_WORLD, -6.0 if surface == "water" else -10.0, 0.68)
		return
	Audio.play_variant_at("step_" + surface, 5, feet, Audio.BUS_WORLD, -8.0 if heavy else -13.0, 0.68 if heavy else 0.86)
	if heavy and surface != "water":
		Audio.play_at("land_hard", feet, Audio.BUS_WORLD, -10.0, 0.78)

## Zabita Pijawka wali się na taflę: woda bryzga na całej długości ciała, najmocniej tam, gdzie leci łeb. Zabita pod wodą tylko tonie.
## Poza kadrem model nie ma pozy, więc o upadku mówi stan bossa (`died_up`), a zostaje sam odgłos.
func _leech_fall(e: Node3D, src: Node2D, on_screen: bool) -> void:
	if not on_screen:
		if bool(src.get("died_up")):
			Audio.play_variant_at("leech_fall", 2, Vector2(src.global_position.x, float(src.surf_y)), Audio.BUS_STALKER, 1.0, 1.0)
		return
	if not bool(e.call("leech_falls")):
		return
	var axis: PackedVector3Array = e.call("body_axis")
	var from: float = e.global_position.x + float(e.call("water_foot"))
	var to: float = axis[axis.size() - 1].x
	for k: Vector2 in [Vector2(0.3, 1.0), Vector2(0.65, 1.7), Vector2(1.0, 2.2)]:
		Vfx.body_splash(src.get_parent(), Vector2(lerpf(from, to, k.x) / PX, float(src.surf_y)), k.y)
	var at := Vector2(lerpf(from, to, 0.6) / PX, float(src.surf_y))
	Audio.play_variant_at("leech_fall", 2, at, Audio.BUS_STALKER, 1.0, 1.0)
	src.call("_shake_near", 4.0)

## Powierzchnia pod stopami (px) dla dźwięku kroku, upadku i pyłu (`enemy_fx.gd`): woda tam, gdzie postać brodzi (`Wetland3D.wade_at`),
## inaczej kafel mapy sprowadzony do metal / beton / ziemia / woda (`EnemyFx.to_step_surface`).
func feet_surface(feet: Vector2) -> String:
	if Wetland3D.wade_at(_wade, feet) > 0.0:
		return "water"
	if _level != null and _level.has_method("surface_at"):
		return EnemyFx.to_step_surface(String(_level.call("surface_at", feet)))
	return "dirt"

## Z czego jest ściana z licem w `at` (px), za którym od strony `air` jest powietrze: metal / beton / ziemia.
func wall_surface(at: Vector2, air: float) -> String:
	if _level != null and _level.has_method("surface_at_hit"):
		var s := EnemyFx.to_step_surface(String(_level.call("surface_at_hit", at, Vector2(air, 0.0))))
		return "dirt" if s == "water" else s
	return "dirt"

## Deski pod `feet` (px): pazury na drewnie brzmią inaczej niż na betonie (`EnemyFx.climb`).
func _wood_at(feet: Vector2) -> bool:
	return _level != null and _level.has_method("surface_at") and String(_level.call("surface_at", feet)) == "wood"

## Czy w tej klatce zaczął się cios: rosnący licznik `attack_seq`, a bez niego koniec zapowiedzi. Rzeźnik (`cleave`), którego model powstał już po
## ciosie, nie odgrywa go od nowa (licznika nie ma jeszcze w `st`): bez tego ostrze biło w grunt drugi raz. Tak samo cios z dala (`near`): bez pozy
## model nie zna zwrotu, a klip czekałby z uderzeniem, aż gracz podejdzie. Tak samo przerwane wezwanie Kapłana (`summon_break`). W klatce, w której kamera wchodzi w zasięg, pozy też jeszcze nie było.
static func attack_began(info: Dictionary, st: Dictionary, winding: bool, near := true) -> bool:
	if info.has("attack_seq"):
		return int(info["attack_seq"]) > int(st.get("attack_seq", 0)) and (near and bool(st.get("near", true)) and st.has("attack_seq") or not String(info.get("attack_action", "")) in ["cleave", "summon_break"])
	return bool(st["wind"]) and not winding

## Cięcie tasakiem Rzeźnika (raport Rzeznik-AAA L6): świst i smuga pyłu po łuku — u hosta i klientów z `attack_seq`; uderzenie w grunt przychodzi
## z klipu (`_enemy_fx`, zdarzenie `chop`). Strona z modelu (`_face`), który trzyma zwrot ciosu: ciało 2D mogło się już odwrócić.
func _cleave_fx(e: Node3D, src: Node2D) -> void:
	var dir := 1.0 if float(e.get("_face")) >= 0.0 else -1.0
	var reach := EnemyFx.CLEAVE_REACH
	if _level != null and _level.has_method("wall_dist"):
		reach = minf(reach, maxf(float(_level.call("wall_dist", src.global_position.x, src.global_position.y, 4.0, 32.0, dir, reach + 2.0)) - 2.0, 6.0))
	var at := src.global_position + Vector2(dir * reach, 0.0)
	EnemyFx.cleave(src.get_parent(), at, dir, feet_surface(at))

## Zdarzenia efektów modelu wroga po `pose` (enemy3d.gd `take_fx`, SPEC `steps` / `breath_fx`): krok — dźwięk zawsze (słychać go też zza kadru),
## pył i wstrząs przez `EnemyFx.step` (Stalker: `tread`, `drag`, `climb`, `sniff` i `squeeze`; Skoczek: `claws`, `claws_land`); para z nozdrzy tylko w kadrze.
const HAUL_PX := 5.0                          ## px: plecy ciągniętej ofiary wyżej nad gruntem nie szurają
const SNIFF_AT := Vector2(12.0, -38.0)       ## px od stóp Stalkera: pysk w pozie węszenia
func _enemy_fx(e: Node3D, src: Node2D, flip: bool, on_screen: bool) -> void:
	var evs: Array = e.call("take_fx")
	if evs.is_empty():
		return
	var parent := src.get_parent()
	var feet := src.global_position
	var dir := -1.0 if flip else 1.0
	var cfg: Dictionary = (Enemy3D.SPEC.get(String(e.get("kind")), {}) as Dictionary).get("steps", {})
	for ev in evs:
		match String(ev.get("ev", "")):
			"step":
				var at := feet + Vector2(float(ev.get("dx", 0.0)), 0.0)          # galop: pod parą dłoni albo stóp (enemy3d.gd `_limb_dx`)
				if cfg.has("voice"):                                           # Stalker (ST2.2): własny głos kroku
					EnemyFx.tread(parent, at, feet_surface(at), cfg, bool(ev["light"]), float(ev["tread"]), dir, on_screen and float(ev["seen"]) > 0.1)
					_damp_step(e, feet, dir, bool(ev["light"]), on_screen)
					continue
				if cfg.has("claws"):                                           # Skoczek (S3): suchy stukot pazurów
					EnemyFx.claws(parent, at, feet_surface(at), cfg, bool(ev["light"]), bool(ev.get("charge", false)), dir, on_screen)
					continue
				EnemyFx.step(parent, at, feet_surface(at), cfg, bool(ev.get("charge", false)), dir, on_screen, bool(ev.get("hand", false)))
				if float(ev.get("haul", 0.0)) != 0.0:                          # Żerca: szurnięcie ciągniętego ciała co krok
					var body_at := _haul_at(src)
					if body_at != Vector2.INF:
						EnemyFx.haul(parent, body_at, feet_surface(body_at), cfg, float(ev["haul"]), on_screen)
			"claws_land":                                                     # Skoczek (S1): chrzęst pazurów przy lądowaniu
				EnemyFx.claws_land(parent, feet, feet_surface(feet), cfg, float(ev["k"]), on_screen)
			"drag":
				var at := feet + Vector2(float(ev.get("dx", 0.0)), 0.0)
				EnemyFx.drag(at, feet_surface(at), cfg, float(ev["tread"]))
				_damp_drag(e, feet, dir, on_screen)
			"climb":                                                           # krawędź (ST2.5): stopy, pazury i lądowanie w miejscu podpory
				var at: Vector2 = ev["at"]
				if ev.has("air"):                                              # lico muru, przez który przechodzi (ST2.3)
					EnemyFx.stone(parent, at, wall_surface(at, float(ev["air"])), String(ev["cue"]), float(ev["k"]), float(ev["air"]), on_screen)
					continue
				EnemyFx.climb(parent, at, feet_surface(at), _wood_at(at), cfg, String(ev["cue"]), float(ev["k"]), dir, on_screen and float(ev["seen"]) > 0.1)
				if String(ev["cue"]) == "land" and on_screen and not Settings.reduce_fx:
					_damp_node().shake(e, _damp_cfg(), 7)
			"sniff":                                                           # węszenie Stalkera (ST6.1): pysk przed osią ciała, nisko
				EnemyFx.sniff(feet + Vector2(dir * SNIFF_AT.x, SNIFF_AT.y), bool(ev["air"]), float(ev["k"]))
			"squeeze":                                                         # …i przeciskanie pod skałą: `at` tuż pod jej spodem
				var at: Vector2 = feet + (ev["at"] as Vector2)
				EnemyFx.squeeze(parent, at, wall_surface(at - Vector2(0.0, 4.0), 0.0), on_screen and float(ev["seen"]) > 0.1)
			"rend":                                                            # cios Stalkera w barykadę (ST2.6)
				EnemyFx.rend(parent, feet + (ev["at"] as Vector2), String(ev["cue"]), bool(ev["ram"]), dir, on_screen and float(ev["seen"]) > 0.1)
			"chop":                                                            # tasak Rzeźnika wbija się w grunt (raport Rzeznik-AAA L6)
				var at := feet + Vector2(float(ev["dx"]), 0.0)
				if EnemyFx.chop_lands(_level, feet, at):
					EnemyFx.chop(parent, at, float(ev["dir"]), feet_surface(at), on_screen)
			"paw":
				var at := feet + Vector2(float(ev.get("dx", 0.0)), 0.0)
				EnemyFx.paw(parent if on_screen else null, at, dir, feet_surface(at))
			"rake":                                                            # Trzosek przy deskach (wolf_motion.gd)
				EnemyFx.rake(parent, feet + (ev["at"] as Vector2), bool(ev["big"]), bool(ev["low"]), dir, on_screen)
			"paws", "scrape", "thud", "land":                                  # Trzosek (wolf_motion.gd): łapy w biegu, poślizg, upadek, lądowanie
				var paws: Dictionary = (Enemy3D.SPEC[String(e.get("kind"))] as Dictionary)["paws"]
				var at := feet + Vector2(float(ev.get("dx", 0.0)), 0.0)
				var surf := feet_surface(at)
				match String(ev["ev"]):
					"paws":
						EnemyFx.paws(parent, at, surf, paws, bool(ev["run"]), bool(ev["hind"]), int(ev["n"]), dir, on_screen)
					"scrape":
						EnemyFx.scrape(parent, at, surf, float(ev["way"]), on_screen)
					_:
						EnemyFx.thump(parent, at, surf, paws, float(ev.get("k", 1.0)), String(ev["ev"]) == "thud", on_screen)
			"breath":
				if on_screen:
					var m: Vector3 = e.call("mouth_world")
					EnemyFx.breath(parent, Vector2(m.x / PX, -m.y / PX), float(ev.get("dir", dir)), float(ev.get("k", 1.0)), float(ev.get("jet", 0.0)))
			"grip", "drip":                                                    # Skoczek pod stropem (raport Skoczek-AAA L1, S2, V3)
				var at: Vector2 = ev["at"]
				var fall := _fall_h(at)
				if String(ev["ev"]) == "grip":
					EnemyFx.grip(parent if on_screen else null, at, float(ev.get("k", 1.0)), fall)
				else:
					EnemyFx.drip(parent if on_screen else null, at, fall)

## Wysokość spadku (px) z punktu `at` do pierwszej bryły albo pomostu pod nim, z mapy (najwyżej 16 kafli): okruchy i krople spod stropu lecą do podłogi.
func _fall_h(at: Vector2) -> float:
	if _rows.is_empty():
		return 64.0
	var c := int(floor(at.x / TILE_PX))
	var r := int(floor(at.y / TILE_PX)) + 1
	var r0 := r
	while r < _rows.size() and r < r0 + 16 and not Level3D.is_solid_ch(Level3D._ch(_rows, c, r)) and not Level3D.is_platform_ch(Level3D._ch(_rows, c, r)):
		r += 1
	return maxf(float(r * TILE_PX) - at.y, 4.0)

## Mokre detale Stalkera (STALKER_PLAN.md ST5.3, stalker_wet.gd): krople i ślina z pozy modelu, odciski stóp jako dekale jak ślady po kulach. Poza
## kadrem szkielet stoi, więc ślad kładzie się w miejscu zmierzonym z klipu kroku: DAMP_AHEAD m przed osią ciała, DAMP_SIDE m w bok, smuga prawej
## nogi od DAMP_TRAIL.x do .y. Gracz, który tam dojdzie, zobaczy trop.
const DAMP_PRINTS := [20, 32, 44]            ## śladów naraz wg jakości
const DAMP_DARK := {"dirt": 0.92, "concrete": 0.85, "metal": 0.6}  ## na ile woda przyciemnia podłoże (połysk ma pełny)
const DAMP_DEPTH := 0.16                     ## m: grubość dekala
const DAMP_DROP_PX := 200.0                  ## px w dół: dalej pod kroplą nikt nie szuka podłoża
const DAMP_AHEAD := 1.55
const DAMP_SIDE := 0.24
const DAMP_TRAIL := Vector2(-0.85, 1.3)
const DAMP_FOOT_M := 0.71                    ## bok odcisku (stalker_wet.gd SOLE_M × SPREAD × skala modelu)
var _damp: Node3D
var _damp_q := PhysicsRayQueryParameters2D.new()

func _damp_cfg() -> Dictionary:
	return (Enemy3D.SPEC["stalker"] as Dictionary)["wet_fx"]

func _damp_node() -> Node3D:
	if _damp == null or not is_instance_valid(_damp):
		_damp_q.collision_mask = Layers.WORLD
		_damp_q.hit_from_inside = true                                    # stopa w murze, przez który przenika: trafienie bez normalnej, więc bez śladu
		_damp = StalkerWet.new()
		_damp.name = "StalkerWet"
		_damp.floor_at = damp_floor
		_damp.mark = damp_mark
		_damp.set_layer(LAYER_WORLD)
		_world.add_child(_damp)
	_damp.max_prints = DAMP_PRINTS[clampi(Settings.quality_idx, 0, DAMP_PRINTS.size() - 1)]
	return _damp

func _sync_damp(delta: float) -> void:
	if _damp != null and is_instance_valid(_damp):
		_damp.tick(delta, Settings.reduce_fx)

func _damp_ray(from: Vector2, reach: float) -> Dictionary:
	_damp_q.from = from
	_damp_q.to = from + Vector2(0.0, reach)
	return _level.get_world_2d().direct_space_state.intersect_ray(_damp_q) if _level != null else {}

## Wysokość podłoża pod punktem świata 3D (m); −INF, gdy do DAMP_DROP_PX w dół nic nie ma.
func damp_floor(p: Vector3) -> float:
	var hit := _damp_ray(Vector2(p.x, -p.y) / PX, DAMP_DROP_PX)
	return -INF if hit.is_empty() else -(hit["position"] as Vector2).y * PX

## Dekal mokrego śladu na podłożu pod `at`, osią U w stronę `fwd`; `size` m wzdłuż i w poprzek. Null: za krawędzią, w murze, w cieczy.
func damp_mark(at: Vector3, fwd: Vector3, size: Vector2, tex: String) -> Decal:
	var texs := ImpactMarks.textures(tex)
	var hit := _damp_ray(Vector2(at.x, -at.y) / PX - Vector2(0.0, 8.0), 18.0)
	if texs.is_empty() or hit.is_empty():
		return null
	var n: Vector2 = hit["normal"]
	var spot: Vector2 = hit["position"]
	if n.y > -0.5 or _liquid_kind(spot) >= 0:
		return null
	var d := _mark(spot, n, size.y, null, DAMP_DEPTH, texs, Vector2(signf(fwd.x), 0.0), size.x / size.y)
	var up := d.basis.y
	var ahead := (fwd - up * fwd.dot(up)).normalized()
	d.basis = Basis(ahead, up, ahead.cross(up))                          # `_mark` zna tylko kierunek w płaszczyźnie gry, a stopa skręca też w głąb
	d.position.z = at.z
	d.albedo_mix = float(DAMP_DARK.get(feet_surface(spot), 0.6))
	return d

func _damp_step(e: Node3D, feet: Vector2, dir: float, right: bool, on_screen: bool) -> void:
	if Settings.reduce_fx:
		return
	if on_screen:
		_damp_node().step(e, right)
		return
	var at := Level3D.px_to_m(feet) + Vector3(dir * DAMP_AHEAD, 0.0, ENEMY_Z + dir * (DAMP_SIDE if right else -DAMP_SIDE))
	_damp_node().stamp(at, Vector3(dir, 0.0, 0.0), Vector2(DAMP_FOOT_M, DAMP_FOOT_M), "wet_foot_%d" % int(right), false)

func _damp_drag(e: Node3D, feet: Vector2, dir: float, on_screen: bool) -> void:
	if Settings.reduce_fx:
		return
	if on_screen:
		_damp_node().drag(e)
		return
	var at := Level3D.px_to_m(feet) + Vector3(dir * (DAMP_TRAIL.x + DAMP_TRAIL.y) * 0.5, 0.0, ENEMY_Z + dir * DAMP_SIDE)
	_damp_node().stamp(at, Vector3(dir, 0.0, 0.0), Vector2(DAMP_TRAIL.y - DAMP_TRAIL.x, DAMP_FOOT_M), "wet_drag_%d" % (randi() % 2), false)

## Sylwetka Stalkera w linii drzew pod raportem po akcji (RESULTS_PLAN.md §15 pomysł 1, zasada grozy nr 3 — obecność na krawędziach,
## nigdy nagły skok): po udanej misji, w której Stalker się obudził, po LURK_FROM s od otwarcia raportu staje kilka metrów za płaszczyzną
## gry, z boku drużyny, z połyskiem oczu; po LURK_HOLD s cofa się w las i znika. Czysta kosmetyka u każdego peera osobno (czas z
## `ResultScreen.lurk_age()`), bez wpływu na symulację; „Ogranicz efekty” i Nocny Dyżur — bez sylwetki.
const LURK_FROM := 5.6                     ## s od otwarcia raportu (po nieśmiertelnikach i znaleziskach)
const LURK_HOLD := 4.0                     ## s, przez które stoi
const LURK_BACK := 1.6                     ## s cofania się w las przed zniknięciem
const LURK_Z := -6.5                       ## m za płaszczyzną gry: linia drzew
const LURK_DX := 5.0                       ## m w bok od lokalnego gracza
const LURK_EYE_A := 0.5                    ## jasność oczu z modelu (połowa rozbłysku zapowiedzi: połysk w mroku między drzewami)
var _lurker: Node3D
var _lurk_x0 := 0.0

func _sync_lurker(delta: float) -> void:
	var age := ResultScreen.lurk_age()
	var end := LURK_FROM + LURK_HOLD + LURK_BACK
	if age < LURK_FROM or age > end:
		if _lurker != null and is_instance_valid(_lurker):
			_lurker.queue_free()
		_lurker = null
		return
	if _lurker == null:
		var me: Node2D = null
		for p in get_tree().get_nodes_in_group("players"):
			if is_instance_valid(p) and p.get("is_bot") == false and (p as Node).is_multiplayer_authority():
				me = p as Node2D
				break
		if me == null:
			return
		var e := Enemy3D.new()
		e.life_seed = 87
		if not e.setup("stalker", true):
			e.free()
			return
		var side := 1.0 if (hash(String(get_tree().get_first_node_in_group("level").get("map_id"))) & 1) == 0 else -1.0
		var at := Level3D.px_to_m(me.global_position)
		_lurk_x0 = side
		e.position = Vector3(at.x + side * LURK_DX, at.y, LURK_Z)
		e.name = "ResultLurker"
		e.motion_context({"eye_a": LURK_EYE_A})        # oczy z modelu (enemy3d.gd SPEC `eye_fade`, ENEMY_POLISH_PLAN.md E2) — dawniej doklejone kulki
		_set_layer(e, LAYER_WORLD)
		_world.add_child(e)
		_lurker = e
	var back := clampf((age - LURK_FROM - LURK_HOLD) / LURK_BACK, 0.0, 1.0)
	_lurker.position.z = LURK_Z - 2.5 * back * back             # cofa się w las, zanim zniknie
	_lurker.call("pose", delta, "walk" if back > 0.0 else "idle", _lurk_x0 > 0.0, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.6 if back > 0.0 else 0.0)

## Sfera (środek, promień w m) choć częściowo w bryle widzenia (`Camera3D.get_frustum`: normalne płaszczyzn na zewnątrz).
func _in_frustum(c: Vector3, r: float, planes: Array[Plane]) -> bool:
	for pl in planes:
		if pl.distance_to(c) > r:
			return false
	return true

## Rodzaj cieczy pod stopami (0 błoto, 1 olej, 2 woda), −1 gdy stoi na zwykłym gruncie.
func _liquid_kind(px: Vector2) -> int:
	if _rows.is_empty():
		return -1
	var c := int(floor(px.x / 16.0))
	var r := int(floor((px.y + 1.0) / 16.0))
	var ch := Level3D._ch(_rows, c, r)
	if ch == "m" or ch == "O" or ch == "~":
		if not Level3D.is_solid_ch(Level3D._ch(_rows, c, r - 1)):
			return {"m": 0, "O": 1, "~": 2}[ch]
	return -1

## Brodzenie: głębokość zanurzenia modelu goni docelową (`Wetland3D.wade_at`) — wejście do wody, skok i wyjście bez szarpnięcia.
const REED_PUSHERS := 8                  ## tyle postaci naraz ugina trzcinę (tablica w shaderze REED_SHADER)
const REED_NEAR_X := 0.55                ## m: kępa bliżej niż tyle w poziomie od stóp — postać idzie przez trzcinę
const REED_NEAR_Z := 0.75                ## m: …i tyle w głąb (kępy daleko za płaszczyzną gry stoją w spokoju)

## Trzcina przy cieczach: przechodzący gracze i wrogowie uginają kępy (shader) i szeleszczą nimi (tylko dźwięk w świecie, bez Uwagi —
## kosmetyka lokalna, z pozycji i prędkości już zsynchronizowanych postaci). Szelest wroga w trzcinach to wskazówka dla ucha.
func _sync_reeds(delta: float) -> void:
	if _reeds_mat == null or Wetland3D.reed_spots.is_empty():
		return
	if _reed_cells_of != Wetland3D.reed_spots:
		_reed_cells_of = Wetland3D.reed_spots
		_reed_cells = reed_cells(_reed_cells_of)
	var cam_x := _cam_a.global_position.x
	var cand: Array = []                                   # [odległość od kamery, Vector4 dla shadera]
	var seen := {}
	for grp in ["players", "enemies"]:
		for n in (get_tree().get_nodes_in_group("players") if grp == "players" else _crowd()):
			var b := n as Node2D
			if b == null or grp == "players" and not b.is_visible_in_tree() or absf(b.global_position.x * PX - cam_x) > 34.0 or b.get("dead") == true:
				continue
			var feet := Level3D.px_to_m(_vis_pos(b))
			if absf(feet.x - cam_x) > 30.0:
				continue
			var fz := 0.0 if grp == "players" else 0.3
			var inside := in_reeds(_reed_cells, feet, fz)
			var id := b.get_instance_id()
			if not inside and not _reed_push.has(id):
				continue                                     # nie dotyka trzciny i nie dotykał: nic do wygaszenia
			seen[id] = true
			var v = b.get("velocity")
			var vx: float = absf((v as Vector2).x) if v is Vector2 else 0.0
			var want := (0.45 + 0.55 * clampf(vx / 80.0, 0.0, 1.0)) if inside else 0.0
			var cur := move_toward(float(_reed_push.get(id, 0.0)), want, delta * (5.0 if want > float(_reed_push.get(id, 0.0)) else 1.6))      # trzcina wraca wolniej, niż się ugina
			_reed_push[id] = cur
			if cur > 0.01:
				cand.append([absf(feet.x - cam_x), Vector4(feet.x, feet.y, fz, cur)])
			# szelest: idący przez kępę, nie częściej niż co ~0,4 s; kucający ciszej
			var rt := float(_rustle_t.get(id, 0.0)) - delta
			if inside and vx > 18.0 and rt <= 0.0:
				var crouch: bool = b.get("crouching") == true
				rt = randf_range(0.32, 0.5) * (1.6 if crouch else 1.0)
				Audio.play_variant_at("foley_gear", 3, b.global_position, Audio.BUS_PLAYER if grp == "players" else Audio.BUS_WORLD,
					(-19.0 if crouch else -11.0), randf_range(0.62, 0.8), 0.15)
			_rustle_t[id] = maxf(rt, 0.0)
			if not inside and cur <= 0.0 and rt <= 0.0:
				seen.erase(id)                               # trzcina wróciła na miejsce: wpis znika niżej
	for id in _reed_push.keys():
		if not seen.has(id):
			_reed_push.erase(id)
			_rustle_t.erase(id)
	cand.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var arr := PackedVector4Array()
	arr.resize(REED_PUSHERS)
	for i in mini(cand.size(), REED_PUSHERS):
		arr[i] = cand[i][1]
	_reeds_mat.set_shader_parameter("pushers", arr)

var _reed_cells := {}                    ## m w poziomie → kępy, których środek leży w tym metrze (`reed_cells`)
var _reed_cells_of := PackedVector3Array()

static func reed_cells(spots: PackedVector3Array) -> Dictionary:
	var out := {}
	for sp in spots:
		var c := floori(sp.x)
		if not out.has(c):
			out[c] = []
		(out[c] as Array).append(sp)
	return out

## Czy stopy `feet` (m) postaci w pasie głębi `fz` stoją w którejś kępie.
static func in_reeds(cells: Dictionary, feet: Vector3, fz: float) -> bool:
	for c in range(floori(feet.x - REED_NEAR_X), floori(feet.x + REED_NEAR_X) + 1):
		for sp: Vector3 in cells.get(c, []):
			if absf(sp.x - feet.x) < REED_NEAR_X and absf(sp.z - fz) < REED_NEAR_Z and feet.y > sp.y - 0.5 and feet.y < sp.y + 0.8:
				return true
	return false

const MUD_PRINTS := 48                   ## tyle odcisków naraz (tablica w shaderze LIQUID_TOP); najstarszy znika pierwszy
const MUD_STRIDE := 0.42                 ## m między kolejnymi odciskami jednej postaci
const MUD_FOOT_Z := 0.09                 ## m: lewa / prawa stopa w głąb od osi postaci

## Ślady w błocie: idący gracze i wrogowie zostawiają odciski na tafli błota (kosmetyka lokalna, zanikają po ~35–60 s). Trop wroga, który
## przeszedł przez bagno, zostaje na chwilę widoczny w świetle latarki.
func _sync_mud_prints() -> void:
	if _mud_mats.is_empty():
		return
	var added := false
	for grp in ["players", "enemies"]:
		for n in (get_tree().get_nodes_in_group("players") if grp == "players" else _crowd()):
			var b := n as Node2D
			if b == null or grp == "players" and not b.is_visible_in_tree():
				continue
			var id := b.get_instance_id()
			if _liquid_kind(b.global_position) != 0:         # najtańsze i prawie zawsze rozstrzyga
				if b.get("dead") != true:
					_print_last.erase(id)
				continue
			if b.get("dead") == true or not _leaves_tracks(b) or b.is_in_group("props"):
				continue
			var v = b.get("velocity")
			var vel: Vector2 = v if v is Vector2 else Vector2.ZERO
			if absf(vel.y) > 30.0:
				continue                                     # w skoku nie ma odcisków
			var x := Level3D.px_to_m(b.global_position).x
			var last: Array = _print_last.get(id, [x - MUD_STRIDE, 1.0])
			if absf(x - float(last[0])) < MUD_STRIDE:
				continue
			var side := -float(last[1])
			var z := (0.0 if grp == "players" else 0.3) + side * MUD_FOOT_Z
			var dir := signf(vel.x) if absf(vel.x) > 1.0 else 1.0
			_prints[_print_i] = Vector4(x, z, maxf(_life, 0.01), dir)
			_print_i = (_print_i + 1) % MUD_PRINTS
			_print_last[id] = [x, side]
			added = true
	for m in _mud_mats:
		var sm := m as ShaderMaterial
		if added:
			sm.set_shader_parameter("prints", _prints)
		sm.set_shader_parameter("print_now", _life)

const WAKE_STEP := 0.32                  ## m drogi między kręgami brodzącego
const WAKE_GAP := 0.14                   ## s: częściej jedna postać kręgów nie robi (sprint)
const WAKE_IDLE := 1.5                   ## s między słabymi kręgami wokół stojącego
const WAKE_FULL := 90.0                  ## px/s: od tej prędkości krąg ma pełną siłę
const WAKE_DROP := 160.0                 ## px/s: szybsze opadanie tuż przed wejściem do wody — mocny krąg
const WAKE_NEAR := 20.0                  ## m od kamery: dalej kręgów nie widać

## Czy postać zostawia odciski w błocie i kręgi na wodzie: Ćma lata, gniazdo stoi, Pijawka płynie pod taflą (kręgi zdradzałyby gdzie), a Żyła
## ma własne rozbryzgi (VEIN_PLAN.md).
## Pytanie pada co klatkę dla każdego wroga na mapie, więc najpierw pole `kind`; pełny kontrakt widoku (`view_info`, ok. 10 µs) tylko dla
## `nest.gd` i `boss.gd`, które go nie mają.
static func _leaves_tracks(b: Node) -> bool:
	var k = b.get("kind")
	if k == null and b.has_method("view_info"):
		k = b.call("view_info").get("kind")
	return not str(k) in ["cma", "nest", "vein", "leech"]

## Kręgi na wodzie od nóg graczy i wrogów (kosmetyka lokalna jak `_sync_mud_prints`; wzór w `Liquid3D.WATER_LOOK`). Szybkość liczy się z obrazu,
## nie z `velocity`: wrogowie u klienta i Stalker mają ją zawsze zerową, a skaczący gracz traci ją przed wejściem w kafel wody.
func _sync_wakes() -> void:
	if _water_mats.is_empty():
		return
	var added := false
	var cam_x := _cam_a.global_position.x
	var gap := maxf(WAKE_GAP, float(_waders) * Liquid3D.WAKE_LIFE / float(Liquid3D.WAKES))
	_waders = 0
	for grp in ["players", "enemies"]:
		for n in (get_tree().get_nodes_in_group("players") if grp == "players" else _crowd()):
			var b := n as Node2D
			if b == null or grp == "players" and not b.is_visible_in_tree() or absf(b.global_position.x * PX - cam_x) > WAKE_NEAR + 4.0:
				continue
			var feet := _vis_pos(b)
			var x := Level3D.px_to_m(feet).x
			if absf(x - cam_x) > WAKE_NEAR or not _leaves_tracks(b):
				continue
			var id := b.get_instance_id()
			if _liquid_kind(feet) != 2:
				_wake_last.erase(id)
				_wake_air[id] = air_step(_wake_air.get(id, []), feet.y, _life)
				continue
			_waders += 1
			var air: Array = _wake_air.get(id, [])
			var k := wake_strength(_wake_last.get(id, []), x, float(air[2]) if not air.is_empty() else 0.0, _life, b.get("dead") == true or b.is_in_group("props"), gap)
			if k <= 0.0:
				continue
			_wakes[_wake_i] = Vector4(x, 0.0 if grp == "players" else 0.3, maxf(_life, 0.01), k)
			_wake_i = (_wake_i + 1) % Liquid3D.WAKES
			_wake_last[id] = [x, _life]
			added = true
	for m in _water_mats:
		var sm := m as ShaderMaterial
		if added:
			sm.set_shader_parameter("wakes", _wakes)
		sm.set_shader_parameter("wake_now", _life)

## Szybkość opadania nad wodą z położenia stóp `y` (px): [y, czas zmiany, px/s]. Fizyka rusza postać rzadziej niż obraz, więc klatki bez ruchu
## nie zerują jej od razu.
static func air_step(air: Array, y: float, now: float) -> Array:
	if air.is_empty():
		return [y, now, 0.0]
	var dt := now - float(air[1])
	if y != float(air[0]) and dt > 0.0:
		return [y, now, (y - float(air[0])) / dt]
	return [y, now, 0.0] if dt > 0.1 else air

## Siła nowego kręgu brodzącego w x (m) albo 0; `last` — [x, czas] jego ostatniego kręgu, puste przy wejściu do wody; `fall` — szybkość opadania
## tuż przed wejściem (px/s); `limp` — zwłoki i rekwizyty: bez kręgów w bezruchu; `gap` — najkrótszy odstęp (s).
static func wake_strength(last: Array, x: float, fall: float, now: float, limp: bool, gap := WAKE_GAP) -> float:
	if last.is_empty():
		return 1.0 if fall > WAKE_DROP else 0.6                # skok do wody albo wejście z brzegu
	var since := now - float(last[1])
	var way := absf(x - float(last[0]))
	if way >= WAKE_STEP:
		return clampf(way / since / PX / WAKE_FULL, 0.35, 1.0) if since >= gap else 0.0
	return 0.22 if since >= WAKE_IDLE and not limp else 0.0

## Podparcie stopy przy krawędzi (SPEC `edge_feet`, Żerca, raport Zerca-AAA O4): gdy pod stopą nie ma gruntu w zasięgu (0,45 m) albo stoi ona
## w ścianie stopnia, szuka co 2 px w obie strony, najdalej EDGE_FOOT_PX, najpierw ku ciału — gdy ciało jest już za krawędzią, grunt leży za nim.
## `dx` — przesunięcie stopy w m świata.
const EDGE_FOOT_PX := 16
const EDGE_MASK := Layers.FLOOR | Layers.OBJECT               ## grunt, kładki jednokierunkowe (layers.gd PLATFORM), skrzynie i beczki — po wszystkich chodzi
func _edge_foot(space: PhysicsDirectSpaceState2D, side: String, origin: Vector2, at: Vector3, ground: Dictionary) -> void:
	var toward := 1.0 if at.x / PX >= origin.x else -1.0
	for i in range(0, EDGE_FOOT_PX + 1, 2):
		for dir: float in ([toward, -toward] if i > 0 else [toward]):
			_probe_q.from = origin + Vector2(dir * float(i), -8.0)
			_probe_q.to = origin + Vector2(dir * float(i), 8.0)
			var hit := space.intersect_ray(_probe_q)
			if hit.is_empty() or (hit["normal"] as Vector2) == Vector2.ZERO:
				continue
			var normal: Vector2 = hit["normal"]
			ground[side] = {"height": -float(hit["position"].y) * PX - at.y, "normal": Vector3(normal.x, -normal.y, 0.0), "dx": dir * float(i) * PX}
			return

## Gdzie szura ciało ciągnięte przez tego Żercę: grunt pod jego plecami (px) albo INF, gdy plecy są w powietrzu.
func _haul_at(src: Node2D) -> Vector2:
	for p in _players.get_children():
		if p.has_method("drag_carrier") and p.call("drag_carrier") == src:
			var back: Vector2 = p.call("drag_back")
			_probe_q.from = back + Vector2(0.0, -8.0)
			_probe_q.to = back + Vector2(0.0, HAUL_PX)
			_probe_q.collision_mask = EDGE_MASK
			var hit := src.get_world_2d().direct_space_state.intersect_ray(_probe_q)
			_probe_q.collision_mask = Layers.WORLD
			return Vector2.INF if hit.is_empty() else hit["position"]
	return Vector2.INF

## Strona porwanego, którego ciągnie ten Żerca (−1/1), albo 0. Obraz ofiary leży za Żercą stopami do niego (player.gd `drag_face`),
## więc Żerca patrzy w przeciwną stronę niż ona. Każdy peer liczy to sam z `taken` — `prey` zna tylko serwer.
func _drag_to(src: Node) -> float:
	if _players == null:
		return 0.0
	for p in _players.get_children():
		if p.has_method("drag_carrier") and p.call("drag_carrier") == src:
			return -float(p.call("drag_face"))
	return 0.0

## Obraz ciągnięcia dla modelu Żercy: strona i zwrot ofiary, jej kostki, chwyt, czas do posiłku oraz przesunięcie modelu `st.ds` (px, px, m w głąb).
## Po puszczeniu ofiary przesunięcie wraca do zera, także u zabitego w szarpnięciu albo w połowie obrotu: łup i ofiara są tam, gdzie zginął w symulacji.
func _drag_info(src: Node, info: Dictionary, st: Dictionary, dt: float) -> void:
	for p in _players.get_children() if _players != null else []:
		if p.has_method("drag_carrier") and p.call("drag_carrier") == src:
			_vis_pos(p as Node2D)                                      # obraz ofiary z tej klatki: Żerca nie może iść za poprzednią
			info["drag_to"] = -float(p.call("drag_face"))
			info["drag_dir"] = -float(p.get("_drag_dir"))
			info["yank_t"] = p.call("drag_yank_t")
			info["prey_t"] = float(p.get("taken_t"))
			info["drag_feet"] = _drag_feet(src)
			st["ds"] = p.call("drag_car_shift")
			st.erase("dv")
			return
	info["drag_to"] = 0.0
	if st.has("ds"):
		var ds: Vector3 = st["ds"]
		var v := minf(float(st.get("dv", 50.0)) + 500.0 * dt, 140.0)      # px/s: rusza wolno, bo w pierwszej klatce dokłada się do ostatniego szarpnięcia
		st["dv"] = v
		var flat := Vector2(ds.x, ds.y).move_toward(Vector2.ZERO, v * dt)
		ds = Vector3(flat.x, flat.y, move_toward(ds.z, 0.0, 4.0 * dt))
		if ds == Vector3.ZERO or (bool(info["alive"]) and not src.is_visible_in_tree()):
			st.erase("ds")
		else:
			st["ds"] = ds

## Kostki porwanego w świecie 3D: [dalsza od kamery, bliższa]. Żerca chwyta je tam, gdzie naprawdę są (enemy3d.gd `_drag_grip`); pusto bez modelu.
func _drag_feet(src: Node) -> Array:
	for p in _players.get_children():
		if not p.has_method("drag_carrier") or p.call("drag_carrier") != src:
			continue
		var c3: Node = player_model(p)
		if c3 == null:
			return []
		var out: Array = c3.call("ankles")
		if out.size() == 2 and (out[0] as Vector3).z > (out[1] as Vector3).z:
			out.reverse()
		return out
	return []

## Widoczna pozycja postaci (px): u zdalnego gracza wygładzona z bufora stanów (`player.gd` `view_pos()`), inaczej pozycja z symulacji.
## Tylko do rysowania — rozgrywka zostaje przy `global_position`.
static func _vis_pos(n: Node2D) -> Vector2:
	return n.call("view_pos") if n.has_method("view_pos") else n.global_position

func _wade_step(cur: float, feet_px: Vector2) -> float:
	var want := Wetland3D.wade_at(_wade, feet_px)
	return move_toward(cur, want, get_process_delta_time() * (1.6 if want > cur else 3.0))

## Krople cieczy z podłogą: część kropli poniżej `floor_y` (m, świat) znika — kropla wpada w taflę zamiast lecieć dalej pod grunt.
## Bez tego krople z grawitacją spadały do końca życia metr i więcej pod taflę, a gracze są w warstwie rysowanej na wierzchu świata
## (nic ich tam nie zasłania). //MODE → unshaded, //BILLBOARD → billboard z zachowaną skalą (jak BILLBOARD_ENABLED + billboard_keep_scale).
const DROP_SHADER := "shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled//MODE;
uniform sampler2D tex : source_color, filter_linear, repeat_disable, hint_default_white;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness = 0.15;
uniform float floor_y = -1000.0;
uniform float kinds = 1.0;               // tyle kształtów obok siebie w `tex`; który, losuje `anim_offset` cząstki
void vertex() {
	UV.x = (UV.x + floor(clamp(INSTANCE_CUSTOM.z, 0.0, 0.999) * kinds)) / kinds;
	//BILLBOARD
}
void fragment() {
	if ((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y < floor_y) {
		discard;
	}
	vec4 c = COLOR * albedo * texture(tex, UV);
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ROUGHNESS = roughness;
}
"
const DROP_BILLBOARD := "MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);"

func _drop_material(billboard: bool, shaded: bool, floor_y: float) -> ShaderMaterial:
	var key := Vector2i(int(billboard), int(shaded))
	if not _drop_shaders.has(key):
		var sh := Shader.new()
		sh.code = DROP_SHADER.replace("//MODE", "" if shaded else ", unshaded").replace("//BILLBOARD", DROP_BILLBOARD if billboard else "")
		_drop_shaders[key] = sh
	var m := ShaderMaterial.new()
	m.shader = _drop_shaders[key]
	m.set_shader_parameter("floor_y", floor_y)
	return m

## Rozbryzg od kroków w błocie / oleju / wodzie: strumień kropel z poziomu tafli (węzeł `host` to model postaci lub wroga, opuszczony o `wade`).
## Krople nikną na tafli (`DROP_SHADER`), nie pod nią.
func _splash_update(host: Node3D, feet_px: Vector2, speed_px: float, layer: int, wade := 0.0) -> void:
	var id := host.get_instance_id()
	var kind := _liquid_kind(feet_px)
	var sp: CPUParticles3D = _splash.get(id)
	if sp != null and not is_instance_valid(sp):
		sp = null
		_splash.erase(id)
	if kind < 0:
		if sp != null:
			sp.emitting = false
		return
	if sp == null:
		sp = CPUParticles3D.new()
		sp.name = "LiquidSplash"
		sp.amount = 22
		sp.lifetime = 0.65
		sp.local_coords = false
		sp.direction = Vector3.UP
		sp.spread = 42.0
		sp.initial_velocity_min = 1.2
		sp.initial_velocity_max = 2.9
		sp.gravity = Vector3(0.0, -8.0, 0.0)
		sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		sp.emission_box_extents = Vector3(0.25, 0.02, 0.18)
		var dm := SphereMesh.new()
		dm.radius = 0.5
		dm.height = 1.0
		dm.radial_segments = 6
		dm.rings = 3
		dm.material = _drop_material(false, true, -1000.0)    # cieniowane: krople widać w świetle sceny, w ciemności nie świecą (GDD §8.3)
		sp.mesh = dm
		sp.scale_amount_min = 0.025
		sp.scale_amount_max = 0.075
		sp.position = Vector3(0.0, -0.05, 0.2)
		sp.layers = layer
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.set_meta("kind", -1)
		host.add_child(sp)
		_splash[id] = sp
	if int(sp.get_meta("kind")) != kind:
		sp.set_meta("kind", kind)
		var m := (sp.mesh as SphereMesh).material as ShaderMaterial
		m.set_shader_parameter("albedo", [Color(0.075, 0.056, 0.040, 0.95), Color(0.03, 0.03, 0.036, 0.95), Color(0.20, 0.18, 0.12, 0.8)][kind])
	var r := int(floor((feet_px.y + 1.0) / 16.0))                    # wiersz cieczy jak w `_liquid_kind`; tafla = krawędź kafla minus osiadanie
	var surf := Level3D.px_to_m(Vector2(0.0, float(r) * 16.0)).y - (Liquid3D.LIQUID_SINK_MUD if kind == 0 else Liquid3D.LIQUID_SINK)
	((sp.mesh as SphereMesh).material as ShaderMaterial).set_shader_parameter("floor_y", surf)
	sp.position.y = wade - 0.03
	sp.emitting = speed_px > 22.0

func _set_layer(root: Node, layer: int) -> void:
	for mi in root.find_children("*", "VisualInstance3D", true, false):
		(mi as VisualInstance3D).layers = layer

# ---------------------------------------------------------------- pociski i cząsteczki (efekty w 3D)

func _emissive(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if col.a < 0.99 else BaseMaterial3D.TRANSPARENCY_DISABLED
	return m

func _box(parent: Node3D, size: Vector3, at: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = _emissive(col)
	mi.position = at
	mi.layers = LAYER_ACTORS
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

func _sphere(parent: Node3D, r: float, at: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 12
	s.rings = 6
	mi.mesh = s
	mi.material_override = _emissive(col)
	mi.position = at
	mi.layers = LAYER_ACTORS
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

## Pocisk 2D → smuga 3D (ten sam kształt co `projectile.gd::_draw`: ogon, głowa; granat, rakieta i bełt osobno); rysunek 2D chowamy.
func _make_proj(n: Node2D) -> void:
	var d = n.get("_def")
	if d == null:
		return
	var root := Node3D.new()
	root.name = "Proj_%d" % n.get_instance_id()
	var col: Color = d.tracer_color
	var tail := float(d.tracer_len) * PX
	var fast: bool = n.has_method("is_fast") and n.is_fast()
	if fast:
		# szybka kula: smuga (poświata + rdzeń) od ogona do głowy, rozciągana co klatkę w `_sync_projectiles`
		var pellet := int(d.pellets) > 1
		var halo := _trace_quad(Color(col.r, col.g, col.b, 0.5 if pellet else 0.8))
		var core := _trace_quad(Color(1.0, 0.97, 0.85, 0.85 if pellet else 1.0))
		root.add_child(halo)
		root.add_child(core)
		root.set_meta("trace", [halo, core, TRACE_W_PELLET if pellet else TRACE_W])
	elif n.has_method("sticks_on_hit") and n.sticks_on_hit():
		_box(root, Vector3(maxf(tail, 0.5), 0.035, 0.035), Vector3(-maxf(tail, 0.5) * 0.5, 0.0, 0.0), Color(0.62, 0.5, 0.34))
		_box(root, Vector3(0.3, 0.06, 0.06), Vector3(0.22, 0.0, 0.0), Color(0.85, 0.85, 0.9))
	elif float(d.blast_radius) > 0.0 or String(d.get("payload")) != "":
		# granat 40 mm: ok. 2× naturalnej średnicy (8 cm), żeby był czytelny z kamery bocznej — wcześniej kula 40 cm; żar zapalnika z tyłu
		_sphere(root, 0.04, Vector3.ZERO, Color(0.3, 0.32, 0.2))
		_sphere(root, 0.028, Vector3(-0.045, 0.0, 0.0), Color(1.0, 0.7, 0.3))
	elif float(d.homing) > 0.0:
		# rakieta (FALCON-6): stalowy kadłub 12 cm i płomień silnika za nim — miękki pas ogon → dysza, rozciągany co klatkę od wylotu lufy.
		# Do 1.7.842 ogon był sztywnym prostopadłościanem 1,15 m: tuż po strzale (rakieta startuje wolno) sięgał przez strzelca za jego plecy
		var halo := _trace_quad(Color(col.r, col.g * 0.72, col.b * 0.4, 0.85))
		var core := _trace_quad(Color(1.0, 0.95, 0.8, 1.0))
		var glow := _glow_quad(Color(1.0, 0.72, 0.38, 0.95))
		for q in [halo, core, glow]:
			root.add_child(q)
		var body := _rocket_body()
		root.add_child(body)
		root.set_meta("rocket", [halo, core, glow, body])
	else:
		_box(root, Vector3(maxf(tail, 0.1), 0.05, 0.05), Vector3(-tail * 0.5, 0.0, 0.0), Color(col.r, col.g, col.b, 0.22))
		_box(root, Vector3(maxf(tail * 0.5, 0.05), 0.07, 0.07), Vector3(-tail * 0.25, 0.0, 0.0), Color(col.r, col.g, col.b, 0.7))
		_box(root, Vector3(0.2, 0.06, 0.06), Vector3(0.04, 0.0, 0.0), Color(1.0, 0.97, 0.85))
	_world.add_child(root)
	n.self_modulate = Color(1, 1, 1, 0)
	# strzał gracza brodzącego w cieczy: jego model (i lufa) stoi niżej niż w symulacji; na stopniu i przy krawędzi model stoi na gruncie obok
	# stóp ciała 2D (char3d.gd `ground_m`, `ground_x_m`); model zdalnego gracza stoi tam, gdzie go widać (`_vis_pos`, kilka px za pozycją
	# z ostatniej paczki) — smuga wychodzi z widocznej lufy i na pierwszych metrach lotu wraca na prawdziwy tor (trafienia liczy serwer z toru symulacji)
	var drop := 0.0
	var stand := Vector3.ZERO
	var vis_off := Vector2.ZERO
	for p in _rigs.keys():
		if not is_instance_valid(p) or int(p.get("player_id")) != int(n.get("shooter_id")) or (p as Node2D).global_position.distance_to(n.get("origin")) >= 40.0:
			continue
		drop = float(_rigs[p].get("wade", 0.0))
		vis_off = _vis_pos(p) - (p as Node2D).global_position
		var c3 = p.get("c3d")
		stand = Vector3(float(c3.ground_x_m), float(c3.ground_m), 0.0) if c3 != null else Vector3.ZERO
	_proj[n.get_instance_id()] = [n, root, Level3D.px_to_m(vis_off) + stand + Vector3(0.0, -drop, 0.0)]

## Kadłub mikrorakiety: cieniowany stalowy walec ze stożkiem, oś wzdłuż +X.
func _rocket_body() -> Node3D:
	var body := Node3D.new()
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.62, 0.6, 0.55)
	steel.metallic = 0.8
	steel.roughness = 0.35
	for c in [[0.085, 0.014, 0.014, -0.0175], [0.035, 0.002, 0.014, 0.0425]]:      # [długość, promień z przodu, z tyłu, środek na osi]
		var mi := MeshInstance3D.new()
		var m := CylinderMesh.new()
		m.height = float(c[0])
		m.top_radius = float(c[1])
		m.bottom_radius = float(c[2])
		m.radial_segments = 10
		m.rings = 1
		mi.mesh = m
		mi.material_override = steel
		mi.position = Vector3(float(c[3]), 0.0, 0.0)
		mi.rotation = Vector3(0.0, 0.0, -PI * 0.5)
		mi.layers = LAYER_ACTORS
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)
	return body

## Część przesunięcia widocznej lufy `off`, która została w punkcie `at` (px) toru: pełne przy wylocie, zero po WADE_SHOT_BLEND_M lotu.
func _shot_off(n: Node2D, off: Vector3, at: Vector2) -> Vector3:
	return off * clampf(1.0 - (at.distance_to(n.get("origin")) + float(n.get("flown"))) * PX / WADE_SHOT_BLEND_M, 0.0, 1.0)

func _sync_projectiles() -> void:
	for n in get_tree().get_nodes_in_group("projectiles"):
		if n is Node2D and not n.is_queued_for_deletion() and not _proj.has(n.get_instance_id()):
			_make_proj(n)
	for id in _proj.keys():
		var pr: Array = _proj[id]
		var src = pr[0]
		var px: Node3D = pr[1]
		if not is_instance_valid(src) or (src as Node).is_queued_for_deletion():
			if is_instance_valid(px):
				px.queue_free()
			_proj.erase(id)
			continue
		var s2 := src as Node2D
		# pozycja między krokami fizyki (projectile.gd `vis_pos`): przy obrazie szybszym niż 60 Hz pocisk nie skacze co krok
		var at2: Vector2 = s2.call("vis_pos") if s2.has_method("vis_pos") else s2.global_position
		var off := _shot_off(s2, pr[2], at2)
		if px.has_meta("trace"):
			var tr: Array = px.get_meta("trace")
			var head: Vector2 = at2
			var tail_at: Vector2 = head - (s2.get("direction") as Vector2) * float(s2.call("tracer_len_at", head))
			var w: Vector2 = tr[2]
			var a3 := Level3D.px_to_m(tail_at) + _shot_off(s2, pr[2], tail_at) + _shot_z(s2, tail_at)
			var b3 := Level3D.px_to_m(head) + off + _shot_z(s2, head)
			_span_quad(tr[0], a3, b3, w.x)
			_span_quad(tr[1], a3, b3, w.y)
			continue
		if px.has_meta("rocket"):
			_rocket_frame(px.get_meta("rocket"), s2, off, at2)
			continue
		px.position = Level3D.px_to_m(at2) + off + _shot_z(s2, at2)
		px.rotation = Vector3(0.0, 0.0, -s2.global_rotation)

## Głębokość pocisku w punkcie `at` (px): przy wylocie w płaszczyźnie broni (z = 0), po SHOT_Z_M metrach lotu SHOT_Z przed postaciami.
## Stałe 0,3 m od startu przesuwało pocisk na ekranie względem lufy (perspektywa; gracz nisko w kadrze → kula wychodziła do ok. 10 cm pod lufą).
func _shot_z(n: Node2D, at: Vector2) -> Vector3:
	return Vector3(0.0, 0.0, SHOT_Z * clampf((at.distance_to(n.get("origin")) + float(n.get("flown"))) * PX / SHOT_Z_M, 0.0, 1.0))

## Klatka mikrorakiety: płomień od przebytej drogi (nigdy za wylot), drżący jak prawdziwy ciąg; kadłub i żar dyszy na czele.
func _rocket_frame(r: Array, n: Node2D, off: Vector3, head: Vector2) -> void:
	var d: Vector2 = n.get("direction")
	var at := Level3D.px_to_m(head) + off + _shot_z(n, head)
	var fwd := Vector3(d.x, -d.y, 0.0)
	var nozzle := at - fwd * 0.06
	var tail := nozzle - fwd * maxf(float(n.call("tracer_len_at", head)) * PX - 0.06, 0.01)
	var k := randf_range(0.8, 1.15)
	_span_quad(r[0], tail, nozzle + fwd * 0.03, ROCKET_W.x * k)
	_span_quad(r[1], nozzle.lerp(tail, 0.62), nozzle + fwd * 0.02, ROCKET_W.y * k)
	_span_quad(r[2], nozzle - fwd * 0.11 * k, nozzle + fwd * 0.11 * k, 0.22 * k)
	(r[3] as Node3D).position = at
	(r[3] as Node3D).rotation = Vector3(0.0, 0.0, -d.angle())

## Pula emiterów obłoczków (DESTRUCTION_PLAN.md D4): do 1.7.496 każde trafienie tworzyło nowy `CPUParticles3D` (węzeł, siatka, bufor
## instancji, minutnik do zwolnienia) — przy serii z M-83 w ścianę kilkadziesiąt węzłów na sekundę. Teraz emiter wraca do puli, gdy jego
## cząstki zgasną, a następny obłoczek przestawia mu parametry i `restart()`. Ponad `BURST_POOL` naraz najstarszy jest urywany.
const BURST_POOL := 96
var _burst_busy: Array = []                 ## [CPUParticles3D, koniec w ms] — w kolejności użycia
var _burst_free: Array = []                 ## zgaszone emitery gotowe do ponownego użycia
static var stat_burst_new := 0              ## test / dev: emitery utworzone od startu
static var stat_burst_reuse := 0            ## …i obłoczki puszczone na emiterze z puli
static var stat_burst_seq := 0              ## numer ostatniego obłoczka (meta „seq” emitera — test rozpoznaje po nim świeże obłoczki)
var _burst_quads := {}                      ## rodzaj siatki → wspólna siatka (billboard / bryłka / drzazga)
var _fade_ramp: Gradient                    ## zanikanie pyłu (`fade`): pełny kolor → przezroczysty
var _chip_curve: Curve                      ## bryłki i drzazgi maleją pod koniec życia zamiast znikać naraz

## Emiter z puli (albo nowy, gdy wszystkie są zajęte i jest jeszcze miejsce).
func _burst_node() -> CPUParticles3D:
	var now := Time.get_ticks_msec()
	var i := 0
	while i < _burst_busy.size():
		var e: Array = _burst_busy[i]
		if not is_instance_valid(e[0]):
			_burst_busy.remove_at(i)
		elif int(e[1]) <= now:
			(e[0] as CPUParticles3D).visible = false
			_burst_free.append(e[0])
			_burst_busy.remove_at(i)
		else:
			i += 1
	while not _burst_free.is_empty():
		var fp = _burst_free.pop_back()
		if is_instance_valid(fp):
			stat_burst_reuse += 1
			return fp
	if _burst_busy.size() >= BURST_POOL:
		var old: Array = _burst_busy.pop_front()            # urwany najstarszy obłoczek
		stat_burst_reuse += 1
		return old[0]
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.layers = LAYER_ACTORS
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	_world.add_child(p)
	stat_burst_new += 1
	return p

## Liczba emiterów obłoczków w scenie (test: pula nie rośnie z liczbą trafień).
func burst_nodes() -> int:
	return _burst_busy.size() + _burst_free.size()

## Wołane z `Vfx.burst_fx`: jednorazowy wybuch cząsteczek w scenie (billboardy, rozrzut w płaszczyźnie gry); opis w `cfg` — patrz vfx.gd.
## Poza polami z vfx.gd: `mesh` — "chip" (kanciasta bryłka) / "splinter" (drzazga): cieniowane bryły koziołkujące w płaszczyźnie gry, "streak" — iskra w kresce,
## `smin`/`smax` to wtedy mnożnik ich rozmiaru; `fade` — kolor gaśnie do przezroczystego przez całe życie (pył); `box` — pół wymiarów
## prostokąta emisji w px (pył z pasa stropu); `z` — odległość ku kamerze w m (domyślnie 0,2: przed postacią).
func spawn_burst(pos: Vector2, cfg: Dictionary) -> void:
	if _world == null or not is_instance_valid(_world):
		return
	var lift := 0.0                          # m: w fali Pijawki krople wylatują z jej tafli, nie z dna
	if cfg.has("floor_px"):
		var lw := _leech_water_at(Vector2(pos.x, float(cfg["floor_px"]) + 3.0))
		if lw != null:
			lift = lw.top_at(pos.x)
			var body := bool(cfg.get("body", false))
			if lift > WADE_MAX and not body and not bool(cfg.get("shot", false)):
				return                               # krok po dnie głęboko pod falą: na jej tafli, nad głową gracza, nic nie pluska
			if not body:
				lw.hit(pos.x, float(cfg.get("amount", 14)) / 24.0)                      # kula albo kawałek ciała zostawia na tafli krąg
	var life := float(cfg.get("life", 0.5))
	var dir: Vector2 = cfg.get("dir", Vector2.UP)
	var grav: Vector2 = cfg.get("gravity", Vector2(0.0, 500.0))
	var kind := String(cfg.get("mesh", ""))
	var solid := kind == "chip" or kind == "splinter"
	var gore := kind == "gore"               # bryzg krwi: w płaszczyźnie gry, wydłużony wzdłuż lotu
	var streak := kind == "streak"           # iskra: świecąca kreska wzdłuż lotu
	var moth := kind in MothFx.KINDS
	var p := _burst_node()
	var layer := int(cfg.get("layer", LAYER_ACTORS))
	if p.layers != layer:
		p.visible = false                    # zmiana warstwy na widocznym zostawia stare powiązania ze światłami (`_moth_layer`)
		p.layers = layer
	p.damping_min = float(cfg.get("damp", 0.0)) * PX
	p.damping_max = p.damping_min
	p.explosiveness = float(cfg.get("explosiveness", 0.95))
	p.amount = maxi(1, int(cfg.get("amount", 8)))
	p.lifetime = life
	p.direction = Vector3(dir.x, -dir.y, 0.0)
	p.spread = float(cfg.get("spread", 60.0))
	p.initial_velocity_min = float(cfg.get("vmin", 20.0)) * PX
	p.initial_velocity_max = float(cfg.get("vmax", 60.0)) * PX
	p.gravity = Vector3(grav.x * PX, -grav.y * PX, 0.0)
	var sk := 1.0 if solid or gore or streak or moth else Vfx.BLOB_SCALE
	p.scale_amount_min = float(cfg.get("smin", 1.0)) * sk
	p.scale_amount_max = float(cfg.get("smax", 1.0)) * sk
	p.color = cfg.get("color", Color.WHITE)
	p.particle_flag_disable_z = solid or gore or streak
	p.particle_flag_align_y = gore or streak
	p.anim_offset_max = 1.0 if gore or moth else 0.0
	p.angle_min = 0.0
	p.angle_max = 360.0 if solid else 0.0
	p.angular_velocity_min = -900.0 if solid else 0.0
	p.angular_velocity_max = 900.0 if solid else 0.0
	p.scale_amount_curve = _chip_scale_curve() if solid or kind == "moth_scrap" else null
	p.color_ramp = _fade_gradient() if bool(cfg.get("fade", false)) else null
	if cfg.has("box"):
		var bx: Vector2 = cfg["box"]
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(bx.x * PX, bx.y * PX, 0.0 if gore else 0.25)
	else:
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT
	if cfg.has("floor_px"):                  # krople cieczy (`Vfx.splash`): nikną na tafli w `floor_px` zamiast spadać metrami pod grunt
		var fm := _drop_material(true, bool(cfg.get("shaded", false)), Level3D.px_to_m(Vector2(0.0, float(cfg["floor_px"]))).y - Liquid3D.LIQUID_SINK + lift)
		fm.set_shader_parameter("tex", Vfx.blob_texture())
		fm.set_shader_parameter("roughness", 1.0)        # jak domyślny StandardMaterial3D pozostałych wybuchów
		var q := QuadMesh.new()
		q.size = Vector2(8.0, 8.0) * PX
		q.material = fm
		p.mesh = q
	elif gore:
		var pool_y := _leech_floor(pos.x)
		p.mesh = _gore_mesh(pool_y, Vector2(0.10, 0.30)) if pool_y > -1000.0 else _burst_mesh("gore", cfg)
	else:
		p.mesh = _burst_mesh(kind if solid or streak or moth else ("shaded" if bool(cfg.get("shaded", false)) else "flat"), cfg)
	p.position = Level3D.px_to_m(pos) + Vector3(0.0, lift, maxf(float(cfg.get("z", 0.2)) + _lane_lift(pos), _leech_front(pos) if gore else -INF))
	if cfg.has("at"):
		p.position = cfg["at"]               # punkt w scenie [m], gdy widok pokazuje źródło gdzie indziej niż symulacja (Ćma na szkle)
	p.visible = true
	stat_burst_seq += 1
	p.set_meta("seq", stat_burst_seq)
	p.restart()
	# emisja trwa (1 − explosiveness) życia, każda cząstka żyje `life`
	_burst_busy.append([p, Time.get_ticks_msec() + int((life * (2.0 - p.explosiveness) + 0.1) * 1000.0)])

## Okruch obraca się w płaszczyźnie XY. Nierówny obrys i przesunięte wierzchołki
## dają różne załamania światła przy obrocie. 12 trójkątów, jedna siatka w _burst_quads.
func _rock_chip(mat: StandardMaterial3D) -> ArrayMesh:
	var rim := PackedVector3Array([
		Vector3(-0.035, -0.005, 0), Vector3(-0.018, 0.021, 0),
		Vector3(0.007, 0.018, 0), Vector3(0.036, 0.002, 0),
		Vector3(0.013, -0.013, 0), Vector3(-0.018, -0.020, 0),
	])
	var front := Vector3(-0.010, 0.005, 0.019)
	var back := Vector3(0.008, -0.004, -0.014)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	st.set_smooth_group(-1)
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(front)
		st.add_vertex(b)
		st.add_vertex(a)
		st.add_vertex(back)
	st.generate_normals()
	return st.commit()

## Wspólna siatka obłoczka danego rodzaju: billboard z miękką plamką (cieniowany / nie) albo bryłka / drzazga.
func _burst_mesh(kind: String, cfg: Dictionary) -> Mesh:
	if _burst_quads.has(kind):
		return _burst_quads[kind]
	var m: Mesh
	if kind == "chip" or kind == "splinter":
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.92
		if kind == "chip":
			m = _rock_chip(mat)
		else:
			var bm := BoxMesh.new()
			bm.size = Vector3(0.16, 0.025, 0.03)
			bm.material = mat
			m = bm
	elif kind in MothFx.KINDS:
		m = MothFx.mesh(kind, DROP_BILLBOARD)
	elif kind == "gore":
		m = _gore_mesh(-1000.0, Vector2(0.10, 0.30))
	elif kind == "streak":
		var sq := QuadMesh.new()
		sq.size = Vector2(0.016, 0.20)
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.vertex_color_use_as_albedo = true
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.albedo_texture = Vfx.blob_texture()
		sq.material = sm
		m = sq
	else:
		var q := QuadMesh.new()
		q.size = Vector2(8.0, 8.0) * PX
		q.material = _burst_material(cfg)
		m = q
	_burst_quads[kind] = m
	return m

func _fade_gradient() -> Gradient:
	if _fade_ramp == null:
		_fade_ramp = Gradient.new()
		_fade_ramp.set_color(0, Color(1, 1, 1, 0.0))
		_fade_ramp.add_point(0.1, Color(1, 1, 1, 1.0))
		_fade_ramp.set_color(_fade_ramp.get_point_count() - 1, Color(1, 1, 1, 0.0))
	return _fade_ramp

func _chip_scale_curve() -> Curve:
	if _chip_curve == null:
		_chip_curve = Curve.new()
		_chip_curve.add_point(Vector2(0.0, 1.0))
		_chip_curve.add_point(Vector2(0.65, 1.0))
		_chip_curve.add_point(Vector2(1.0, 0.0))
	return _chip_curve

var _burst_mats := {}                       ## cieniowany? → wspólny materiał cząstek (`_burst_material`)

## Materiał obłoczka cząstek — wspólny dla wszystkich obłoczków danego rodzaju (kolor idzie kolorem wierzchołka). Do 1.7.446 każdy obłoczek
## miał własny materiał: silnik trzyma shader wariantu tylko póki żyje materiał, który go używa, więc pierwszy obłoczek po przerwie budował
## shader od nowa (9–18 ms w środku walki — np. pyłek przy ciosie w rój ćm).
func _burst_material(cfg: Dictionary) -> StandardMaterial3D:
	var shaded := bool(cfg.get("shaded", false))
	if _burst_mats.has(shaded):
		return _burst_mats[shaded]
	var m := StandardMaterial3D.new()
	if not shaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.albedo_texture = Vfx.blob_texture()
	_burst_mats[shaded] = m
	return m

# ---------------------------------------------------------------- dekoracje mapy (kamienie, kłody, płoty, kości)

## Indeks dekoracji → [model albo lista wariantów (wybór z pozycji), skala]. 0–7 jak w `bake_sprites.PROPS` (kamienie i kości losuje
## `level.gd: _place_deco`), 8+ tylko z akcentów map (`ACCENTS`). Kamienie i dekoracje 8+ to skany Poly Haven w naturalnej skali.
## 17 (zestaw rur `pipes` przy ścianie tła) usunięty 2026-11-18: panel rur stojący na podłodze bez podłączenia nie miał sensu (uwaga z gry).
const DECO_MODELS := {3: [["rock", "rock_b", "rock_c", "rock", "stump"], 1.0], 4: ["bones", 0.7], 6: ["fence", 0.34], 7: ["logs", 1.0],   ## płot: model ma 6,5 m wysokości — w skali 0,34 ok. 2,2 m
	8: ["fire_pit", 1.0], 9: ["stump", 1.0], 10: ["trunk_big", 1.0], 11: ["barrel_stove", 1.0], 12: ["mil_crate", 1.0], 13: ["tyre", 1.0],
	14: ["barrier", 1.0], 15: ["shelf_n", 1.0], 16: ["shelf_b", 1.0], 18: ["compressor", 1.0], 19: ["cart", 1.0], 20: ["barrel_n", 1.0], 21: ["jerrycan", 1.0], 22: ["gas_mask", 1.0]}
## Głębokość (z, m) dekoracji stojących w stałym miejscu za płaszczyzną gry; pozostałe leżą losowo w głębi bryły gruntu.
const DECO_FLAT := [13]                    ## opona leży na boku w trawie, nie stoi na sztorc (`Level3D.lay_flat`)
const DECO_Z := {6: -0.9, 7: -0.9, 8: -0.8, 9: -1.3, 10: -1.9, 11: -0.95, 12: -1.0, 13: -0.85, 14: -0.9,
	15: -1.4, 16: -1.4, 18: -1.3, 19: -1.2, 20: -1.2, 21: -1.1, 22: -1.95}   ## 15–20: wnętrza Składu i Pompowni

## Dekoracje z listy poziomu (`level.gd: _deco_list` — te same miejsca co w 2D) jako modele 3D w `MultiMesh`: kamienie i kości rozrzucone w głąb
## bryły gruntu, płoty, kłody i akcenty map tuż za płaszczyzną gry. Trzciny (5) mają własne bryły przy cieczach (`Wetland3D.build_liquid_props`).
func _build_deco(root: Node3D = null) -> void:
	if root == null:
		root = _geo
	var list = _level.get("_deco_list")
	if list == null:
		return
	var groups := {}
	for d in list:
		var id := int(d[1])
		if not DECO_MODELS.has(id):
			continue
		var feet: Vector2 = d[0]
		var h := int(feet.x) * 73856093 ^ int(feet.y) * 19349663
		var r1 := float(absi(h) % 1000) / 1000.0
		var r2 := float(absi(h >> 7) % 1000) / 1000.0
		var mdl = DECO_MODELS[id][0]
		var mname := String(mdl[absi(h >> 11) % (mdl as Array).size()]) if mdl is Array else String(mdl)
		var k := PX * float(DECO_MODELS[id][1]) * (0.85 + 0.4 * r2 if id == 3 else 1.0)
		var z: float = DECO_Z.get(id, lerpf(-1.9, -0.45, r1))
		var yaw := (PI if bool(d[2]) else 0.0) + (lerpf(-0.6, 0.6, r2) if id == 3 or id == 4 else lerpf(-0.08, 0.08, r2))
		var b := Basis(Vector3.UP, yaw).scaled(Vector3(k, k, k))
		if not groups.has(mname):
			groups[mname] = []
		var at := Level3D.px_to_m(feet) + Vector3(0.0, 0.0, z)
		var mm0 := Level3D.model_mesh(mname) if id in DECO_FLAT else []
		if not mm0.is_empty():
			(groups[mname] as Array).append(Level3D.lay_flat((mm0[1] as Transform3D) * (mm0[0] as Mesh).get_aabb(), at, k, r1 * TAU, lerpf(-0.1, 0.1, r2), 0.03))
			continue
		(groups[mname] as Array).append(Transform3D(b, at))
	for mname in groups:
		var ps := _item_scene(String(mname))
		if ps == null:
			continue
		var inst := ps.instantiate()
		var src := inst.find_children("*", "MeshInstance3D", true, false)
		if src.is_empty():
			inst.free()
			continue
		var smi := src[0] as MeshInstance3D
		var base := smi.global_transform if smi.is_inside_tree() else _local_xf(smi, inst)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = smi.mesh
		var xfs: Array = groups[mname]
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, (xfs[i] as Transform3D) * base)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Deco_" + String(mname)
		mmi.multimesh = mm
		mmi.layers = LAYER_WORLD
		Level3D.wet_prop(mmi, smi.mesh)
		root.add_child(mmi)
		inst.free()

## Przekształcenie węzła względem korzenia sceny, która nie jest jeszcze w drzewie.
func _local_xf(n: Node3D, root: Node) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent()
	while p != null and p != root and p is Node3D:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	if p == root and root is Node3D:
		xf = (root as Node3D).transform * xf
	return xf

# ---------------------------------------------------------------- wyciek oleju w przekroju budynku (FOREGROUND_PLAN.md F2b)

## Zaciek oleju na beczce (nakładka na materiał modelu): w układzie modelu pas od otworu w dół z kroplami i ciemna plama wokół otworu;
## przewrócona beczka — zalany wylot (górny koniec modelu).
const OIL_BARREL_OVERLAY := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, specular_schlick_ggx, diffuse_burley;
uniform vec4 leak = vec4(0.0, 0.3, 0.22, 1.0);     // kąt, wysokość otworu 0–1, szerokość (rad), 1 = jest
uniform float lying = 0.0;
uniform float h_px = 11.4;
varying vec3 op;
float h1(float x) { return fract(sin(x * 127.1) * 43758.5); }
void vertex() { op = VERTEX; }
void fragment() {
	float yh = op.y / h_px;
	float a = 0.0;
	if (lying > 0.5) {
		a = smoothstep(0.80, 0.93, yh);
	} else {
		float ang = atan(op.x, op.z);
		float da = abs(mod(ang - leak.x + 3.14159, 6.28318) - 3.14159);
		float drip = h1(floor(ang * 18.0)) * 0.25;
		float stripe = 1.0 - smoothstep(leak.z * 0.6, leak.z, da);
		float below = step(yh, leak.y) * smoothstep(-0.05 - drip, 0.12, yh - (leak.y - 0.55 - drip));
		float hole = 1.0 - smoothstep(0.03, 0.07, length(vec2(da * 0.6, yh - leak.y)));
		a = max(stripe * below, hole) * leak.w;
	}
	if (a < 0.02) { discard; }
	ALBEDO = vec3(0.012, 0.011, 0.010);
	ROUGHNESS = 0.06;
	SPECULAR = 1.0;
	ALPHA = a * 0.92;
}
"""

## Plamy i beczki wycieku (`Wetland3D.oil_spills`): plama w `Wetland3D.build_oil_stains`, beczki tu (model barrel_n z wgnieceniami w siatce
## i zaciekiem w nakładce). Warstwa świata — postacie i tak rysują się nad nią (warstwa graczy bez testu głębi).
func _build_oil_spills(root: Node3D, rows: Array) -> void:
	var spills := Wetland3D.oil_spills(rows)
	Wetland3D.build_oil_stains(root, spills)
	Wetland3D.build_oil_stains(root, Wetland3D.mud_spills(rows))     # kształt błota: plama w kolorach tafli nad bokami niecki
	Wetland3D.build_bogs(root, rows)                               # bagno przy korycie: błoto połączone z korytem w lesie i na bryle
	var ps := _item_scene("barrel_n")
	if ps == null or spills.is_empty():
		return
	var inst := ps.instantiate()
	var src := inst.find_children("*", "MeshInstance3D", true, false)
	if src.is_empty():
		inst.free()
		return
	var smi := src[0] as MeshInstance3D
	var base := _local_xf(smi, inst)
	var sh := Shader.new()
	sh.code = OIL_BARREL_OVERLAY
	var n := 0
	for sp: Dictionary in spills:
		for b: Dictionary in sp["barrels"]:
			var mi := MeshInstance3D.new()
			mi.name = "OilBarrel_%d" % n
			n += 1
			mi.mesh = _dent_mesh(smi.mesh, b["dents"])
			mi.layers = LAYER_WORLD
			if smi.material_override != null:
				mi.material_override = smi.material_override
			var ov := ShaderMaterial.new()
			ov.shader = sh
			ov.set_shader_parameter("leak", b["leak"])
			ov.set_shader_parameter("lying", 1.0 if bool(b["lying"]) else 0.0)
			ov.set_shader_parameter("h_px", Wetland3D.OIL_BARREL_H / PX)
			mi.material_overlay = ov
			mi.transform = Transform3D((b["basis"] as Basis).scaled(Vector3(PX, PX, PX)), b["pos"]) * base
			root.add_child(mi)
	inst.free()

## Kopia siatki beczki z wgnieceniami: wierzchołki boku przesunięte do osi (gauss wokół punktu kąt × wysokość), normalne przeliczone
## ze ścian wokół przesuniętych wierzchołków. `dents`: [Vector4 kąt, wysokość 0–1, promień px, głębokość px].
func _dent_mesh(src: Mesh, dents: Array) -> ArrayMesh:
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, src.surface_get_arrays(0))
	am.surface_set_material(0, src.surface_get_material(0))
	var mdt := MeshDataTool.new()
	if mdt.create_from_surface(am, 0) != OK:
		return am
	var aabb := src.get_aabb()
	var h := aabb.size.y
	var rad := aabb.size.x * 0.5
	var moved := {}
	for i in mdt.get_vertex_count():
		var v := mdt.get_vertex(i)
		var rxz := Vector2(v.x, v.z)
		if rxz.length() < rad * 0.75:
			continue
		var ang := atan2(v.x, v.z)
		var disp := 0.0
		for d: Vector4 in dents:
			var da := absf(fposmod(ang - d.x + PI, TAU) - PI) * rad
			var dy := v.y - d.y * h
			disp += d.w * exp(-(da * da + dy * dy) / (d.z * d.z))
		if disp > 0.01:
			var dir := rxz.normalized()
			mdt.set_vertex(i, v - Vector3(dir.x, 0.0, dir.y) * disp)
			moved[i] = true
	for i: int in moved:
		var nsum := Vector3.ZERO
		for f in mdt.get_vertex_faces(i):
			var a := mdt.get_vertex(mdt.get_face_vertex(f, 0))
			var b := mdt.get_vertex(mdt.get_face_vertex(f, 1))
			var c := mdt.get_vertex(mdt.get_face_vertex(f, 2))
			nsum += (c - a).cross(b - a)
		if nsum.length() > 1e-6:
			var nn := nsum.normalized()
			mdt.set_vertex_normal(i, nn if nn.dot(mdt.get_vertex_normal(i)) >= 0.0 else -nn)
	am.clear_surfaces()
	mdt.commit_to_surface(am)
	am.surface_set_material(0, src.surface_get_material(0))
	return am

# ---------------------------------------------------------------- drzwi wyjścia z kryjówki

const LD_STATE_COLORS := [Color(0.95, 0.16, 0.10), Color(1.0, 0.62, 0.12), Color(0.35, 1.0, 0.45)]   ## lampa ON AIR: nikt / część drużyny / wszyscy gotowi
var _launch_doors := {}                   ## id węzła drzwi (launch_door.gd) → {root, mat, light}

## Drzwi bunkrowe na końcu strefy startu: rama i skrzydło w tylnej ścianie, lampa ON AIR nad nimi (kolor = gotowość drużyny)
## i pasy ostrzegawcze na podłodze strefy. Odtwarzane po przebudowie geometrii mapy (korzeń wisi w `_geo`).
func _sync_launch_doors() -> void:
	for id in _launch_doors.keys():
		if not is_instance_valid((_launch_doors[id] as Dictionary)["root"]):
			_launch_doors.erase(id)
	for n in get_tree().get_nodes_in_group("launch_door"):
		if not (n is Node2D) or _geo_key == "":
			continue
		var d = _launch_doors.get(n.get_instance_id())
		if d == null:
			d = _build_launch_door(n as Node2D)
			_launch_doors[n.get_instance_id()] = d
		var st := clampi(int(n.get("state")), 0, 2)
		var cancel := float(n.get("cancel"))
		var col: Color = (LD_STATE_COLORS[st] as Color).lerp(LD_STATE_COLORS[0], clampf(cancel * 2.0, 0.0, 1.0))
		var t := float(Time.get_ticks_msec()) * 0.001
		var pulse := 0.55 + 0.45 * sin(t * 8.0) if st == 1 else (0.8 + 0.2 * sin(t * 6.0) if st == 2 else 1.0)
		var mat := d["mat"] as StandardMaterial3D
		mat.albedo_color = col
		mat.emission = col
		mat.emission_energy_multiplier = 3.0 * pulse
		var lt := d["light"] as OmniLight3D
		lt.light_color = col
		lt.light_energy = 1.6 * pulse + 2.0 * cancel
		# pad, kurtyna i światło nad strefą: kolor stanu, siła rośnie od pustej strefy przez część drużyny do odliczania
		var pad_a: float = [0.10, 0.24, 0.34][st] * pulse + 0.25 * cancel
		var k: float = [0.0, 0.5, 0.85][st] * pulse + 0.6 * cancel
		(d["pad"] as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, pad_a)
		var cm := d["curtain"] as ShaderMaterial
		cm.set_shader_parameter("col", Vector3(col.r, col.g, col.b))
		cm.set_shader_parameter("k", k)
		var spot := d["spot"] as SpotLight3D
		spot.light_color = col
		spot.light_energy = float([0.0, 1.2, 2.6][st]) * pulse + 2.0 * cancel
		# sloty graczy: jedno pole na człowieka, zapalone u gotowych
		var total := clampi(int(n.get("total")), 1, 4)
		var ready_n := int(n.get("ready_n"))
		var slots: Array = d["slots"]
		for i in slots.size():
			var sm: StandardMaterial3D = slots[i]["mat"]
			var on := i < ready_n
			(slots[i]["mi"] as MeshInstance3D).visible = i < total
			sm.albedo_color = col if on else Color(0.16, 0.13, 0.11)
			sm.emission = col if on else Color(0.0, 0.0, 0.0)
			sm.emission_energy_multiplier = 2.2 if on else 0.0
		# licznik gotowych pod lampą; odliczanie pokazuje tylko HUD (cyfra na drzwiach i kogut usunięte w 1.7.307 — dublowały HUD)
		var count := d["count"] as Label3D
		count.text = "%d / %d" % [ready_n, maxi(1, int(n.get("total")))]
		count.modulate = Color(col.r, col.g, col.b, 0.85)

## Szerokość napisu `lbl` w metrach (czcionka `font` albo domyślna).
func _label_w(lbl: Label3D, font: Font) -> float:
	var f := font if font != null else ThemeDB.fallback_font
	return f.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lbl.font_size).x * lbl.pixel_size

## Ciemna płyta z obrzeżem za napisem, jak tabliczki stanowisk: jasny napis na jasnym tynku (`plaster3d.gd`) tracił ok. 40% kontrastu.
func _sign_plate(root: Node3D, lbl: Label3D, font: Font, at: Vector3) -> void:
	var w := _label_w(lbl, font) + HubSigns.PAD_M * 2.0
	var h := float(lbl.font_size) * lbl.pixel_size * 0.85
	_ld_box(root, Vector3(w + 0.06, h + 0.06, 0.03), at + Vector3(0.0, 0.0, -0.02), _hp_mat(Color(0.2, 0.19, 0.17), 0.7, 0.5))
	_ld_box(root, Vector3(w, h, 0.03), at, _hp_mat(Color(0.07, 0.075, 0.07), 0.3, 0.75))

## Ciemny pas farby na ścianie pod napisem malowanym szablonem (z tego samego powodu co `_sign_plate`).
func _paint_band(root: Node3D, lbl: Label3D, font: Font, at: Vector3) -> void:
	var w := _label_w(lbl, font) + 0.5
	var h := float(lbl.font_size) * lbl.pixel_size * 0.95
	var mi := _ld_box(root, Vector3(w, h, 0.004), at, _hp_mat(Color(0.035, 0.04, 0.034), 0.0, 0.7))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _ld_box(root: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.layers = LAYER_WORLD
	mi.position = pos
	root.add_child(mi)
	return mi

func _build_launch_door(n: Node2D) -> Dictionary:
	var zone: Rect2 = n.get("zone")
	var root := Node3D.new()
	root.name = "LaunchDoor"
	_geo.add_child(root)
	var foot := Level3D.px_to_m(n.global_position)
	root.position = Vector3(foot.x, foot.y, 0.0)
	HubDoor3D.build(root, "launch", LAYER_WORLD)                                        # ościeżnica w murze, skrzydło z kołem zamka
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.emission_enabled = true
	lamp_mat.albedo_color = LD_STATE_COLORS[0]
	lamp_mat.emission = LD_STATE_COLORS[0]
	_ld_box(root, Vector3(0.8, 0.24, 0.1), Vector3(0.0, 3.25, -1.74), lamp_mat)         # lampa ON AIR nad drzwiami
	var light := OmniLight3D.new()
	light.omni_range = 5.5
	light.light_volumetric_fog_energy = 0.8
	light.layers = LAYER_WORLD | LAYER_ACTORS
	light.position = Vector3(0.0, 3.0, -1.2)
	root.add_child(light)
	# pasy ostrzegawcze (żółto-czarne) wzdłuż przodu i tyłu strefy
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			img.set_pixel(x, y, Color(0.92, 0.72, 0.10) if ((x + y) / 4) % 2 == 0 else Color(0.06, 0.06, 0.05))
	var tex := ImageTexture.create_from_image(img)
	var hz := StandardMaterial3D.new()
	hz.albedo_texture = tex
	hz.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	hz.roughness = 0.9
	var wm := zone.size.x * PX
	hz.uv1_scale = Vector3(wm / 0.12, 1.0, 1.0)
	var cx := zone.get_center().x * PX - foot.x
	for zz in [0.55, -0.55]:
		_ld_box(root, Vector3(wm, 0.012, 0.12), Vector3(cx, 0.008, zz), hz)
	# pad na podłodze strefy (świecący, z krawędziami), kurtyna światła, światło z sufitu, sloty graczy i napis na ścianie
	var cxm := zone.get_center().x * PX - foot.x
	var pad_mat := StandardMaterial3D.new()
	pad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pad_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pad_mat.albedo_color = Color(0.9, 0.2, 0.1, 0.1)
	var pad := _ld_box(root, Vector3(wm, 0.01, 1.3), Vector3(cxm, 0.012, 0.0), pad_mat)
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var csh := Shader.new()
	# kurtyna: poświata od padu w górę, gaśnie do zera na 2 m nad podłogą (jasność z wysokości, nie z UV: dawniej świeciła też górna krawędź
	# quada — biały pas nad głowami na całą szerokość strefy, prześwietlony przez glow; usunięty w 1.7.307)
	csh.code = "shader_type spatial;\nrender_mode unshaded, blend_add, cull_disabled, depth_draw_never;\nuniform vec3 col : source_color = vec3(0.3, 1.0, 0.4);\nuniform float k = 0.0;\nuniform float half_h = 1.7;\nvarying float v_h;\nvoid vertex() {\n	v_h = VERTEX.y + half_h;\n}\nvoid fragment() {\n	float v = pow(clamp(1.0 - v_h / 2.0, 0.0, 1.0), 2.0);\n	float h = smoothstep(0.0, 0.06, UV.x) * smoothstep(1.0, 0.94, UV.x);\n	float rays = 0.7 + 0.3 * sin(UV.x * 70.0 + TIME * 1.4);\n	ALBEDO = col * k * 0.45 * v * h * rays;\n}\n"
	var curtain_mat := ShaderMaterial.new()
	curtain_mat.shader = csh
	var cq := QuadMesh.new()
	cq.size = Vector2(wm, 3.4)
	var cmi := MeshInstance3D.new()
	cmi.mesh = cq
	cmi.material_override = curtain_mat
	cmi.layers = LAYER_WORLD
	cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cmi.position = Vector3(cxm, 1.7, -0.45)
	root.add_child(cmi)
	var spot := SpotLight3D.new()
	spot.spot_range = 9.0
	spot.spot_angle = 52.0
	spot.light_volumetric_fog_energy = 1.2
	spot.layers = LAYER_WORLD | LAYER_ACTORS
	spot.position = Vector3(cxm, 7.8, 0.3)
	spot.rotation = Vector3(deg_to_rad(-90.0), 0.0, 0.0)
	root.add_child(spot)
	var slots: Array = []
	for i in 4:
		var sm := StandardMaterial3D.new()
		sm.emission_enabled = true
		sm.albedo_color = Color(0.16, 0.13, 0.11)
		var smi := _ld_box(root, Vector3(1.0, 0.025, 0.16), Vector3(cxm + (float(i) - 1.5) * 2.1, 0.02, 0.62), sm)
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		slots.append({"mat": sm, "mi": smi})
	var font := UiTheme.heading_font()
	var count := Label3D.new()
	count.font_size = 72
	count.pixel_size = 0.007
	count.shaded = false
	count.outline_size = 8
	count.outline_modulate = Color(0.0, 0.0, 0.0, 0.9)
	count.layers = LAYER_WORLD
	count.position = Vector3(0.0, 3.85, -1.72)
	if font != null:
		count.font = font
	root.add_child(count)
	var sign_l := Label3D.new()
	sign_l.text = tr("LAUNCH ZONE")
	sign_l.font_size = 96
	sign_l.pixel_size = 0.008
	sign_l.shaded = false
	sign_l.modulate = Color(0.85, 0.66, 0.28, 0.85)
	sign_l.outline_size = 6
	sign_l.outline_modulate = Color(0.0, 0.0, 0.0, 0.8)
	sign_l.layers = LAYER_WORLD
	sign_l.position = Vector3(cxm - wm * 0.5 + 3.2, 4.3, -1.88)
	_paint_band(root, sign_l, font, Vector3(sign_l.position.x, sign_l.position.y, -2.095))
	if font != null:
		sign_l.font = font
	root.add_child(sign_l)
	return {"root": root, "mat": lamp_mat, "light": light, "pad": pad_mat, "curtain": curtain_mat, "spot": spot, "slots": slots, "count": count}

# ---------------------------------------------------------------- strzelnica FPP (range_door.gd)

var _range_doors := {}                    ## id węzła drzwi strzelnicy → {root, lamp, light, rows}

## Drzwi strzelnicy w tylnej ścianie magazynu: stalowe skrzydło z wizjerem i pochwytem, napis RANGE, czerwona lampa „w użyciu” (ktoś z drużyny
## jest w tunelu — `player.in_range`) i tablica rekordów drużyny na ścianie obok (najlepsze czasy z serwera, `board`).
func _sync_range_doors() -> void:
	for id in _range_doors.keys():
		if not is_instance_valid((_range_doors[id] as Dictionary)["root"]):
			_range_doors.erase(id)
	for n in get_tree().get_nodes_in_group("range_door"):
		if not (n is Node2D) or _geo_key == "":
			continue
		var d = _range_doors.get(n.get_instance_id())
		if d == null:
			d = _build_range_door(n as Node2D)
			_range_doors[n.get_instance_id()] = d
		var busy := false
		for p in get_tree().get_nodes_in_group("players"):
			if bool(p.get("in_range")):
				busy = true
				break
		var t := float(Time.get_ticks_msec()) * 0.001
		var k := (0.75 + 0.25 * sin(t * 5.0)) if busy else 0.0
		(d["lamp"] as StandardMaterial3D).emission_energy_multiplier = 0.02 + 3.0 * k
		(d["light"] as OmniLight3D).light_energy = 1.2 * k
		var lines := PackedStringArray()
		for ex in RangeSim.EXERCISES:                                     # każde ćwiczenie ma swoją część tablicy (range_door.rows)
			var b: Array = n.call("rows", ex)
			lines.append(RangeDoor.exercise_name(ex).to_upper())
			for i in BOARD_ROWS:
				# wiersze równej długości (czcionka o stałej szerokości): kolumny stoją równo także przy pustych wierszach
				if i < b.size():
					var e: Dictionary = b[i]
					lines.append("%d  %-3s %7s  %-9s" % [i + 1, String(e["who"]), "%.2f s" % float(e["t"]), Weapons.def(int(e["w"])).name])
				else:
					lines.append("%d  %-3s %7s  %-9s" % [i + 1, "—", "", ""])
		(d["rows"] as Label3D).text = "\n".join(lines)

const BOARD_ROWS := 3                     ## wierszy tablicy rekordów przy drzwiach strzelnicy na ćwiczenie

func _build_range_door(n: Node2D) -> Dictionary:
	var root := Node3D.new()
	root.name = "RangeDoor"
	_geo.add_child(root)
	var foot := Level3D.px_to_m(n.global_position)
	root.position = Vector3(foot.x, foot.y, 0.0)
	var steel := _hp_mat(Color(0.17, 0.16, 0.15), 0.6, 0.55)
	HubDoor3D.build(root, "range", LAYER_WORLD)                                         # ościeżnica, skrzydło z wizjerem i pochwytem
	var font := UiTheme.heading_font()
	var sign_l := Label3D.new()
	sign_l.text = tr("RANGE")
	sign_l.font_size = 72
	sign_l.pixel_size = 0.0065
	sign_l.shaded = true
	sign_l.modulate = Color(0.86, 0.8, 0.66)
	sign_l.layers = LAYER_WORLD
	sign_l.position = Vector3(0.0, 2.95, -1.76)
	_sign_plate(root, sign_l, font, Vector3(0.0, 2.95, -1.79))
	if font != null:
		sign_l.font = font
	root.add_child(sign_l)
	var lamp := StandardMaterial3D.new()
	lamp.emission_enabled = true
	lamp.albedo_color = Color(0.16, 0.03, 0.02)                    # zgaszona: ciemne szkło
	lamp.emission = Color(1.0, 0.12, 0.06)
	_ld_box(root, Vector3(0.16, 0.16, 0.12), Vector3(0.98, 2.35, -1.8), lamp)               # lampa „w użyciu”
	_ld_box(root, Vector3(0.34, 0.1, 0.22), Vector3(0.0, 3.45, -1.7), steel)                 # lampa w koszu nad drzwiami
	var bulb := OmniLight3D.new()
	bulb.light_color = Color(1.0, 0.8, 0.55)
	bulb.omni_range = 4.0
	bulb.light_energy = 1.6
	bulb.shadow_enabled = true
	bulb.light_volumetric_fog_energy = 0.8
	bulb.layers = LAYER_WORLD | LAYER_ACTORS
	bulb.position = Vector3(0.0, 3.3, -1.25)
	root.add_child(bulb)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.16, 0.08)
	light.omni_range = 3.0
	light.light_energy = 0.0
	light.layers = LAYER_WORLD | LAYER_ACTORS
	light.position = Vector3(0.98, 2.3, -1.4)
	root.add_child(light)
	# tablica rekordów: czarna płyta w drewnianej ramie, kreda (jak ściana wyników), lampka nad nią
	var bx := 2.3
	_ld_box(root, Vector3(2.15, 1.45, 0.06), Vector3(bx, 1.75, -1.86), _hp_mat(Color(0.25, 0.16, 0.09), 0.0, 0.8))
	_ld_box(root, Vector3(2.0, 1.3, 0.04), Vector3(bx, 1.75, -1.82), _hp_mat(Color(0.045, 0.05, 0.045), 0.0, 0.9))
	var title := Label3D.new()
	title.text = tr("RANGE · SQUAD")
	title.font_size = 48
	title.pixel_size = 0.0045
	title.modulate = Color(0.93, 0.82, 0.5)
	title.shaded = true
	title.layers = LAYER_WORLD
	title.position = Vector3(bx, 2.25, -1.795)
	if font != null:
		title.font = font
	root.add_child(title)
	var rows := Label3D.new()
	rows.font_size = 26
	rows.line_spacing = -7.0                                      # osiem wierszy mieści się na płycie (przy −4 ostatni leżał na ramie)
	rows.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	rows.pixel_size = 0.0045
	rows.modulate = Color(0.86, 0.87, 0.82)
	rows.shaded = true
	rows.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	rows.layers = LAYER_WORLD
	rows.position = Vector3(bx - 0.88, 2.12, -1.795)                # wyrównanie do lewej zaczyna tekst w punkcie węzła: lewy brzeg płyty
	var mono := UiTheme.mono_font()                               # stała szerokość: kolumny czasów równo pod sobą
	if mono != null:
		rows.font = mono
	root.add_child(rows)
	var bl := OmniLight3D.new()
	bl.light_color = Color(1.0, 0.85, 0.6)
	bl.omni_range = 2.6
	bl.light_energy = 0.9
	bl.layers = LAYER_WORLD
	bl.position = Vector3(bx, 2.75, -1.2)
	root.add_child(bl)
	return {"root": root, "lamp": lamp, "light": light, "rows": rows}

# ---------------------------------------------------------------- papier w świecie (hud.gd: _build_world_notes)

var _wnotes := {}                         ## id SubViewportu notatki → {quad}

## Odprawa i prognoza jako kartki w świecie: quad z teksturą z SubViewportu (grupa „world_note”) przypięty do tablicy odpraw albo do ściany nad radiostacją,
## oświetlony lampami sceny; chowa się, gdy ta sama treść jest pokazana w karcie HUD (gracz stoi blisko).
func _sync_world_notes() -> void:
	for vp in get_tree().get_nodes_in_group("world_note"):
		if not (vp is SubViewport) or _geo_key == "":
			continue
		var kind := String(vp.get_meta("kind", ""))
		var anchor: Node2D = null
		for n in get_tree().get_nodes_in_group("board" if kind == "brief" else "radio_set"):
			anchor = n as Node2D
			break
		var id: int = vp.get_instance_id()
		var d = _wnotes.get(id)
		if anchor == null:
			if d != null and is_instance_valid(d["quad"]):
				(d["quad"] as Node3D).visible = false
			continue
		if d == null or not is_instance_valid(d["quad"]):
			var q := MeshInstance3D.new()
			q.name = "WorldNote_" + kind
			q.mesh = QuadMesh.new()
			var mat := StandardMaterial3D.new()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_texture = (vp as SubViewport).get_texture()
			mat.roughness = 0.95
			mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.emission_enabled = true                       # kartka czytelna także poza światłem lampy (jak kreda na tablicy wyników)
			mat.emission_texture = (vp as SubViewport).get_texture()
			mat.emission_energy_multiplier = 0.32
			q.material_override = mat
			q.layers = LAYER_WORLD
			q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_geo.add_child(q)
			d = {"quad": q}
			_wnotes[id] = d
		var quad := d["quad"] as MeshInstance3D
		quad.visible = not bool(vp.get_meta("hide", false)) and (vp as SubViewport).size.x > 32
		if not quad.visible:
			continue
		var w := 2.3 if kind == "brief" else 2.3
		var sv := (vp as SubViewport).size
		(quad.mesh as QuadMesh).size = Vector2(w, w * float(sv.y) / float(maxi(1, sv.x)))
		var base := Level3D.px_to_m(anchor.global_position)
		if kind == "brief":
			var zf := _model_front(anchor, "board")
			quad.position = base + Vector3(0.0, 1.7, (-1.28 if is_nan(zf) else zf + 0.03))
			quad.rotation = Vector3(0.0, 0.0, deg_to_rad(-1.6))
		else:
			quad.position = base + Vector3(-0.4, 2.6, -1.71)      # przed kablami kanału (`_build_cables`) i w lewo od szyldu RADIO
			quad.rotation = Vector3(0.0, 0.0, deg_to_rad(1.2))

# ---------------------------------------------------------------- rekwizyty kryjówki (hub_prop.gd)

const HubWindow := preload("res://scripts/hub_window.gd")    ## okno radiostacji z pogodą za szybą
const HubWindowFx := preload("res://scripts/weather_fx.gd")  ## dev_flash (--shotflash) także dla okna radiostacji
const HUB_PROP_MODELS := {"generator": 1.0, "compressor": 1.0, "barrel": 1.0, "crate": 1.0, "mil_crate": 1.0, "scrap_pile": 1.0}   ## modele z art/items3d/ i ich skala względem piksela świata
const HUB_PROP_Z := -1.1                  ## głębia rekwizytów maszynowni (przy ścianie, za płaszczyzną gry)
var _hub_props3d := {}                    ## id węzła hub_prop.gd → {root, kind, ...}

## Rekwizyty z HUB_PROPS: modele maszynowni i magazynu, rury pod stropem, zamknięte drzwi D-7 (czerwony pas pod nimi błyska przy stukaniu)
## i okno radiostacji, w którym widać prognozowaną pogodę (clear / rain / storm / fog). Odtwarzane po przebudowie geometrii mapy.
func _sync_hub_props() -> void:
	for id in _hub_props3d.keys():
		if not is_instance_valid((_hub_props3d[id] as Dictionary)["root"]):
			_hub_props3d.erase(id)
	for n in get_tree().get_nodes_in_group("hub_props"):
		if not (n is Node2D) or _geo_key == "":
			continue
		var d = _hub_props3d.get(n.get_instance_id())
		if d == null:
			d = _build_hub_prop(n as Node2D)
			_hub_props3d[n.get_instance_id()] = d
		var t := float(Time.get_ticks_msec()) * 0.001
		match String(d["kind"]):
			"generator":
				var f := HubProp.generator_light(t, Weather.forecast == "storm")     # burza: lampa przy generatorze na chwilę siada
				(d["light"] as OmniLight3D).light_energy = 2.4 * f
			"d7":
				var k := float(n.get("knock_flash"))
				(d["mat"] as StandardMaterial3D).emission_energy_multiplier = 1.2 + 3.0 * k
				(d["light"] as OmniLight3D).light_energy = 0.5 + 1.6 * k
			"stove":
				(d["light"] as OmniLight3D).light_energy = 1.3 * HubProp.stove_light(t)
			"memento":
				(d["root"] as Node3D).visible = Tapes.set_complete(String(d["map"]), Profile.tapes)   # zestaw taśm K4: archiwum lokalnego gracza
			"recorder":
				var on := Tapes.all_complete(Profile.tapes)
				(d["root"] as Node3D).visible = on
				if on:
					var reels: Array = d["reels"]
					(reels[0] as Node3D).rotation.y = -t * 1.3                   # pełniejsza szpula oddaje taśmę wolniej
					(reels[1] as Node3D).rotation.y = -t * 1.8
					(d["vu"] as StandardMaterial3D).emission_energy_multiplier = 1.0 + 0.5 * absf(sin(t * 7.3) * sin(t * 2.9 + 0.4))
			"window":
				d["tw"] = float(d.get("tw", 0.0)) + get_process_delta_time()             # czas gry (nagrania Movie Maker: błyski w tempie obrazu)
				HubWindow.sync(d["mat"] as ShaderMaterial, d["light"] as OmniLight3D, Weather.forecast, float(d["tw"]), Settings.weather_fx_idx, HubWindowFx.dev_flash)

## Wyposażenie stanowisk warsztatu (grupa „station_props”, np. lathe_bench.gd): węzeł niesie `station_props` — listę
## [model z art/items3d/, przesunięcie x w pikselach świata, głębia z w m] — a widok stawia modele w skali 1 jednostka = 1 piksel świata,
## stopami na podłodze przy węźle, tak jak rekwizyty maszynowni. Budowane raz na węzeł (stanowisko się nie rusza).
var _station_props3d := {}                  ## id węzła → korzeń Node3D

func _sync_station_props() -> void:
	for id in _station_props3d.keys():
		if not is_instance_valid(_station_props3d[id]):
			_station_props3d.erase(id)
	for n in get_tree().get_nodes_in_group("station_props"):
		if not (n is Node2D) or _geo_key == "" or _station_props3d.has(n.get_instance_id()):
			continue
		var root := Node3D.new()
		root.name = "StationProps_" + String(n.name)
		_geo.add_child(root)
		var foot := Level3D.px_to_m((n as Node2D).global_position)
		root.position = Vector3(foot.x, foot.y, 0.0)
		for e in n.get("station_props"):
			var m := _item_model(String(e[0]))
			if m == null:
				continue
			m.scale = Vector3(PX, PX, PX)
			m.position = Vector3(float(e[1]) * PX, 0.0, float(e[2]))
			root.add_child(m)
		_station_props3d[n.get_instance_id()] = root
		if String(n.get("mode")) in STATE_MODES:
			_station_state[n.get_instance_id()] = StationState3D.new(String(n.get("mode")), root, n.get("station_props"), _item_model, n as Node2D)

## Stan stanowisk w świecie (WORKSHOP_IMMERSION_PLAN.md R4, station_state3d.gd): pudełka na prasie, przedmiot w tokarce, słoje w pracowni,
## broń w imadle, kartka na szafce — przebudowa tylko przy zmianie `Scrap` / `Profile`, obrót wałka co klatkę.
const STATE_MODES := ["press", "lathe", "lab", "bench", "service", "locker", "pyro"]      ## service — broń pracującego na stole (I1); pyro — przedmioty karty (PYRO_CLARITY_PLAN.md D6)
var _station_state := {}                    ## id węzła stanowiska → StationState3D

func _sync_station_state(delta: float) -> void:
	for id in _station_state.keys():
		var st = _station_state[id]
		if not is_instance_valid(st.root):
			_station_state.erase(id)
			continue
		st.sync(delta)

func _hp_mat(col: Color, metal := 0.4, rough := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	return m

func _build_hub_prop(n: Node2D) -> Dictionary:
	var kind := String(n.get("kind"))
	var args: Array = n.get("args")
	var root := Node3D.new()
	root.name = "HubProp_" + kind
	_geo.add_child(root)
	var foot := Level3D.px_to_m(n.global_position)
	root.position = Vector3(foot.x, foot.y, 0.0)
	var d := {"root": root, "kind": kind}
	if HUB_PROP_MODELS.has(kind):
		var m := _item_model(kind)
		if m != null:
			var sc := float(HUB_PROP_MODELS[kind])
			m.scale = Vector3(PX, PX, PX) * sc
			m.position = Vector3(0.0, 0.0, HUB_PROP_Z + (0.5 if kind == "crate" or kind == "barrel" or kind == "scrap_pile" else 0.0))
			root.add_child(m)
		if kind == "generator":
			var lamp := OmniLight3D.new()                      # lampa w klatce nad generatorem
			lamp.light_color = Color(1.0, 0.82, 0.3)
			lamp.omni_range = 7.0
			lamp.light_energy = 2.4
			lamp.light_volumetric_fog_energy = 1.2
			lamp.layers = LAYER_WORLD | LAYER_ACTORS
			lamp.position = Vector3(0.0, 3.3, -0.5)
			root.add_child(lamp)
			_ld_box(root, Vector3(0.3, 0.12, 0.3), Vector3(0.0, 3.45, -0.5), _hp_mat(Color(0.12, 0.12, 0.1)))
			d["light"] = lamp
	elif kind == "pipes":
		var c1 := int(args[0]) if not args.is_empty() else int(n.position.x / 16.0) + 10
		var span := float(c1 - int(n.position.x / 16.0)) * Level3D.T
		var rust := _hp_mat(Color(0.30, 0.17, 0.10), 0.5, 0.8)
		for yy in [4.7, 5.15]:
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.13
			cyl.bottom_radius = 0.13
			cyl.height = span
			var mi := MeshInstance3D.new()
			mi.mesh = cyl
			mi.material_override = rust
			mi.layers = LAYER_WORLD
			mi.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
			mi.position = Vector3(span * 0.5, yy, -2.0)
			root.add_child(mi)
			for k in range(1, int(span / 3.2)):
				_ld_box(root, Vector3(0.1, 0.36, 0.36), Vector3(float(k) * 3.2, yy, -2.0), _hp_mat(Color(0.14, 0.12, 0.10), 0.6, 0.6))
	elif kind == "d7":
		HubDoor3D.build(root, "d7", LAYER_WORLD)                                        # malowana blacha bez rdzy (minia = „wyważ”) zabita krzyżem z desek
		var pad := _item_model("padlock")
		if pad != null:
			pad.scale = Vector3(PX, PX, PX) * float(ITEM_SCALE.get("padlock", 0.4)) * 1.8
			pad.position = HubDoor3D.PADLOCK_AT                                             # na skobli przy zamku
			root.add_child(pad)
		var lab := Label3D.new()
		lab.text = "D-7"
		lab.font_size = 64
		lab.pixel_size = 0.007
		lab.modulate = Color(0.75, 0.74, 0.68)
		lab.shaded = true
		lab.position = Vector3(0.0, 3.25, -1.74)
		lab.layers = LAYER_WORLD
		root.add_child(lab)
		var red := StandardMaterial3D.new()
		red.emission_enabled = true
		red.albedo_color = Color(0.9, 0.12, 0.08)
		red.emission = Color(1.0, 0.12, 0.08)
		red.emission_energy_multiplier = 1.2
		_ld_box(root, Vector3(1.7, 0.05, 0.1), Vector3(0.0, 0.04, -1.62), red)                       # pas światła spod drzwi
		var lt := OmniLight3D.new()
		lt.light_color = Color(1.0, 0.14, 0.08)
		lt.omni_range = 4.5
		lt.light_energy = 0.5
		lt.layers = LAYER_WORLD | LAYER_ACTORS
		lt.position = Vector3(0.0, 0.25, -1.0)
		root.add_child(lt)
		d["mat"] = red
		d["light"] = lt
	elif kind == "window":
		var wparts := HubWindow.build(root, (float(args[0]) if not args.is_empty() else 3.0) * Level3D.T, _ld_box, _hp_mat, LAYER_WORLD, LAYER_WORLD | LAYER_ACTORS)
		d["mat"] = wparts[0]
		d["light"] = wparts[1]
	elif HubProp.FURNITURE.has(kind):
		_build_furniture(root, kind, args, d)
	elif kind == "hatch":
		_build_hatch(root, d)
	elif kind == "cables":
		_build_cables(root, n, args)
	elif kind == "memento":
		_build_memento(root, args, d)
	elif kind == "recorder":
		_build_recorder(root, args, d)
	return d

# ---------------------------------------------------------------- pamiątki zestawów taśm w kwaterach (DIG_LOOT_PLAN.md K4)

## Obrazki pamiątek (tools/gen_mementos.py) i sposób powieszenia: „frame” — odbitka w drewnianej ramce na sznurku i gwoździu,
## „tape” — kartka przyklejona taśmą, „pins” — kalka na czterech pinezkach.
const MEMENTO_ART := {
	"z1_m1": ["res://art/world3d/memento_patrol.png", "frame"],
	"z1_m2": ["res://art/world3d/memento_station.png", "tape"],
	"z1_m3": ["res://art/world3d/memento_sklad.png", "pins"],
}
const MEMENTO_W := 0.5                    ## szerokość obrazka [m] (4:3)
const MEMENTO_WALL := -1.93               ## głębia ściany kwater pod pamiątką [m]

## Pamiątka mapy na ścianie kwater: parametry [mapa, przesunięcie x w px, wysokość środka w m]. Widoczna tylko przy komplecie taśm mapy
## w archiwum lokalnego gracza (`_sync_hub_props`); budowana od razu, więc komplet zebrany na misji czeka w kryjówce bez przebudowy.
func _build_memento(root: Node3D, args: Array, d: Dictionary) -> void:
	var map_id := String(args[0]) if not args.is_empty() else ""
	root.position.x += (float(args[1]) if args.size() > 1 else 0.0) * PX
	var y := float(args[2]) if args.size() > 2 else 2.45
	d["map"] = map_id
	root.visible = false
	var art: Array = MEMENTO_ART.get(map_id, ["", "frame"])
	var w := MEMENTO_W
	var h := w * 0.75
	var hang := Node3D.new()                                  # lekko krzywo, jak powieszone ręką
	hang.position = Vector3(0.0, y, MEMENTO_WALL)
	hang.rotation.z = [-0.035, 0.02, -0.015][Tapes.SET_MAPS.find(map_id) % 3] if Tapes.SET_MAPS.has(map_id) else 0.0
	root.add_child(hang)
	var pm := StandardMaterial3D.new()
	var tex: Texture2D = load(String(art[0])) if String(art[0]) != "" and ResourceLoader.exists(String(art[0])) else null
	pm.albedo_texture = tex
	pm.roughness = 0.55 if art[1] == "frame" else 0.9
	pm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var qm := QuadMesh.new()
	qm.size = Vector2(w, h)
	var pic := MeshInstance3D.new()
	pic.mesh = qm
	pic.material_override = pm
	pic.layers = LAYER_WORLD
	pic.position = Vector3(0.0, 0.0, 0.035 if art[1] == "frame" else 0.012)
	hang.add_child(pic)
	match String(art[1]):
		"frame":
			var wood := _hp_mat(Color(0.20, 0.12, 0.07), 0.0, 0.6)
			var b := 0.035
			_ld_box(hang, Vector3(w + 2.0 * b, h + 2.0 * b, 0.012), Vector3(0.0, 0.0, 0.012), wood)              # plecy ramki
			for sy in [-1.0, 1.0]:
				_ld_box(hang, Vector3(w + 2.0 * b, b, 0.045), Vector3(0.0, sy * (h + b) * 0.5, 0.03), wood)
				_ld_box(hang, Vector3(b, h, 0.045), Vector3(sy * (w + b) * 0.5, 0.0, 0.03), wood)
			var cord := _hp_mat(Color(0.35, 0.3, 0.22), 0.0, 0.9)                                                 # sznurek do gwoździa
			var top := h * 0.5 + b
			for sx in [-1.0, 1.0]:
				var dx := w * 0.2
				var seg := _ld_box(hang, Vector3(0.006, 0.0, 0.006), Vector3(sx * dx * 0.5, top + 0.06, 0.008), cord)
				var ln := Vector2(dx, 0.12).length()
				(seg.mesh as BoxMesh).size = Vector3(0.006, ln, 0.006)
				seg.rotation.z = atan2(dx, 0.12) * sx
			_ld_cyl(hang, 0.008, 0.012, Vector3(0.0, top + 0.12, 0.006), _hp_mat(Color(0.25, 0.25, 0.25), 0.8, 0.4))
		"tape":
			var tm := _hp_mat(Color(0.78, 0.74, 0.58), 0.0, 0.5)
			for sx in [-1.0, 1.0]:
				var tp := _ld_box(hang, Vector3(0.09, 0.03, 0.002), Vector3(sx * (w * 0.5 - 0.02), h * 0.5 - 0.005, 0.014), tm)
				tp.rotation.z = -0.6 * sx
		"pins":
			var red := _hp_mat(Color(0.75, 0.08, 0.06), 0.1, 0.4)
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var pin := MeshInstance3D.new()
					var sm := SphereMesh.new()
					sm.radius = 0.012
					sm.height = 0.024
					pin.mesh = sm
					pin.material_override = red
					pin.layers = LAYER_WORLD
					pin.position = Vector3(sx * (w * 0.5 - 0.025), sy * (h * 0.5 - 0.025), 0.022)
					hang.add_child(pin)

## Magnetofon szpulowy na stole kwater za komplet wszystkich taśm: parametry [przesunięcie x w px, wysokość blatu w m, głębia z w m].
## Szpule kręcą się powoli, wskaźnik wysterowania drga (`_sync_hub_props`); bez dźwięku — taśmy słucha się w archiwum.
func _build_recorder(root: Node3D, args: Array, d: Dictionary) -> void:
	root.position.x += (float(args[0]) if not args.is_empty() else 0.0) * PX
	var y := float(args[1]) if args.size() > 1 else 0.78
	var z := float(args[2]) if args.size() > 2 else -0.95
	root.visible = false
	var rec := Node3D.new()
	rec.position = Vector3(0.0, y, z)
	rec.rotation.y = -0.12
	root.add_child(rec)
	var case_m := _hp_mat(Color(0.26, 0.29, 0.24), 0.25, 0.5)
	var deck := _hp_mat(Color(0.55, 0.56, 0.54), 0.7, 0.35)
	_ld_box(rec, Vector3(0.42, 0.12, 0.30), Vector3(0.0, 0.06, 0.0), case_m)
	_ld_box(rec, Vector3(0.40, 0.006, 0.28), Vector3(0.0, 0.123, 0.0), deck)                       # płyta z szpulami
	var spool := _hp_mat(Color(0.10, 0.07, 0.05), 0.1, 0.5)
	var flange := _hp_mat(Color(0.32, 0.33, 0.35), 0.6, 0.4)
	var reels: Array = []
	for sx in [-1.0, 1.0]:
		var reel := Node3D.new()
		reel.position = Vector3(sx * 0.1, 0.126, -0.03)
		rec.add_child(reel)
		_ld_cyl(reel, 0.062 if sx < 0.0 else 0.045, 0.012, Vector3(0.0, 0.008, 0.0), spool)        # nawinięta taśma (lewa pełniejsza)
		_ld_cyl(reel, 0.078, 0.003, Vector3(0.0, 0.016, 0.0), flange)
		_ld_cyl(reel, 0.016, 0.022, Vector3(0.0, 0.012, 0.0), deck)
		for k in 3:                                                                               # szprychy: widać obrót
			var sp := _ld_box(reel, Vector3(0.11, 0.004, 0.012), Vector3(0.0, 0.019, 0.0), _hp_mat(Color(0.12, 0.12, 0.13), 0.5, 0.5))
			sp.rotation.y = float(k) * PI / 3.0
		reels.append(reel)
	_ld_box(rec, Vector3(0.18, 0.004, 0.003), Vector3(0.0, 0.134, 0.035), spool)                   # taśma między szpulami przez głowicę
	_ld_box(rec, Vector3(0.05, 0.022, 0.025), Vector3(0.0, 0.137, 0.05), deck)                     # głowica
	var vu := StandardMaterial3D.new()                                                            # wskaźnik wysterowania (bursztyn)
	vu.albedo_color = Color(0.3, 0.2, 0.05)
	vu.emission_enabled = true
	vu.emission = Color(1.0, 0.62, 0.18)
	vu.emission_energy_multiplier = 1.2
	_ld_box(rec, Vector3(0.08, 0.04, 0.004), Vector3(0.1, 0.06, 0.151), vu)
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(0.4, 0.05, 0.03)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.1, 0.06)
	lamp.emission_energy_multiplier = 2.0
	_ld_box(rec, Vector3(0.012, 0.012, 0.004), Vector3(0.02, 0.07, 0.151), lamp)                   # lampka nagrywania / odtwarzania
	for k in 3:
		var kn := _ld_cyl(rec, 0.013, 0.014, Vector3(-0.15 + float(k) * 0.045, 0.055, 0.155), deck)
		kn.rotation.x = PI * 0.5
	d["reels"] = reels
	d["vu"] = vu

# ---------------------------------------------------------------- meble, właz i kable kryjówki (HUB_LAYOUT_PLAN.md E5)

const HUB_WALL_Z := -1.8                  ## głębia przy ścianie tylnej (meble, drabinka, kable)
const BUNK_UP := 1.15                     ## górna prycza: tyle nad dolną [m]

## Mebel z HUB_PROPS: model z art/items3d/ w skali przedmiotów (ITEM_SCALE), stopami na podłodze, na głębi z parametrów (domyślnie przy ścianie);
## „bunk” — dwie prycze jedna nad drugą na czterech stalowych słupkach, „stove” — piecyk z beczki z rurą do stropu i żarem (światło w d["light"]).
func _build_furniture(root: Node3D, kind: String, args: Array, d: Dictionary) -> void:
	var z := float(args[1]) if args.size() > 1 else -1.3
	var flip := bool(args[2]) if args.size() > 2 else false
	var steel := _hp_mat(Color(0.16, 0.17, 0.16), 0.7, 0.45)
	match kind:
		"bunk":
			var k := float(ITEM_SCALE.get("cot", 1.0))
			for y in [0.0, BUNK_UP]:
				var cot := _item_model("cot")
				if cot != null:
					cot.scale = Vector3(PX, PX, PX) * k
					cot.position = Vector3(0.0, y, z)
					root.add_child(cot)
			var hx := 15.5 * k * PX - 0.04                        # słupki w narożnikach pryczy (model: 31 × 13 × 16 px)
			var hz := 8.2 * k * PX - 0.04
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					_ld_box(root, Vector3(0.05, BUNK_UP + 0.95, 0.05), Vector3(sx * hx, (BUNK_UP + 0.95) * 0.5, z + sz * hz), steel)
				_ld_box(root, Vector3(0.04, 0.04, hz * 2.0), Vector3(sx * hx, BUNK_UP + 0.9, z), steel)     # poprzeczka u wezgłowia
		"stove":
			var st := _item_model("barrel_stove")
			if st != null:
				st.scale = Vector3(PX, PX, PX)
				st.position = Vector3(0.0, 0.0, z)
				root.add_child(st)
			var top := 10.55 * PX
			var pipe_y := 3.55                                   # rura w górę i kolanem w ścianę pod stropem kwater
			var soot := _hp_mat(Color(0.07, 0.065, 0.06), 0.6, 0.6)
			_ld_cyl(root, 0.07, pipe_y - top, Vector3(0.0, (top + pipe_y) * 0.5, z), soot)
			var back := _ld_cyl(root, 0.07, absf(HUB_WALL_Z - 0.1 - z), Vector3(0.0, pipe_y, (z + HUB_WALL_Z - 0.1) * 0.5), soot)
			back.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
			var ember := StandardMaterial3D.new()                 # żar w szczelinie drzwiczek
			ember.albedo_color = Color(0.2, 0.05, 0.0)
			ember.emission_enabled = true
			ember.emission = Color(1.0, 0.42, 0.1)
			ember.emission_energy_multiplier = 2.4
			_ld_box(root, Vector3(0.22, 0.05, 0.02), Vector3(0.0, 0.32, z + 3.66 * PX + 0.005), ember)
			var lt := OmniLight3D.new()
			lt.light_color = Color(1.0, 0.5, 0.2)
			lt.omni_range = 3.6
			lt.light_energy = 1.3
			lt.layers = LAYER_WORLD | LAYER_ACTORS
			lt.position = Vector3(0.0, 0.45, z + 0.6)
			root.add_child(lt)
			d["light"] = lt
		_:
			var m := _item_model(kind)
			if m != null:
				m.scale = Vector3(PX, PX, PX) * float(ITEM_SCALE.get(kind, 1.0))
				m.position = Vector3(0.0, 0.0, z)
				if flip:
					m.rotation.y = PI
				root.add_child(m)

## Pionowy walec w `parent`.
func _ld_cyl(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = maxf(h, 0.01)
	cm.radial_segments = 12
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.layers = LAYER_WORLD
	mi.position = pos
	parent.add_child(mi)
	return mi

## Zamknięty właz w stropie pionu (zapowiedź poziomu wyżej, GDD §16.0a): kołnierz i pokrywa z kołem pod stropem parteru, kłódka, czerwona lampka
## i drabinka na ścianie tylnej zaczynająca się poza zasięgiem (2,4 m) — widać, że tam jest wyjście, ale nie dziś. Bez kolizji i interakcji.
func _build_hatch(root: Node3D, d: Dictionary) -> void:
	var ceil_y := 4.0 * Level3D.T                               # strop parteru: 4 kafle światła nad podłogą
	var z := -1.25
	var steel := _hp_mat(Color(0.2, 0.21, 0.19), 0.75, 0.45)
	var dark := _hp_mat(Color(0.1, 0.1, 0.095), 0.7, 0.5)
	_ld_box(root, Vector3(1.6, 0.22, 1.2), Vector3(0.0, ceil_y - 0.11, z), dark)               # kołnierz w stropie
	_ld_box(root, Vector3(1.4, 0.08, 1.0), Vector3(0.0, ceil_y - 0.26, z), steel)              # pokrywa
	for sx in [-0.55, 0.55]:
		_ld_box(root, Vector3(0.1, 0.06, 0.95), Vector3(sx, ceil_y - 0.32, z), dark)            # żebra pokrywy
	var tm := TorusMesh.new()                                    # koło zamka
	tm.inner_radius = 0.2
	tm.outer_radius = 0.25
	var wheel := MeshInstance3D.new()
	wheel.mesh = tm
	wheel.material_override = _hp_mat(Color(0.45, 0.08, 0.05), 0.5, 0.55)
	wheel.layers = LAYER_WORLD
	wheel.position = Vector3(0.0, ceil_y - 0.36, z)
	root.add_child(wheel)
	var pad := _item_model("padlock")
	if pad != null:
		pad.scale = Vector3(PX, PX, PX) * float(ITEM_SCALE.get("padlock", 0.4)) * 1.6
		pad.position = Vector3(0.62, ceil_y - 0.62, z + 0.4)
		root.add_child(pad)
	var red := StandardMaterial3D.new()                         # lampka „zamknięte”
	red.albedo_color = Color(0.5, 0.05, 0.03)
	red.emission_enabled = true
	red.emission = Color(1.0, 0.1, 0.05)
	red.emission_energy_multiplier = 3.0
	_ld_box(root, Vector3(0.1, 0.1, 0.1), Vector3(-0.85, ceil_y - 0.12, HUB_WALL_Z + 0.06), red)
	var rl := OmniLight3D.new()
	rl.light_color = Color(1.0, 0.12, 0.06)
	rl.omni_range = 1.8
	rl.light_energy = 0.6
	rl.layers = LAYER_WORLD
	rl.position = Vector3(-0.85, ceil_y - 0.3, HUB_WALL_Z + 0.3)
	root.add_child(rl)
	var y0 := 2.4                                               # drabinka na ścianie od 2,4 m do włazu
	for sx in [-0.24, 0.24]:
		_ld_box(root, Vector3(0.05, ceil_y - y0, 0.05), Vector3(sx, (y0 + ceil_y) * 0.5, HUB_WALL_Z + 0.12), steel)
	var y := y0 + 0.15
	while y < ceil_y - 0.2:
		_ld_box(root, Vector3(0.48, 0.035, 0.035), Vector3(0.0, y, HUB_WALL_Z + 0.12), steel)
		y += 0.3
	d["light"] = rl

## Kanał kablowy do anteny: koryto pod stropem parteru od włazu do radiostacji (`args[0]` — jej kolumna), trzy przewody w korycie, wieszaki
## co 2,6 m; przy włazie przewody wchodzą w strop, przy radiostacji schodzą po ścianie za stół.
func _build_cables(root: Node3D, n: Node2D, args: Array) -> void:
	var c0 := int(n.position.x / 16.0)
	var c1 := int(args[0]) if not args.is_empty() else c0 + 10
	var span := float(c1 - c0) * Level3D.T
	var ceil_y := 4.0 * Level3D.T
	var y := ceil_y - 0.4
	var z := HUB_WALL_Z + 0.25
	var tray := _hp_mat(Color(0.24, 0.25, 0.23), 0.7, 0.5)
	var rubber := _hp_mat(Color(0.03, 0.03, 0.03), 0.0, 0.7)
	var x0 := 1.1                                               # koryto zaczyna się obok kołnierza włazu
	var run_l := span - x0
	_ld_box(root, Vector3(run_l + 0.3, 0.03, 0.34), Vector3(x0 + run_l * 0.5, y - 0.06, z), tray)
	_ld_box(root, Vector3(run_l + 0.3, 0.1, 0.02), Vector3(x0 + run_l * 0.5, y - 0.02, z + 0.16), tray)
	var k := x0
	while k <= span + 0.01:
		_ld_box(root, Vector3(0.03, 0.4, 0.03), Vector3(k, y + 0.14, z), tray)
		k += 2.6
	for i in 3:
		var cz := z - 0.1 + float(i) * 0.1
		var run := _ld_cyl(root, 0.025, run_l, Vector3(x0 + run_l * 0.5, y, cz), rubber)
		run.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
		_ld_cyl(root, 0.025, ceil_y - y, Vector3(x0 - 0.1 + float(i) * 0.05, (y + ceil_y) * 0.5, cz), rubber)                    # w strop obok włazu
		_ld_cyl(root, 0.025, y - 1.1, Vector3(span + 0.05 + float(i) * 0.05, (y + 1.1) * 0.5, HUB_WALL_Z + 0.04), rubber)       # w dół za radiostację


# ---------------------------------------------------------------- tabliczki i uśpione stanowiska kryjówki

## Kafle ściany tła bez dekali (HUB_LAYOUT_PLAN.md E5): prostokąty `NO_DECALS` z danych mapy (właz z drabinką, tablica wyników) i pas za każdą
## tabliczką z `SIGNS` (grafiti tuż obok napisu „PIWNICA” czytało się jak część tabliczki).
func _decal_skip() -> Dictionary:
	var out := {}
	if _level == null:
		return out
	var rects: Array = _level.get("no_decals") if _level.get("no_decals") != null else []
	for rc in rects:
		for c in range(int(rc[0]), int(rc[1]) + 1):
			for r in range(int(rc[2]), int(rc[3]) + 1):
				out[Vector2i(c, r)] = true
	var signs: Array = _level.get("signs") if _level.get("signs") != null else []
	var font := UiTheme.heading_font()
	for sg in signs:
		var w := HubSigns.plate_w_any(font, String(sg[2]), String(sg[3]) != "")    # najszerszy język: ten sam rozkład dekali w każdym
		var x := HubSigns.x_m(int(sg[0]))
		var r := int(sg[1]) - int(ceil(HubSigns.UP_M / Level3D.T))           # wiersz tabliczki
		for c in range(int(floor((x - w * 0.5) / Level3D.T)) - 1, int(floor((x + w * 0.5) / Level3D.T)) + 2):
			for rr in [r - 1, r, r + 1]:
				out[Vector2i(c, rr)] = true
	return out

## Światła lampy stanowiska w barwie pomieszczenia (`ROOMS`, level.gd `room_tint`); energia z budowy zostaje w meta „e0” (uśpienie ją gasi).
func _tint_lamp(root: Node3D, col: Color) -> void:
	for ch in root.get_children():
		if ch is Light3D:
			(ch as Light3D).light_color = col
			ch.set_meta("e0", (ch as Light3D).light_energy)

## Tabliczki z `SIGNS` mapy (HUB_LAYOUT_PLAN.md E4): ciemna płyta na ścianie tylnej z napisem farbą (tekst przez tr(), wymiary z hub_signs.gd),
## przy pionie z żółtą strzałką w dół albo w górę. Tabliczka stanowiska wie, nad którym stoi (do 2 kafli od kolumny, ten sam pokład).
## Budowane razem z geometrią mapy; po zmianie języka przebudowa przy następnej zmianie mapy.
func _sync_hub_signs() -> void:
	var defs: Array = _level.get("signs") if _level != null and _level.get("signs") != null else []
	if defs.is_empty() or _geo_key == "":
		_hub_signs.clear()
		return
	if _hub_signs.size() == defs.size() and is_instance_valid(_hub_signs[0][0]):
		return
	_hub_signs.clear()
	var font := UiTheme.heading_font()
	var plate_mat := _hp_mat(Color(0.07, 0.075, 0.07), 0.3, 0.75)
	var rim_mat := _hp_mat(Color(0.2, 0.19, 0.17), 0.7, 0.5)
	var arrow_mat := _hp_mat(SIGN_ARROW, 0.0, 0.8)
	for sg in defs:
		var col := int(sg[0])
		var fr := int(sg[1])
		var txt := tr(String(sg[2]))
		var arrow := String(sg[3])
		var w := HubSigns.plate_w(font, txt, arrow != "")
		var root := Node3D.new()
		root.name = "HubSign"
		_geo.add_child(root)
		root.position = Vector3(HubSigns.x_m(col), -float(fr) * Level3D.T + HubSigns.UP_M, HubSigns.Z)
		var h := 0.46
		_ld_box(root, Vector3(w + 0.06, h + 0.06, 0.03), Vector3(0.0, 0.0, -0.02), rim_mat)
		_ld_box(root, Vector3(w, h, 0.03), Vector3.ZERO, plate_mat)
		var lab := Label3D.new()
		lab.text = txt
		lab.font_size = HubSigns.FONT_SIZE
		lab.pixel_size = HubSigns.PIXEL
		lab.shaded = true
		lab.modulate = SIGN_PAINT
		lab.layers = LAYER_WORLD
		lab.position = Vector3((HubSigns.ARROW_M + HubSigns.PAD_M) * 0.5 if arrow != "" else 0.0, 0.0, 0.02)
		if font != null:
			lab.font = font
		root.add_child(lab)
		if arrow != "":
			# strzałka z trzech pasów farby: trzon i dwa ramiona grotu, w dół albo w górę
			var ax := -w * 0.5 + HubSigns.PAD_M + HubSigns.ARROW_M * 0.5
			var dir := -1.0 if arrow == "down" else 1.0
			var a := HubSigns.ARROW_M
			_ld_box(root, Vector3(0.07, a * 0.8, 0.01), Vector3(ax, 0.0, 0.02), arrow_mat)
			for side in [-1.0, 1.0]:
				# ramię od grotu (koniec trzonu) w tył i na bok: „V” przy grocie
				var arm_l := a * 0.5
				var tip := dir * a * 0.4
				var ang := deg_to_rad(40.0)
				var arm := _ld_box(root, Vector3(0.07, arm_l, 0.01),
					Vector3(ax + side * sin(ang) * arm_l * 0.5, tip - dir * cos(ang) * arm_l * 0.5, 0.021), arrow_mat)
				arm.rotation.z = side * dir * ang
		_hub_signs.append([root, lab, null, col, fr])

## Uśpione stanowiska (`dormant()`: konserwacja bez zużycia broni, pracownia bez próbek, tokarka bez schematu): lampa zgaszona, meble pod
## plandeką, tabliczka przygaszona. Gdy stanowisko się budzi (pierwsza próbka, schemat, włączone zużycie), wszystko wraca od razu.
func _sync_dormant() -> void:
	for g in ["service_bench", "lab_bench", "lathe_bench"]:
		for n in get_tree().get_nodes_in_group(g):
			if not (n is Node2D) or not n.has_method("dormant"):
				continue
			var d: bool = n.dormant()
			var wl = _ws_lamps.get(n.get_instance_id())
			if wl != null and is_instance_valid(wl):
				for ch in (wl as Node3D).get_children():
					if ch is Light3D and ch.has_meta("e0"):
						# przygaszenie przy zbliżeniu (`_station_overhead`) dotyczy reflektora oglądanego stanowiska — nie wracać do pełnej mocy
						var near := _sp_over if ch is SpotLight3D and n.get_instance_id() == _sp_over_id else 1.0
						(ch as Light3D).light_energy = 0.0 if d else float(ch.get_meta("e0")) * near
			var tp = _tarps.get(n.get_instance_id())
			if d and (tp == null or not is_instance_valid(tp)) and _geo_key != "":
				tp = _build_tarp(n as Node2D)
				_tarps[n.get_instance_id()] = tp
			if tp != null and is_instance_valid(tp):
				(tp as Node3D).visible = d
	for hs in _hub_signs:
		var st = hs[2]
		if st == null or not is_instance_valid(st):
			st = _sign_station(int(hs[3]), int(hs[4]))
			hs[2] = st
		if st != null and is_instance_valid(st) and is_instance_valid(hs[1]):
			(hs[1] as Label3D).modulate = DORMANT_SIGN if st.dormant() else SIGN_PAINT

## Stanowisko pod tabliczką: do 2,5 kafla od jej kolumny, znacznik na pokładzie tabliczki (wiersz nad podłogą albo sama podłoga).
## Szukane leniwie — węzły stanowisk mogą dołączyć do grup dopiero po zbudowaniu geometrii.
func _sign_station(col: int, fr: int) -> Node2D:
	for g in ["service_bench", "lab_bench", "lathe_bench"]:
		for n in get_tree().get_nodes_in_group(g):
			if not (n is Node2D) or not n.has_method("dormant"):
				continue
			var p := (n as Node2D).global_position
			if absf(p.x / 16.0 - (float(col) + 0.5)) <= 2.5 and absf(p.y / 16.0 - float(fr)) <= 2.0:
				return n
	return null

const TARP_H := Tarp3D.H                    ## m — wierzch plandeki nad niskimi meblami (stałe plandek w `tarp3d.gd`)
const TARP_WRINKLE := Tarp3D.WRINKLE        ## m — zagięcia brezentu na wierzchu (`test_proportions.gd`)

## Wierzch plandeki w punkcie x (m względem węzła stanowiska), `Tarp3D.top`.
static func tarp_top(spans: Array, x: float) -> float:
	return Tarp3D.top(spans, x)

## Obrys mebli stanowiska pod plandeką: [x0, x1, wysokość, z tyłu, z przodu] w m względem węzła, z brył modeli `station_props` (model bez
## pliku — 22 px szerokości, wysokość TARP_H − CLEAR i ±0,3 m w głąb).
func _tarp_spans(props: Array) -> Array:
	var out := []
	for pr in props:
		var cx := float(pr[1]) * PX
		var span := [cx - 11.0 * PX, cx + 11.0 * PX, TARP_H - Tarp3D.CLEAR, float(pr[2]) - 0.3, float(pr[2]) + 0.3]
		var ps := _item_scene(String(pr[0]))
		if ps != null:
			var m := ps.instantiate() as Node3D
			var box := AABB()
			var first := true
			for mn in m.find_children("*", "MeshInstance3D", true, false):
				var mi := mn as MeshInstance3D
				if mi.mesh == null:
					continue
				var ab: AABB = _local_xf(mi, m) * mi.mesh.get_aabb()
				box = ab if first else box.merge(ab)
				first = false
			m.free()
			if not first:
				span = [cx + box.position.x * PX, cx + box.end.x * PX, box.end.y * PX, float(pr[2]) + box.position.z * PX, float(pr[2]) + box.end.z * PX]
		out.append(span)
	return out

## Plandeka na meblach uśpionego stanowiska (`tarp3d.gd`): brezent narzucony na zakres `station_props` z zapasem, wierzch za obrysem mebli,
## fałdy, poszarpany dół i wiązania; bez cienia brezentu (rzuca go bryła pod nim). Wzór z miejsca stanowiska, siatki z pamięci.
func _build_tarp(n: Node2D) -> Node3D:
	var props: Array = n.get("station_props") if n.get("station_props") != null else []
	var spans := _tarp_spans(props)
	var bx := Tarp3D.box(spans, props)
	var root := Tarp3D.node(spans, bx, Tarp3D.seed_of(n.global_position), LAYER_WORLD)
	_geo.add_child(root)
	root.position = Level3D.px_to_m(n.global_position)
	return root

# ---------------------------------------------------------------- radiostacja i zamurowane przejścia

## Obiekty rysowane w 2D kodem (`_draw`), bez sprite'a przedmiotu: radiostacja kryjówki dostaje model, a zamurowane przejście — bryłę z cegły
## (materiał PBR ściany). Wersje 2D zostają dla logiki, są przezroczyste; rozbita ściana znika razem ze swoim węzłem.
func _sync_drawn() -> void:
	for n in get_tree().get_nodes_in_group("radio_set"):
		if _drawn.has(n.get_instance_id()) or not (n is Node2D):
			continue
		var m := _item_model("radio_set")
		if m == null:
			continue
		m.scale = Vector3(PX, PX, PX) * float(ITEM_SCALE["radio_set"])
		m.position = Level3D.px_to_m((n as Node2D).global_position) + Vector3(0.0, 0.0, -1.2)
		_world.add_child(m)
		(n as CanvasItem).modulate = Color(1, 1, 1, 0)
		_drawn[n.get_instance_id()] = [n, m]
	# warsztat w kryjówce: lampa wisząca nad ławą i ścianą z narzędziami (jak nad stojakami; odtwarzana po przebudowie geometrii mapy)
	for n in get_tree().get_nodes_in_group("workshop") + get_tree().get_nodes_in_group("service_bench") + get_tree().get_nodes_in_group("press_bench") + get_tree().get_nodes_in_group("pyro_bench") + get_tree().get_nodes_in_group("lab_bench") + get_tree().get_nodes_in_group("lathe_bench") + get_tree().get_nodes_in_group("locker_station"):     # ława, konserwacja, prasa, pirotechnika, pracownia, tokarka, szafki
		if not (n is Node2D) or _geo_key == "":
			continue
		var wl = _ws_lamps.get(n.get_instance_id())
		if wl == null or not is_instance_valid(wl):
			wl = _add_rack_lamp(n as Node2D, WS_LAMP_PX, WS_LAMP_Z, 9.0, 46.0)
			_ws_lamps[n.get_instance_id()] = wl
			if wl != null and _level != null and _level.has_method("room_tint"):
				_tint_lamp(wl, _level.room_tint((n as Node2D).global_position, Color(1.0, 0.76, 0.46)))
	_sync_hub_signs()
	_sync_dormant()
	for n in get_tree().get_nodes_in_group("exit_flares"):     # flara wyjścia: tuba wbita w ziemię jako model, płomień i iskry zostają w 2D
		if _drawn.has(n.get_instance_id()) or not (n is Node2D):
			continue
		var fm := _item_model("flare_stuck")
		if fm == null:
			continue
		fm.scale = Vector3(PX, PX, PX) * 0.85
		fm.position = Level3D.px_to_m((n as Node2D).global_position) + Vector3(0.0, -0.03, 0.05)
		_world.add_child(fm)
		_drawn[n.get_instance_id()] = [n, fm, "flare"]
	for n in get_tree().get_nodes_in_group("breakables"):
		if _drawn.has(n.get_instance_id()) or not (n is Node2D) or n.get("rows") == null:
			continue
		if String(n.get("mat_id")).begins_with("door_") or n.has_meta("door"):
			(n as CanvasItem).modulate = Color(1, 1, 1, 0)
			continue                                              # drzwi budynku i barykada w nich (W4): skrzydło, deski i duch w `_sync_doors`
		var h := float(n.get("rows")) * Level3D.T
		var mat_id := String(n.get("mat_id"))
		var thin := mat_id in ["planks", "grate"]                  # deski i kratka: konstrukcja w poprzek korytarza na przezroczystej bryle (B2)
		var bm := BoxMesh.new()
		var core_back := RUBBLE_CORE_BACK if mat_id == "rubble" else 0.0      # gruz: bryła cofnięta, kupa leży przed nią
		bm.size = Vector3(Level3D.T, h, Level3D.DEPTH_BACK + 0.5 - core_back)
		var mi := MeshInstance3D.new()
		mi.mesh = bm                                              # gruz: `_rubble_heap` podmienia bryłę na płytę zawału z symulacji
		mi.material_override = _barrier_mat(mat_id)
		mi.layers = LAYER_WORLD
		mi.position = Level3D.px_to_m((n as Node2D).global_position) + Vector3(0.0, h * 0.5, (0.5 - Level3D.DEPTH_BACK) * 0.5 - core_back * 0.5)
		if thin or mat_id == "brick":                              # przegroda zamyka korytarz: od ściany tła do przodu brył, jak sąsiednie kafle (B2)
			bm.size.z = Level3D.DEPTH_BACK + Level3D.DEPTH_FRONT
			mi.position.z = (Level3D.DEPTH_FRONT - Level3D.DEPTH_BACK) * 0.5
		if thin:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(mi)
		if mat_id == "planks":
			_barricade(mi, h, n as Node2D)
		elif mat_id == "grate":
			_grate(mi, h)
		elif mat_id == "rubble":
			_rubble_heap(mi, h, bm.size.z * 0.5 + core_back, _cave_seed(mi.position.x), _cave_set((n as Node2D).global_position, int(n.get("rows"))),
				_cave_variant(n as Node2D))
		var dmg := _damage_overlay(n, mi, Level3D.T, h)
		_overlay_parts(mi, not thin)
		if mi.scale.x < 0.0:
			(mi.material_overlay as ShaderMaterial).set_shader_parameter("flip", -1.0)      # zawał w odbiciu: maska uszkodzeń dalej w układzie przegrody
		(n as CanvasItem).modulate = Color(1, 1, 1, 0)
		_warm_destruction(String(n.get("mat_id")))                # bryły, gruz i ich potoki GPU razem z mapą (pod planszą), nie przy pierwszym rozbiciu
		_clear_rubble_near(mi.position.x, Level3D.T)
		for old in _geo.get_children():                           # ściana odbudowana po restarcie misji: gruz po poprzedniej znika
			if String(old.name).begins_with("Rubble") and not old is MultiMeshInstance3D and absf((old as Node3D).position.x - mi.position.x) < 0.6 and absf((old as Node3D).position.y - (mi.position.y - h * 0.5)) < 0.6:
				old.queue_free()
		var kind := "wall" if mat_id == "brick" else ("cave" if mat_id == "rubble" else "barrier")   # gruz zawału: bez ceglanego gruzu po odkopaniu, własne resztki (B0)
		_drawn[n.get_instance_id()] = [n, mi, kind, String(_level.get("map_id")), h, dmg]
	for n in get_tree().get_nodes_in_group("supports"):        # stempel nad strefą zawału (D3): belka z podciągiem; złamana — kikut i belka na ziemi
		if _drawn.has(n.get_instance_id()) or not (n is Node2D):
			continue
		var away := -1.0                                          # belka pada w stronę wolnego przejścia, nie w strefę gruzu
		var reach := 0.0                                          # m do osi strefy zawału: podciąg sięga nad nią
		var zone: Vector2 = _level.call("wall_pos", String(n.get("wall_name"))) if _level != null and _level.has_method("wall_pos") else Vector2.INF
		if zone != Vector2.INF:                                   # strefa `^` jest otwarta do zawału — położenie z danych mapy, nie z węzła
			var zx := zone.x + ((n as Node2D).global_position.x - (n as Node2D).position.x)   # stopy strefy w układzie poziomu → świat
			away = -1.0 if zx > (n as Node2D).global_position.x else 1.0
			reach = absf(zx - (n as Node2D).global_position.x) * Level3D.T / 16.0
		var sm := _support_model(float(n.get("rows")) * Level3D.T, away, reach)
		sm.position = Level3D.px_to_m((n as Node2D).global_position) + Vector3(0.0, 0.0, SUPPORT_Z)
		_world.add_child(sm)
		(n as CanvasItem).modulate = Color(1, 1, 1, 0)
		_warm_destruction("rubble")                               # bryły gruzu z mapą, nie przy pierwszym zawale
		_drawn[n.get_instance_id()] = [n, sm, "support"]
	for id in _drawn:
		var dw: Array = _drawn[id]
		if dw.size() > 5 and is_instance_valid(dw[0]):
			_stamp_damage(dw[0], dw[5])
			if String(dw[0].get("mat_id")) == "planks":
				_sync_barricade(dw[0], dw[1], float(dw[4]))
			elif String(dw[0].get("mat_id")) == "grate":
				_sync_grate(dw[0], dw[1], float(dw[4]))
		elif dw.size() > 2 and String(dw[2]) == "support" and is_instance_valid(dw[0]) and is_instance_valid(dw[1]):
			var up := bool(dw[0].get("intact"))
			var sn := dw[1] as Node3D
			if (sn.get_node("Beam") as Node3D).visible != up:
				(sn.get_node("Beam") as Node3D).visible = up
				(sn.get_node("Stub") as Node3D).visible = not up
				(sn.get_node("Fallen") as Node3D).visible = not up
				(sn.get_node("CapFallen") as Node3D).visible = not up
	for id in _drawn.keys():
		var pr: Array = _drawn[id]
		if not is_instance_valid(pr[0]) or (pr[0] as Node).is_queued_for_deletion():
			if is_instance_valid(pr[1]):
				# rozbite zamurowane przejście (ta sama mapa): na podłodze zostaje gruz, a przy stropie wyszczerbione resztki muru
				if pr.size() > 3 and String(pr[2]) == "wall" and String(pr[3]) == String(_level.get("map_id")):
					_spawn_rubble((pr[1] as Node3D).position - Vector3(0.0, float(pr[4]) * 0.5, 0.0), float(pr[4]))
				elif pr.size() > 3 and String(pr[2]) == "barrier" and (pr[1] as Node).has_meta("bands") and String(pr[3]) == String(_level.get("map_id")):
					_spawn_board_remains(pr[1] as MeshInstance3D, float(pr[4]))     # rozbita barykada: słupki i wiszące deski zostają (B2)
				elif pr.size() > 3 and String(pr[2]) == "barrier" and (pr[1] as Node).has_meta("grate_size") and String(pr[3]) == String(_level.get("map_id")):
					_spawn_grate_remains(pr[1] as MeshInstance3D, float(pr[4]), pr[0] if is_instance_valid(pr[0]) else null)   # rama w otworze, skrzydło na podłodze (B2)
				elif pr.size() > 3 and String(pr[2]) == "cave" and String(pr[3]) == String(_level.get("map_id")):
					var cp := (pr[1] as Node3D).position
					_spawn_cave_remains(Vector3(cp.x, cp.y - float(pr[4]) * 0.5, 0.0), float(pr[4]), _cave_seed(cp.x),
						String((pr[1] as Node).get_meta("cave_set", "concrete")), int((pr[1] as Node).get_meta("cave_variant", 0)))
				(pr[1] as Node).queue_free()
			_drawn.erase(id)
		elif is_instance_valid(pr[1]):
			(pr[1] as Node3D).visible = (pr[0] as CanvasItem).is_visible_in_tree() and (pr.size() < 3 or String(pr[2]) != "flare" or pr[0].get("_active") == true)
			if pr.size() > 2 and String(pr[2]) == "flare":        # flara jest przenoszona na miejsce wyjścia dopiero przy otwarciu ewakuacji
				(pr[1] as Node3D).position = Level3D.px_to_m((pr[0] as Node2D).global_position) + Vector3(0.0, -0.03, 0.05)

# ---------------------------------------------------------------- drzwi budynków (DESTRUCTION_CONTENT_PLAN.md W1)

var _doors3d := {}                          ## nazwa przegrody drzwi → {"root": skrzydło (`Building3D.door_leaf`), "hint": duch albo null, "closed"}

## Kolumna wejścia → materiał drzwi tej mapy (`level.door_defs`) dla ościeżnic w `Building3D.build`.
func _door_cols() -> Dictionary:
	var out := {}
	if _level != null and _level.has_method("door_defs"):
		for d: Dictionary in _level.door_defs():
			out[int(d["col"])] = String(d["mat"])
	return out

## Drzwi budynków: skrzydło zamknięte, póki stoi przegroda `door_*` (level.gd `Door1…`), po wyważeniu — resztki; duch narzędzia
## (`door_hint3d.gd`) tylko przy zamkniętych i rozpływa się przy wyważeniu. Węzły w `_geo` — przebudowa świata je zabiera, budujemy od nowa.
func _sync_doors() -> void:
	if _level == null or not _level.has_method("door_defs"):
		return
	for d: Dictionary in _level.door_defs():
		var nm := String(d["name"])
		var node: Node = _level.get_node_or_null(nm)
		var stands := node != null and not node.is_queued_for_deletion() and float(node.get("hp")) > 0.0
		var closed := stands and String(node.get("mat_id")).begins_with("door_")
		var nailed := stands and not closed                    # wyważone i zabite deskami (W4, `level.door_planks`)
		var how: Array = [] if closed else (_level.get("break_how") as Dictionary).get(nm, [])      # czym i w którą stronę wyważone (W3)
		var e: Dictionary = _doors3d.get(nm, {})
		if not e.is_empty() and is_instance_valid(e["root"]) and not closed and str(how) != String(e.get("how", "[]")):
			(e["root"] as Node).queue_free()                    # przyszła przyczyna rozbicia: wyważone skrzydło wg niej (podważone, wybite, wysadzone)
			e["root"] = null
		if e.is_empty() or e["root"] == null or not is_instance_valid(e["root"]) or String(e.get("map", "")) != String(_level.get("map_id")):
			var at := Building3D.door_at(int(d["col"]), int(d["rb"]))
			if at.is_empty():
				continue
			var root := Building3D.door_leaf(String(d["mat"]), at, String(how[0]) if how.size() >= 2 else "", int(how[1]) if how.size() >= 2 else 0)
			root.name = "Door_%s" % nm
			if (_level.get("vault_loot") as Dictionary).has(int(d["col"])):
				_vault_marks(root, at, String((_level.get("vault_sign") as Dictionary).get(int(d["col"]), "")), int(d["col"]))
			_geo.add_child(root)
			_warm_destruction("door_" + String(d["mat"]))       # drzazgi i gruz wyważenia pod planszą, nie przy pierwszym ciosie (W3, --hitchtest --hitchdoor)
			var hint0: Variant = e.get("hint") if not e.is_empty() and String(e.get("map", "")) == String(_level.get("map_id")) else null   # duch zostaje przy przebudowie skrzydła
			var boards0: Variant = e.get("boards") if not e.is_empty() and String(e.get("map", "")) == String(_level.get("map_id")) else null   # deski barykady (W4) też
			e = {"root": root, "hint": hint0, "closed": not closed, "at": at, "mat": String(d["mat"]), "map": String(_level.get("map_id")), "bands": -1, "how": str(how),
				"boards": boards0, "pbands": -1}
			_doors3d[nm] = e
		if closed and String(e["mat"]) == "wood":
			_sync_door_bands(node as Node2D, e, (e["root"] as Node3D).get_node("Closed"), "bands")
		_sync_door_boards(node as Node2D if nailed else null, e)
		if closed == bool(e["closed"]):
			continue
		e["closed"] = closed
		var root3: Node3D = e["root"]
		(root3.get_node("Closed") as Node3D).visible = closed
		(root3.get_node("Broken") as Node3D).visible = not closed
		var h: Variant = e["hint"]
		if closed:
			if h == null or not is_instance_valid(h):
				var hn := Building3D.door_hint(String(e["mat"]), e["at"])
				if hn != null:
					_geo.add_child(hn)
				e["hint"] = hn
		elif h != null and is_instance_valid(h):
			(h as Node).call("dissolve")
			e["hint"] = null

## Środek napisu na tylnej ścianie (x) obok słupów budynku (`Shell3D.bld_col_spans`): słup na środku bunkra łączności 1.2 zasłaniał litery
## „SIGNALS”. Napis, którego żaden słup nie dotyka, zostaje na miejscu.
func _sign_clear(cx: float, y: float, lbl: Label3D) -> float:
	var font := lbl.font if lbl.font != null else ThemeDB.fallback_font
	var hw := font.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lbl.font_size).x * lbl.pixel_size * 0.5 + 0.12
	var row := int(floor(-y / Level3D.T))
	var best := cx
	var cost := 0.0
	for s: Vector4 in Shell3D.bld_col_spans:
		if row < int(s.z) or row >= int(s.w) or s.y <= cx - hw or s.x >= cx + hw:
			continue
		var left := s.x - hw
		var right := s.y + hw
		best = left if absf(left - cx) <= absf(right - cx) else right
		cost = maxf(cost, absf(best - cx))
	return best

const VAULT_LAMP := Color(1.0, 0.16, 0.08)    ## czerwona lampa nad drzwiami zbrojonymi z łupem (W2b)

## Pomieszczenie z łupem za drzwiami zbrojonymi (DESTRUCTION_CONTENT_PLAN.md W2b): czerwona lampa w koszu nad ościeżnicą od strony kamery
## (świeci słabo, bez cienia — widać ją z daleka i w ciemności) i napis szablonem na tylnej ścianie pomieszczenia, widoczny w przekroju.
func _vault_marks(root: Node3D, at: Dictionary, sign_key: String, col: int) -> void:
	var s := float(int(at["side"]))
	var y0 := float(at["y0"])
	var top := y0 + Building3D._door_h(y0, float(at["y1"]), String(at.get("kind", "door"))) + Building3D.DOOR_HH
	var lamp_at := Vector3(float(at["xo"]) + s * (Building3D.DOOR_P * 0.5), top + 0.32, float(at["hw"]) + Building3D.DOOR_JW * 0.5)
	var lm := StandardMaterial3D.new()
	lm.albedo_color = VAULT_LAMP
	lm.emission_enabled = true
	lm.emission = VAULT_LAMP
	lm.emission_energy_multiplier = 3.0
	var bulb := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.16, 0.2, 0.16)
	bulb.mesh = bm
	bulb.material_override = lm
	bulb.layers = LAYER_WORLD
	bulb.position = lamp_at
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bulb)
	var light := OmniLight3D.new()
	light.light_color = VAULT_LAMP
	light.light_energy = 1.0
	light.omni_range = 1.7                                     # bez cienia: większy zasięg przenika przez ścianę i barwi wnętrze
	light.shadow_enabled = false
	light.layers = LAYER_WORLD | LAYER_ACTORS
	light.position = lamp_at + Vector3(s * 0.45, -0.1, 0.0)
	root.add_child(light)
	if sign_key == "":
		return
	var lbl := Label3D.new()
	lbl.text = tr(sign_key)
	lbl.font_size = 96
	lbl.pixel_size = 0.007
	lbl.shaded = true
	lbl.modulate = Color(0.78, 0.74, 0.66, 0.8)
	lbl.layers = LAYER_WORLD
	var cx := float(at["xo"]) - s * 2.0
	for b: Dictionary in Shell3D.buildings:                    # środek wnętrza pomieszczenia (między ścianami szczytowymi)
		if int(b["c0"]) == col or int(b["c1"]) == col:
			cx = (float(int(b["c0"])) + float(int(b["c1"])) + 1.0) * 0.5 * Level3D.T
	var font := UiTheme.heading_font()
	if font != null:
		lbl.font = font
	lbl.position = Vector3(_sign_clear(cx, y0 + 1.9, lbl), y0 + 1.9, -2.08)
	root.add_child(lbl)

## Barykada w wyważonych drzwiach (W4): deski (`Building3D.door_boards`) stoją pasami jak pasy przegrody `planks` w otworze; bez barykady
## (`n` null) — ukryte. Węzeł w `_geo` (przebudowa świata go zabiera — budujemy od nowa przy następnej barykadzie).
func _sync_door_boards(n: Node2D, e: Dictionary) -> void:
	var bd: Variant = e.get("boards")
	if n == null:
		if bd != null and is_instance_valid(bd):
			(bd as Node3D).visible = false                   # rozbita (drzazgi sypie sama przegroda) albo wipe
		e["pbands"] = -1
		return
	if bd == null or not is_instance_valid(bd):
		bd = Building3D.door_boards(e["at"])
		_geo.add_child(bd)
		e["boards"] = bd
		e["pbands"] = -1
	(bd as Node3D).visible = true
	_sync_door_bands(n, e, bd as Node3D, "pbands")

## Drzwi drewniane (W2): pas skrzydła (`Band<i>` z `Building3D.door_leaf`) stoi, póki stoi pas przegrody na jego wysokości (`band_mask`, jak
## deski barykady) — obraz = symulacja, w szczelinie po pasie w 2D przechodzi wzrok, kule i dźwięk. Zastrzał odpada z pierwszym pasem.
## Odpadnięty pas sypie drzazgą (nie przy pierwszym przeglądzie ani po odbudowie przy wipe). To samo dla desek barykady (W4, `holder`).
func _sync_door_bands(n: Node2D, e: Dictionary, holder: Node3D, key: String) -> void:
	if n == null or not n.has_method("band_mask"):
		return
	var want := int(n.call("band_mask"))
	var had := int(e.get(key, -1))
	if want == had:
		return
	e[key] = want
	var rows := maxi(int(n.get("rows")), 1)
	for i in rows:
		var bn := holder.get_node_or_null("Band%d" % i) as Node3D
		if bn == null:
			continue
		var up := (want & (1 << i)) != 0
		if bn.visible and not up and had >= 0:
			for k in 2:
				var at := Vector2(n.global_position.x + randf_range(-4.0, 4.0), n.global_position.y - (float(rows - i) - 0.5) * Level3D.TILE)
				var b := Vfx.debris(_level, at, Vector2(randf_range(-40.0, 40.0), randf_range(-60.0, -10.0)), Vector2(6, 4), Color(0.42, 0.3, 0.18), 0.1, 3.0)
				if b != null:
					mirror_chunk(b, "planks", 6.0, randi())
		bn.visible = up
	var br := holder.get_node_or_null("Brace") as Node3D
	if br != null:
		br.visible = want == (1 << rows) - 1

# ---------------------------------------------------------------- broń na ziemi i na stojakach

const GUN_DIR := "res://art/char3d/"

const RACK_SCALE := 0.42                    ## stojak w 3D względem sprite'a 2D (48 × 36 px to prawie 4 m szerokości): deska ok. 1,6 m — pod broń w naturalnej długości
const RACK_UP_PX := 9.0                     ## dół stojaka nad podłogą [px świata]
const RACK_Z := -1.80                       ## oś stojaka: plecy deski przy ścianie tła
const RACK_SHELF_PX := 5.3                  ## góra półki w jednostkach modelu stojaka
const LOOT_MIN_M := 0.35                    ## m: najkrótsza broń leżąca na ziemi (P-83 ma 0,19 m — w naturalnej skali ginąłby pod stopami)
const MAG_LOOT_K := 1.6                     ## upuszczony magazynek (pickup „mag”, podzespół `__mag` modelu broni): ×1,6 naturalnej — czytelny przy stopach
const RACK_MIN_M := 0.25                    ## m: najkrótsza broń na stojaku (oglądana z bliska, więc mniejsze minimum)
const RACK_GUN_Z := -1.70                   ## broń leży na półce, tuż przed deską
const RACK_PLATE_Z := -1.50                 ## front półki: tabliczka z ceną

## Gablota na broń w kryjówce (cabinet.gd, ARMORY_PLAN.md): korpus ze stali malowanej proszkowo, ściana listwowa w grafitowym filcu, broń na
## hakach w rzędach (od góry), półka z pistoletem i magazynkami, trzy ciepłe punkty LED w daszku, szklane drzwi uchylane przy oględzinach.
## Początek układu gabloty = środek dołu frontu; plecy przy ścianie tła (CAB_BACK_Z).
const CAB_W := 1.7                          ## szerokość [m] (najdłuższa broń, SPECTER-1, ma 1,15 m)
const CAB_H := 2.1                          ## wysokość [m]
const CAB_D := 0.42                         ## głębokość [m]
const CAB_BACK_Z := -1.80                   ## plecy gabloty (jak deska stojaka)
const CAB_ROWS := [1.74, 1.34, 0.94, 0.54]  ## wysokość osi broni w kolejnych rzędach od góry [m] (od 1.7.806 co 0,40 m: SOKÓŁ-6 z Meshy ma 0,39 m)
const CAB_ROWS_3 := [1.68, 1.2, 0.72]       ## to samo dla gabloty na trzy bronie (kryjówka od 1.7.737): rzędy równo na tej samej wysokości, bez pustego dołu
const CAB_SHELF_Y := 0.30                   ## półka na dole [m]
const CAB_GUN_Z := 0.12                     ## oś broni przed tłem [m]
const CAB_SEL_OUT := 0.13                   ## wybrana broń w oględzinach wysuwa się tyle ku szybie [m] (do 1.7.430: 0,07)
const CAB_FELT := Color(0.09, 0.095, 0.1)   ## tło: grafitowy filc (wariant A z projektu)
const CAB_LED := Color(1.0, 0.84, 0.62)     ## punkty LED ok. 3000 K
const CAB_ROMAN := ["I", "II", "III", "IV"]
const ArmoryView := preload("res://scripts/stations/armory_view.gd")   ## grupy gablot i krótkie stany blokady (D2, D6)
const CAB_NEAR_OPEN := 0.16                 ## lokalny gracz w zasięgu [E]: drzwi uchylają się do tej części pełnego otwarcia (1.7.433)
## Światła oględzin w gablocie (od 1.7.879): stożki lamp oględzin obejmują wszystkie trzy rzędy, a gablota ma własne LED-y — przy pełnej mocy
## (klucz 2,2 × 0,75, kontra 5,0 × 0,75, odblask 1,6) 30–35% pikseli broni było białych. Klucz i kontra słabsze, odblask przygaszony.
const CAB_INSP_KEY := 0.525                 ## część mocy światła kluczowego oględzin
const CAB_INSP_RIM := 0.225                 ## część mocy kontry oględzin
const CAB_INSP_SPEC := 0.3                  ## odblask obu świateł oględzin w gablocie (stojak: 1,6)
const CAB_FILL := [0.1, 0.28, 0.25]         ## wypełnienie rzędów od góry; dolny do 1.7.878 0,4 — SINEW-6 z rudą miedzią i drewnem przepalał się na czerwono
const RACK_LAMP_PX := 32.0                  ## spód lampy nad podłogą [px świata] (stojak kończy się ok. 24 px nad podłogą)

## Lampa wisząca nad stojakiem z bronią (kryjówka): emaliowany klosz z modelu `lamp`, przewód do stropu i ciepły reflektor w dół — stojak i broń
## oświetla widoczne źródło, a nie poświata „znikąd” (poświata pickupu na stojaku jest w 3D pomijana, zob. `_scan_lights`).
func _add_rack_lamp(rack_item: Node2D, up_px := RACK_LAMP_PX, z := RACK_GUN_Z + 0.42, energy := 7.0, angle := 40.0) -> Node3D:
	var lamp := _item_model("lamp")
	if lamp == null:
		return null
	var foot := rack_item.global_position
	var root := Node3D.new()
	root.name = "RackLamp"
	_geo.add_child(root)                                       # razem z geometrią mapy (znika przy zmianie mapy)
	root.position = Level3D.px_to_m(foot) + Vector3(0.0, up_px * PX, z)
	lamp.scale = Vector3(PX, PX, PX) * 1.25 * float(ITEM_SCALE["lamp"])
	root.add_child(lamp)
	# przewód do stropu: pierwszy lity kafel nad lampą
	var c := int(foot.x / 16.0)
	var r := int(foot.y / 16.0) - 1
	var guard := 0
	while r > 0 and guard < 40 and not Level3D.is_solid_ch(Level3D._ch(_rows, c, r)):
		r -= 1
		guard += 1
	var top_m := -float(r + 1) * Level3D.T
	var lamp_top := root.position.y + 11.7 * PX * 1.25 * float(ITEM_SCALE["lamp"])
	if top_m > lamp_top + 0.05:
		var cord := CylinderMesh.new()
		cord.top_radius = 0.012
		cord.bottom_radius = 0.012
		cord.height = top_m - lamp_top
		var cmi := MeshInstance3D.new()
		cmi.mesh = cord
		var cm := StandardMaterial3D.new()
		cm.albedo_color = Color(0.03, 0.03, 0.03)
		cm.roughness = 0.8
		cmi.material_override = cm
		cmi.layers = LAYER_WORLD
		cmi.position = Vector3(0.0, 11.7 * PX * 1.25 + cord.height * 0.5, 0.0)
		root.add_child(cmi)
	var sp := SpotLight3D.new()
	sp.light_color = Color(1.0, 0.76, 0.46)
	sp.light_energy = energy
	sp.light_specular = 0.14                                   # bez ostrych przepaleń na blasze i jasnej stali broni pod reflektorem 9,0
	sp.spot_range = maxf(5.5, up_px * PX * 1.6)
	sp.spot_angle = angle
	sp.spot_attenuation = 0.9
	sp.spot_angle_attenuation = 0.6
	sp.shadow_enabled = true
	sp.light_volumetric_fog_energy = 1.4
	sp.layers = LAYER_WORLD | LAYER_ACTORS
	sp.position = Vector3(0.0, 0.1, 0.0)
	sp.basis = Basis.looking_at(Vector3(0.0, -1.0, -0.22), Vector3.FORWARD)
	sp.set_meta("e0", energy)
	root.add_child(sp)
	var bulb := OmniLight3D.new()                              # żarówka: słaba poświata wokół klosza
	bulb.light_color = Color(1.0, 0.8, 0.5)
	bulb.light_energy = 0.5
	bulb.light_specular = 0.14
	bulb.omni_range = 1.4
	bulb.light_volumetric_fog_energy = 0.4
	bulb.layers = LAYER_WORLD | LAYER_ACTORS
	bulb.position = Vector3(0.0, 0.05, 0.0)
	bulb.set_meta("e0", 0.5)
	root.add_child(bulb)
	return root

## Kopie materiałów modelu z mnożnikiem koloru (materiały siatek są współdzielone między egzemplarzami — nadpisujemy je na węzłach).
func _tint_model(root: Node, tint: Color) -> void:
	for mn in root.find_children("*", "MeshInstance3D", true, false):
		var mi := mn as MeshInstance3D
		if mi.mesh == null:
			continue
		for si in mi.mesh.get_surface_count():
			var bm := mi.mesh.surface_get_material(si) as BaseMaterial3D
			if bm == null:
				continue
			if tint == Color.WHITE:
				mi.set_surface_override_material(si, null)
				continue
			var dm := bm.duplicate() as BaseMaterial3D
			dm.albedo_color = Color(bm.albedo_color.r * tint.r, bm.albedo_color.g * tint.g, bm.albedo_color.b * tint.b, bm.albedo_color.a)
			if dm.emission_enabled:
				dm.emission_energy_multiplier *= tint.v
			mi.set_surface_override_material(si, dm)

## Broń jako łup i na stojakach kryjówki (`pickup.gd`, sprite broni HD poza potokiem przedmiotów) dostaje ten sam model 3D, który trzymają postacie
## (art/char3d/gun_<klucz>.glb), w tej samej, naturalnej długości (LOOT_MIN_M: najkrótsza broń na ziemi nie jest krótsza — pistolet ma ok. 2×,
## jak znajdźki). Dotąd skalę brał z szerokości miniatury HD: łup był 1,3–5,4×, a broń na stojaku 1,7–7× większa niż w rękach. Na stojaku broń
## leży na półce; zablokowana jest przyciemniona,
## wisi na niej kłódka (model), a na froncie półki mosiężna tabliczka z wytłoczoną ceną — nakładka 2D (kłódka i cena) jest wtedy chowana.
func _sync_guns() -> void:
	for n in get_tree().get_nodes_in_group("pickups"):
		var id := n.get_instance_id()
		if _guns.has(id) or not (n is Node2D):
			continue
		var key := String(n.get("_hd_gun")) if n.get("_hd_gun") != null else ""
		var hd = n.get("_hd")
		var path := GUN_DIR + "gun_%s.glb" % key
		if String(n.get("kind")) == "part":
			path = GUN_DIR + "gunpart_%s.glb" % String(n.get("_hd_part"))       # część zostawiona przez elitę: jej własny model (gun_proc.py --part)
		if key == "" or hd == null or not is_instance_valid(hd) or not ResourceLoader.exists(path):
			continue
		var on_rack := bool(n.get("static_display"))
		var spr := (hd as Node).get_node_or_null("GunMark") as Node2D
		if spr == null:
			continue
		if not _load_now() and not GunModel.is_ready(path):
			continue                                               # broń / część pierwszy raz w sesji: model w tle, stanie za kilka klatek
		var model := GunModel.scene(path).instantiate() as Node3D
		var is_mag := String(n.get("kind")) == "mag"
		if is_mag:                                                 # upuszczony magazynek: z modelu broni zostaje tylko podzespół `__mag`
			for mn in model.find_children("*", "MeshInstance3D", true, false):
				if not String(mn.name).ends_with("__mag"):
					mn.get_parent().remove_child(mn)
					mn.free()
		var box := AABB()
		var first := true
		for mn in model.find_children("*", "MeshInstance3D", true, false):
			var mi := mn as MeshInstance3D
			mi.layers = LAYER_WORLD | (LAYER_REFL if on_rack else 0)
			var bb := _local_xf(mi, model) * mi.get_aabb()
			box = bb if first else box.merge(bb)
			first = false
			if mi.mesh != null:
				for si in mi.mesh.get_surface_count():
					var sm := mi.mesh.surface_get_material(si) as StandardMaterial3D
					if sm == null:
						continue
					if on_rack:                                    # stojak ma sondę odbić: pełny metal (jak broń w rękach)
						sm.metallic = 1.0
						sm.metallic_specular = 0.5
					else:                                          # łup leży w ciemności bez odbić — pełny metal byłby czarny, więc własna kopia materiału
						var lm := sm.duplicate() as StandardMaterial3D
						lm.metallic = 0.45
						lm.metallic_specular = 0.6
						mi.set_surface_override_material(si, lm)
		var k := maxf(1.0, (RACK_MIN_M if on_rack else LOOT_MIN_M) / maxf(box.size.x, 0.001))      # model broni ma naturalną długość (gun_proc.py)
		var pivot := Node3D.new()
		_world.add_child(pivot)
		pivot.add_child(model)
		if is_mag:
			# magazynek leży: pudełkowy na boku (obrót o 90° w płaszczyźnie broni), bęben płasko na denku (obrót wokół osi poziomej)
			k = MAG_LOOT_K
			var drum := box.size.y > 0.0 and absf(box.size.x - box.size.y) < 0.3 * maxf(box.size.x, box.size.y)
			var lay := Basis(Vector3(1.0, 0.0, 0.0), PI * 0.5) if drum else Basis(Vector3(0.0, 0.0, 1.0), PI * 0.5)
			model.basis = lay
			box = Transform3D(lay, Vector3.ZERO) * box
		model.scale = Vector3(k, k, k)
		model.position = Vector3(-box.get_center().x * k, -box.position.y * k, -box.get_center().z * k)
		var lock: Node3D = null
		var plate: Node3D = null
		var label: Label3D = null
		var cab := on_rack and n.has_meta("cabinet")
		if cab:
			# gablota (D6): zamknięta broń wisi na stalowej lince z kłódką i papierową metką z ceną albo warunkiem; broń w ręku lokalnego
			# gracza dostaje zawieszkę z kryptonimem i slotem (D7)
			lock = _cab_lock(pivot, box.size.x * k, box.size.y * k)
			pivot.set_meta("dogtag", _cab_dogtag(pivot, box.size.x * k))
		if on_rack:
			plate = Node3D.new()
			pivot.add_child(plate)
			var pm := BoxMesh.new()
			pm.size = Vector3(9.0 * PX, 3.0 * PX, 0.02)
			var pmi := MeshInstance3D.new()
			pmi.mesh = pm
			var brass := StandardMaterial3D.new()
			brass.albedo_color = Color(0.55, 0.42, 0.2)
			brass.metallic = 0.4
			brass.roughness = 0.6
			pmi.material_override = brass
			pmi.layers = LAYER_WORLD
			plate.add_child(pmi)
			for sx in [-1.0, 1.0]:                                   # nity
				var rv := SphereMesh.new()
				rv.radius = 0.016
				rv.height = 0.032
				var rmi := MeshInstance3D.new()
				rmi.mesh = rv
				rmi.material_override = brass
				rmi.layers = LAYER_WORLD
				rmi.position = Vector3(sx * 3.9 * PX, 0.0, 0.012)
				plate.add_child(rmi)
			label = Label3D.new()
			label.font = UiTheme.display_font(700)
			label.font_size = 64
			label.pixel_size = 2.1 * PX / 64.0
			label.modulate = Color(0.13, 0.09, 0.05)
			label.outline_size = 0
			label.shaded = true
			label.double_sided = false
			label.layers = LAYER_WORLD
			label.position = Vector3(0.0, 0.0, 0.013)
			plate.add_child(label)
			plate.position = Vector3(0.0, -(RACK_SHELF_PX - 4.1) * RACK_SCALE * PX - 1.6 * PX, RACK_PLATE_Z - RACK_GUN_Z)
			if cab:                                                # gablota: mała tabliczka pod bronią, na filcu (ok. 26 × 9 cm)
				plate.position = Vector3(0.0, -0.06, -CAB_GUN_Z + 0.035)
				plate.scale = Vector3.ONE * 0.35
		_guns[id] = [n, pivot, spr, RACK_GUN_Z if on_rack else -0.25, on_rack, model, lock, plate, label, -1000, null, model.position, k, box.size.y * k]     # -1000: stan „jeszcze nie ustawiony” (cena -1 to „później”)
	for id in _guns.keys():
		var g: Array = _guns[id]
		if not is_instance_valid(g[0]) or (g[0] as Node).is_queued_for_deletion() or not is_instance_valid(g[2]):
			if is_instance_valid(g[1]):
				(g[1] as Node).queue_free()
			_guns.erase(id)
			continue
		var sp := g[2] as Node2D
		var pv := g[1] as Node3D
		pv.visible = sp.is_visible_in_tree()
		if not bool(g[4]):
			pv.position = Level3D.px_to_m(sp.global_position) + Vector3(0.0, 0.0, float(g[3]))
			continue
		var in_cab := (g[0] as Node).has_meta("cabinet")         # broń w gablocie świeci LED-ami gabloty (stojaki z lampą usunięte — D12)
		if _geo_key != "" and (_rack_probe == null or not is_instance_valid(_rack_probe)):
			_rack_probe = _add_rack_probe()
		# oględziny: oglądana broń kołysze się wokół pionu i lekko pochyla — odblaski wędrują po stali; reszta leży oparta o deskę
		var sway := smoothstep(0.0, 1.0, _fp) if g[0] == _fp_item else 0.0
		var tt := Time.get_ticks_msec() * 0.001
		var turn := Basis(Vector3.UP, sin(tt * 0.8) * deg_to_rad(17.0) * sway) * Basis(Vector3.RIGHT, sin(tt * 0.55) * deg_to_rad(6.0) * sway)
		var lean := deg_to_rad(-7.0)
		if in_cab:                                                 # gablota: wybrana broń nie kręci się, tylko wysuwa ku szybie i lekko uchyla
			turn = Basis(Vector3.RIGHT, deg_to_rad(8.0) * sway)
			lean = 0.0
		(g[5] as Node3D).transform = Transform3D(turn, Vector3.ZERO) * Transform3D(Basis(Vector3.RIGHT, lean).scaled(Vector3.ONE * float(g[12])), g[11] as Vector3)
		if sway > 0.0:
			_place_inspect_lights(pv.position + (Vector3(0.0, 0.0, 0.0) if not in_cab else Vector3(0.0, 0.1, 0.0)), sway, in_cab)
		var floor_px := (g[0] as Node2D).global_position
		if in_cab:
			# gablota: broń na haku w swoim rzędzie, na osi gabloty (meta „cab_x"), środek bryły na wysokości rzędu
			var slot := int((g[0] as Node).get_meta("slot"))
			var hh := float(g[13]) * 0.5
			pv.position = Level3D.px_to_m(Vector2(float((g[0] as Node).get_meta("cab_x")), floor_px.y + 2.0)) 					+ Vector3(0.0, _cab_row(slot) - hh, CAB_BACK_Z + CAB_GUN_Z + CAB_SEL_OUT * sway)
		else:
			# stojak: broń na półce (podłoga = początek pickupu), stan blokady z warsztatu
			pv.position = Level3D.px_to_m(floor_px) + Vector3(0.0, (RACK_UP_PX + RACK_SHELF_PX * RACK_SCALE - 2.6) * PX, float(g[3]))
		if in_cab:
			# D7: wybraną broń wyróżnia wysunięcie ku szybie, nie świecąca tabliczka (HDR przepalał cyfry); zawieszka broni w ręku lokalnego gracza
			var dt = pv.get_meta("dogtag", null)
			if dt != null:
				var tag_txt := _cab_dogtag_text(int((g[0] as Node).get("arg")))
				(dt as Node3D).visible = tag_txt != ""
				if tag_txt != "":
					((dt as Node3D).get_meta("label") as Label3D).text = tag_txt
		var arg = (g[0] as Node).get("arg")
		var locked := not Scrap.is_unlocked(arg)
		var price := int(Scrap.price_of(arg))
		var state := (price if locked else -2)
		if state != int(g[9]):
			g[9] = state
			_tint_model(g[5], Color(0.34, 0.36, 0.42) if locked and not in_cab else Color.WHITE)     # gablota (D6): broń w pełnym świetle
			if g[6] != null:
				(g[6] as Node3D).visible = locked
				if in_cab and (g[6] as Node3D).has_meta("tag"):
					((g[6] as Node3D).get_meta("tag") as Label3D).text = ArmoryView.lock_short(int(arg)).to_upper()
			(g[7] as Node3D).visible = locked or in_cab            # gablota: tabliczka pod każdą bronią — zawsze nazwa (D7)
			(g[8] as Label3D).text = String(Weapons.def(int(arg)).name) if in_cab or not locked else (("%d" % price) if price > 0 else "SOON")

# ---------------------------------------------------------------- gablota na broń (kryjówka)

func _cab_mat(c: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

func _cab_box(parent: Node3D, size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.layers = LAYER_WORLD
	parent.add_child(mi)
	return mi

## Broń z ekwipunku każdego gracza (główne, boczna, biała) i ta do wzięcia (na ziemi, na stojaku), z zamontowanymi częściami, oraz rekwizyty
## czynności (granat, apteczka, skaner…) wczytywane w tle, zanim trafią do ręki. Siatki broni, które rozdziela mechanizm, są też od razu
## pocięte (GunModel.prepare): zrobione dopiero przy zmianie broni zatrzymywały obraz na 25–100 ms. Zwraca true, gdy wszystko jest gotowe.
func _warm_loadouts() -> bool:
	CharProps.warm()
	var done := true
	var lying: Array = []
	for n in get_tree().get_nodes_in_group("pickups"):
		if String(n.get("kind")) == "weapon":
			lying.append(int(n.get("arg")))
	for p in get_tree().get_nodes_in_group("players"):
		var wc = p.get("weapons")
		if wc == null:
			continue
		var ids: Array = (wc.get("loadout") as Array).duplicate() if wc.get("loadout") != null else []
		ids.append(int(wc.get("melee_id")) if wc.get("melee_id") != null else -1)
		if p.get("kit") != null:                                                  # `loadout` zdalnego gracza nie przychodzi z sieci, `kit` tak
			ids.append_array([p.kit.x, p.kit.y, p.kit.z, int(p.weapon)])
		ids.append(Weapons.TOOL)                                                  # kilof nosi każdy (B1)
		ids.append_array(lying)
		for id in ids:
			if int(id) >= 0 and int(id) < Weapons.defs().size():
				var key := String(Weapons.def(int(id)).key)
				var parts: Array = Parts.decode(key, int(wc.fit_of(int(id)))) if wc.has_method("fit_of") else []
				done = GunModel.prepare(key, parts, func(g: Node3D) -> void: PartsPose.new().bind(g, key)) and done
	return done

## Skala renderu świata z ustawień (Settings.RENDER_SCALE_LIST): poniżej 100% viewport świata skaluje FSR 1. Warstwa graczy zostaje
## w pełnej rozdzielczości — postacie są małe na ekranie i rozmyłyby się pierwsze, a kosztują ok. 0,7 ms GPU w 4K.
func _apply_render_scale() -> void:
	if _vp_bg == null:
		return
	# świat: „Render scale” × skala z „Effects quality” (MEDIUM 75%) przez FSR 1. Dawniej MEDIUM zmniejszało sam viewport, a obraz rozciągał
	# sprite dwuliniowo (rozmyty, bez wyostrzenia). Warstwa graczy (przezroczyste tło) skaluje się dwuliniowo jak dotąd
	var q := _quality_3d_scale()
	var sc := Settings.render_scale() * q * _fog_scale
	var fsr := Settings.render_scale() * q < 0.999          # sama skala pasa mgły (`_fog_scale`) — dwuliniowo (_sync_camera)
	_vp_bg.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if fsr else Viewport.SCALING_3D_MODE_BILINEAR
	_vp_bg.scaling_3d_scale = sc
	_vp_fg.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	_vp_fg.scaling_3d_scale = q

## Model broni do gabloty (pistolet na półce, ślad pustego haka): naturalna długość z gun_proc.py, środek bryły w (0, 0, 0).
func _cab_gun(key: String) -> Node3D:
	var path := GUN_DIR + "gun_%s.glb" % key
	if not ResourceLoader.exists(path):
		return null
	var g := GunModel.scene(path).instantiate() as Node3D
	var box := AABB()
	var first := true
	for n in g.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.layers = LAYER_WORLD
		var bb := _local_xf(mi, g) * mi.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	var holder := Node3D.new()
	holder.add_child(g)
	g.position = -box.get_center()
	return holder

## Gabloty: bryła powstaje raz na węzeł gabloty (po przebudowie kryjówki — od nowa); drzwi uchylają się, gdy lokalny gracz ogląda broń z tej
## gabloty, a pusty hak (broń wzięta) pokazuje jaśniejszy ślad broni na filcu.
func _sync_cabinets(delta: float) -> void:
	for n in get_tree().get_nodes_in_group("cabinets"):
		if n is Node2D and not (n as Node).is_queued_for_deletion() and not _cabinets.has(n.get_instance_id()):
			_cabinets[n.get_instance_id()] = _build_cabinet(n as Node2D)
	var held := {}                                             # gablota → rzędy, w których wisi broń
	for pk in get_tree().get_nodes_in_group("pickups"):
		if pk.has_meta("cabinet") and not pk.is_queued_for_deletion():
			held["%d:%d" % [int(pk.get_meta("cabinet")), int(pk.get_meta("slot"))]] = true
	var looking := -1
	if _fp_player != null and _fp_item != null and is_instance_valid(_fp_item) and _fp_item.has_meta("cabinet"):
		looking = int(_fp_item.get_meta("cabinet"))
	var near := _local_cabinet_near()
	for id in _cabinets.keys():
		var c: Dictionary = _cabinets[id]
		var node = c["node"]
		if not is_instance_valid(node) or (node as Node).is_queued_for_deletion():
			if is_instance_valid(c["root"]):
				(c["root"] as Node).queue_free()
			_cabinets.erase(id)
			continue
		var idx := int(node.get("index"))
		c["open"] = move_toward(float(c["open"]), 1.0 if looking == idx else (CAB_NEAR_OPEN if near == idx else 0.0), delta * 2.2)
		(c["door"] as Node3D).rotation.y = deg_to_rad(-105.0) * smoothstep(0.0, 1.0, float(c["open"]))
		var ghosts: Array = c["ghosts"]
		var rows: Array = _level.cabinet_rows(idx) if _level != null and _level.has_method("cabinet_rows") else []
		for s in ghosts.size():
			var empty := not held.has("%d:%d" % [idx, s])
			if ghosts[s] != null:
				(ghosts[s] as Node3D).visible = empty
			# D7: pusty hak z metką „WYDANA · ISKRA” — kto ma broń z tego rzędu
			var tag: Node3D = (c["tags"] as Array)[s] if s < (c["tags"] as Array).size() else null
			if tag != null:
				var who := String((rows[s] as Dictionary).get("issued", "")) if s < rows.size() else ""
				tag.visible = empty and who != ""
				if tag.visible:
					(tag.get_meta("label") as Label3D).text = tr("ISSUED · %s") % who.to_upper()
		# D8: szuflada AMUNICJA wysuwa się, gdy lokalny gracz ogląda w tej gablocie broń, którą ma w ręku (odbiór amunicji)
		var collect: bool = looking == idx and _fp_item.get("arg") != null and _fp_player.weapons.carries(int(_fp_item.get("arg")))
		c["out"] = move_toward(float(c["out"]), 1.0 if collect else 0.0, delta * 3.0)
		(c["drawer"] as Node3D).position.z = 0.12 * smoothstep(0.0, 1.0, float(c["out"]))

## Zawieszka broni `w` w gablocie (D7): „GROT · 1”, gdy lokalny gracz ma tę broń w slocie 1 albo 2; "" — bez zawieszki.
func _cab_dogtag_text(w: int) -> String:
	for p in _rigs.keys():
		if is_instance_valid(p) and p.get("is_bot") == false and (p as Node).is_multiplayer_authority() and p.get("weapons") != null:
			var lo: Array = p.weapons.loadout
			var at := lo.find(w)
			if at < 0 or at > 1:
				return ""
			var cs := String(p.get("callsign")) if p.get("callsign") != null else ""
			return "%s · %d" % [cs.to_upper() if cs != "" else "P%d" % int(p.get("display_id")), at + 1]
	return ""

## Indeks gabloty, w której zasięgu [E] stoi lokalny gracz (poza oględzinami), albo -1.
func _local_cabinet_near() -> int:
	for p in _rigs.keys():
		if is_instance_valid(p) and p.get("is_bot") == false and (p as Node).is_multiplayer_authority() and p.get("weapons") != null 				and p.weapons.inspect_item == null and not bool(p.get("dead")):
			var it: Node2D = p.weapons.nearby_weapon_item()
			if it != null and it.has_meta("cabinet"):
				return int(it.get_meta("cabinet"))
	return -1

## Wysokość osi broni w rzędzie `s` gabloty [m]: gabloty na trzy bronie (CABINET_SLOTS mapy = 3) mają rzędy CAB_ROWS_3, inne CAB_ROWS.
func _cab_row(s: int) -> float:
	var rows: Array = CAB_ROWS_3 if _level != null and int(_level.get("_cab_slots")) == 3 else CAB_ROWS
	return float(rows[clampi(s, 0, rows.size() - 1)])

func _build_cabinet(n: Node2D) -> Dictionary:
	var root := Node3D.new()
	var idx := int(n.get("index"))
	root.name = "Cabinet%d" % idx
	_world.add_child(root)
	root.position = Level3D.px_to_m(n.global_position) + Vector3(0.0, 0.0, CAB_BACK_Z + CAB_D)
	var W := CAB_W
	var H := CAB_H
	var D := CAB_D
	var steel := _cab_mat(Color(0.045, 0.045, 0.05), 0.5, 0.35)
	var felt := _cab_mat(CAB_FELT, 0.92)
	var slat := _cab_mat(CAB_FELT.darkened(0.6), 0.95)
	var hook := _cab_mat(Color(0.06, 0.06, 0.06), 0.35, 0.7)
	# korpus: boki, cokół, daszek z listwą LED, plecy z filcu, poziome rowki ściany listwowej co 10 cm
	_cab_box(root, Vector3(0.05, H, D), Vector3(-W * 0.5 + 0.025, H * 0.5, -D * 0.5), steel)
	_cab_box(root, Vector3(0.05, H, D), Vector3(W * 0.5 - 0.025, H * 0.5, -D * 0.5), steel)
	_cab_box(root, Vector3(W, 0.12, D), Vector3(0.0, 0.06, -D * 0.5), steel)
	_cab_box(root, Vector3(W, 0.16, D), Vector3(0.0, H - 0.08, -D * 0.5), steel)
	_cab_box(root, Vector3(W - 0.1, H - 0.28, 0.02), Vector3(0.0, 0.12 + (H - 0.28) * 0.5, -D + 0.01), felt)
	var y := 0.2
	while y < H - 0.18:
		_cab_box(root, Vector3(W - 0.1, 0.012, 0.012), Vector3(0.0, y, -D + 0.026), slat)
		y += 0.1
	# rzędy: ślad pustego haka (płaska, jaśniejsza sylwetka broni na filcu — broń jest w czyichś rękach), metka „WYDANA” przy śladzie (D7)
	# i haki tam, gdzie broń naprawdę leży: pod kolbą i pod łożem, z najniższego punktu bryły w tym miejscu (D8 — dawniej stałe ±0,2 m)
	var slots := int(n.get("slots"))
	var ghosts: Array = []
	var tags: Array = []
	var weps: Array = _level.get("_weapons") if _level.get("_weapons") != null else []
	var ghost_m := _cab_mat(CAB_FELT.lightened(0.16), 0.95)
	var cab_weps: Array = []
	for s in mini(slots, CAB_ROWS.size()):
		var wi := idx * slots + s
		var gh: Node3D = null
		if wi < weps.size():
			cab_weps.append(int(weps[wi]))
			gh = _cab_gun(String(Weapons.def(int(weps[wi])).key))
		var hooks: Array = [Vector2(-0.2, -0.09), Vector2(0.2, -0.09)]
		if gh != null:
			var gk := _cab_gun_k(gh)
			hooks = _cab_hook_points(gh, gk)
			gh.position = Vector3(0.0, _cab_row(s), -D + 0.028)
			gh.scale = Vector3(gk, gk, 0.04)
			for m in gh.find_children("*", "MeshInstance3D", true, false):
				(m as MeshInstance3D).material_override = ghost_m
				(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gh.visible = false
			root.add_child(gh)
		ghosts.append(gh)
		for hp: Vector2 in hooks:
			_cab_hook(root, Vector2(hp.x, _cab_row(s) + hp.y), D, hook)
		var tag := _cab_tag(root, Vector3(0.42, _cab_row(s) - 0.05, -D + 0.035), -4.0)
		tag.visible = false
		tags.append(tag)
	# dół (D8, D9): półka z P-83, magazynkami z modeli broni tej gabloty (podzespół `__mag`) i pudełkami amunicji z prasy, pod nią szuflada
	# AMUNICJA — wysuwa się, gdy lokalny gracz odbiera amunicję do broni z tej gabloty (`_sync_cabinets`)
	_cab_box(root, Vector3(W - 0.1, 0.025, D - 0.08), Vector3(0.0, CAB_SHELF_Y, -D * 0.5 - 0.02), steel)
	var p64 := _cab_gun("p64")
	if p64 != null:
		p64.position = Vector3(-0.55, CAB_SHELF_Y + 0.075, -D * 0.5 - 0.02)
		root.add_child(p64)
	var mx := -0.3
	for w: int in cab_weps:
		var mag := _cab_mag(String(Weapons.def(w).key))
		if mag != null:
			mag.position = Vector3(mx, CAB_SHELF_Y + 0.013, -D * 0.5 - 0.03)
			root.add_child(mag)
			mx += 0.13
	var bx := 0.32
	var boxes := {}
	for w: int in cab_weps:
		var bn := String(CAB_AMMO_BOX.get(String(Weapons.def(w).caliber), ""))
		if bn == "" or boxes.has(bn):
			continue
		boxes[bn] = true
		var bxm := _cab_prop(bn, 0.15)
		if bxm != null:
			bxm.position = Vector3(bx, CAB_SHELF_Y + 0.013, -D * 0.5 - 0.02)
			bxm.rotation.y = deg_to_rad(-8.0 + 14.0 * boxes.size())
			root.add_child(bxm)
			bx += 0.2
	var drawer := Node3D.new()
	drawer.name = "AmmoDrawer"
	root.add_child(drawer)
	_cab_box(drawer, Vector3(W - 0.14, 0.15, D - 0.1), Vector3(0.0, 0.205, -D * 0.5 - 0.01), _cab_mat(Color(0.07, 0.072, 0.07), 0.55, 0.4))
	_cab_box(drawer, Vector3(W - 0.12, 0.155, 0.015), Vector3(0.0, 0.205, -0.045), _cab_mat(Color(0.11, 0.115, 0.1), 0.5, 0.45))
	_cab_box(drawer, Vector3(0.24, 0.018, 0.022), Vector3(0.0, 0.17, -0.03), _cab_mat(Color(0.5, 0.48, 0.44), 0.3, 0.9))     # uchwyt
	var dl := _cab_tag(drawer, Vector3(0.0, 0.232, -0.036), 0.0, Vector2(0.36, 0.06), 0.0008)
	(dl.get_meta("label") as Label3D).text = tr("AMMUNITION")
	# daszek (D8): listwa LED na całą szerokość zamiast trzech prześwietlonych krążków — dwa szersze, słabsze reflektory z cieniem i po jednym
	# miękkim wypełnieniu na rząd (dolny rząd i górny pod daszkiem nie toną w cieniu, tabliczki nie przepalają się)
	var strip := _cab_box(root, Vector3(W - 0.16, 0.012, 0.03), Vector3(0.0, H - 0.165, -0.07), _cab_mat(CAB_LED))
	var lm := strip.material_override as StandardMaterial3D
	lm.emission_enabled = true
	lm.emission = CAB_LED
	lm.emission_energy_multiplier = 1.7
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for lx in [-0.42, 0.42]:
		var sl := SpotLight3D.new()
		sl.position = Vector3(lx, H - 0.18, -0.08)
		sl.basis = Basis.looking_at(Vector3(0.0, -1.0, -0.22), Vector3.FORWARD)
		sl.spot_angle = 52.0
		sl.spot_range = 2.4
		sl.spot_attenuation = 1.0
		sl.light_energy = 1.15
		sl.light_specular = 0.45
		sl.light_color = CAB_LED
		sl.shadow_enabled = true
		sl.light_volumetric_fog_energy = 0.0                       # bez mgły w gablocie: wnętrze za szybą było mleczne
		sl.layers = LAYER_WORLD | LAYER_ACTORS
		root.add_child(sl)
	for s in mini(slots, CAB_ROWS.size()):
		var fill := OmniLight3D.new()
		fill.position = Vector3(0.0, _cab_row(s) + 0.16, -0.06)
		fill.omni_range = 0.85
		fill.omni_attenuation = 1.4
		fill.light_energy = float(CAB_FILL[mini(s, CAB_FILL.size() - 1)])
		fill.light_color = CAB_LED
		fill.shadow_enabled = false
		fill.light_specular = 0.0                         # bez odblasku na komorze (SPREAD-12 świecił plamą)
		fill.light_volumetric_fog_energy = 0.0
		fill.layers = LAYER_WORLD | LAYER_ACTORS
		root.add_child(fill)
	# szyld na daszku (D10): numer i grupa — z widoku gry wiadomo, co wisi w której gablocie
	var group: Array = ArmoryView.GROUPS[idx] if idx < ArmoryView.GROUPS.size() else ["", ""]
	var title := Label3D.new()
	title.text = tr("ARMORY · %s") % CAB_ROMAN[idx % CAB_ROMAN.size()] + (("  ·  " + tr(String(group[1]))) if String(group[1]) != "" else "")
	title.font = UiTheme.display_font(700)
	title.font_size = 64
	title.pixel_size = 0.0015
	title.modulate = Color(0.85, 0.8, 0.65)
	title.outline_size = 0
	title.shaded = true
	title.double_sided = false
	title.layers = LAYER_WORLD
	title.position = Vector3(0.0, H - 0.08, 0.002)
	root.add_child(title)
	# zamek szyfrowy z zieloną diodą na prawym boku
	_cab_box(root, Vector3(0.07, 0.11, 0.025), Vector3(W * 0.5 + 0.035, 1.15, -0.15), _cab_mat(Color(0.08, 0.08, 0.08), 0.4, 0.5))
	var dio := _cab_box(root, Vector3(0.012, 0.012, 0.006), Vector3(W * 0.5 + 0.035, 1.18, -0.135), _cab_mat(Color(0.2, 1.0, 0.3)))
	(dio.material_override as StandardMaterial3D).emission_enabled = true
	(dio.material_override as StandardMaterial3D).emission = Color(0.2, 1.0, 0.3)
	(dio.material_override as StandardMaterial3D).emission_energy_multiplier = 3.0
	# szklane drzwi: jedno skrzydło na zawiasie przy lewym boku, z wąską ramą
	var door := Node3D.new()
	door.position = Vector3(-W * 0.5 + 0.05, 0.0, -0.005)
	root.add_child(door)
	var glass := _cab_mat(Color(0.75, 0.85, 0.9, 0.03), 0.04)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var pane := _cab_box(door, Vector3(W - 0.1, H - 0.28, 0.008), Vector3((W - 0.1) * 0.5, 0.12 + (H - 0.28) * 0.5, 0.0), glass)
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for fx in [0.0, W - 0.1]:
		_cab_box(door, Vector3(0.02, H - 0.28, 0.02), Vector3(fx, 0.12 + (H - 0.28) * 0.5, 0.0), steel)
	return {"node": n, "root": root, "door": door, "ghosts": ghosts, "tags": tags, "drawer": drawer, "open": 0.0, "out": 0.0}

## Skala broni w gablocie jak w `_sync_guns` (najkrótsza broń nie mniejsza niż RACK_MIN_M) — ślad i haki pasują do wiszącej broni.
func _cab_gun_k(holder: Node3D) -> float:
	var box := AABB()
	var first := true
	for m in holder.find_children("*", "MeshInstance3D", true, false):
		var bb := _local_xf(m as MeshInstance3D, holder) * (m as MeshInstance3D).get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	return maxf(1.0, RACK_MIN_M / maxf(box.size.x, 0.001))

## Punkty podparcia broni (D8): pod kolbą (26% długości) i pod łożem (70%) — najniższy wierzchołek bryły w wąskim pasie wokół tego miejsca,
## względem środka bryły (broń w gablocie wisi środkiem na wysokości rzędu). Liczone raz przy budowie gabloty.
func _cab_hook_points(holder: Node3D, k: float) -> Array:
	var pts := PackedVector3Array()
	for m in holder.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := _local_xf(mi, holder)
		var faces := mi.mesh.get_faces()
		var step := maxi(1, faces.size() / 8000)
		for i in range(0, faces.size(), step):
			pts.append(xf * faces[i])
	if pts.is_empty():
		return [Vector2(-0.2, -0.09), Vector2(0.2, -0.09)]
	var lo := INF
	var hi := -INF
	for p in pts:
		lo = minf(lo, p.x)
		hi = maxf(hi, p.x)
	var out: Array = []
	for f in [0.26, 0.7]:
		var x := lerpf(lo, hi, f)
		var band := maxf((hi - lo) * 0.03, 0.01)
		var low := INF
		for p in pts:
			if absf(p.x - x) < band:
				low = minf(low, p.y)
		out.append(Vector2(x * k, (low if low < INF else -0.09) * k))
	return out

## Hak ściany listwowej: płytka na filcu, ramię do osi broni i zadarty koniec; `p` — miejsce podparcia (x, spód broni) w układzie gabloty.
func _cab_hook(root: Node3D, p: Vector2, D: float, m: Material) -> void:
	var y := p.y - 0.008
	_cab_box(root, Vector3(0.024, 0.06, 0.012), Vector3(p.x, y - 0.012, -D + 0.026), m)
	_cab_box(root, Vector3(0.014, 0.014, 0.13), Vector3(p.x, y, -D + 0.095), m)
	_cab_box(root, Vector3(0.014, 0.034, 0.014), Vector3(p.x, y + 0.014, -D + 0.155), m)

## Papierowa metka z dziurką (D6, D7): cena / warunek blokady, „WYDANA · ISKRA”, napis szuflady. Napis w meta „label”.
func _cab_tag(parent: Node3D, pos: Vector3, tilt_deg: float, size := Vector2(0.17, 0.05), text_px := 0.0003) -> Node3D:
	var t := Node3D.new()
	t.position = pos
	t.rotation.z = deg_to_rad(tilt_deg)
	parent.add_child(t)
	var paper := _cab_box(t, Vector3(size.x, size.y, 0.003), Vector3.ZERO, _cab_mat(Color(0.5, 0.46, 0.36), 1.0))
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cab_box(t, Vector3(0.008, 0.008, 0.004), Vector3(-size.x * 0.5 + 0.012, 0.0, 0.0005), _cab_mat(Color(0.08, 0.07, 0.06)))
	var l := Label3D.new()
	l.font = UiTheme.whisper_font()
	l.font_size = 48
	l.pixel_size = text_px
	l.width = (size.x - 0.03) / l.pixel_size
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = Color(0.16, 0.12, 0.08)
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.layers = LAYER_WORLD
	l.position = Vector3(0.008, 0.0, 0.002)
	t.add_child(l)
	t.set_meta("label", l)
	return t

## Pudełka amunicji z prasy na półce gabloty (D9): kaliber broni → model z art/items3d.
const CAB_AMMO_BOX := {"762": "press_box_762", "12g": "press_box_12"}

## Rekwizyt z art/items3d przeskalowany tak, by najdłuższy bok miał `size_m`, stopy w (0, 0, 0).
func _cab_prop(name: String, size_m: float) -> Node3D:
	var m := _item_model(name)
	if m == null:
		return null
	var box := AABB()
	var first := true
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var bb := _local_xf(mi as MeshInstance3D, m) * (mi as MeshInstance3D).get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	var k := size_m / maxf(0.001, maxf(box.size.x, maxf(box.size.y, box.size.z)))
	var holder := Node3D.new()
	holder.add_child(m)
	m.scale = Vector3.ONE * k
	m.position = Vector3(-box.get_center().x * k, -box.position.y * k, -box.get_center().z * k)
	return holder

## Magazynek broni na półce (D9): z modelu broni zostaje tylko podzespół `__mag` (jak upuszczony magazynek), stoi pionowo na półce.
func _cab_mag(key: String) -> Node3D:
	var path := GUN_DIR + "gun_%s.glb" % key
	if not ResourceLoader.exists(path):
		return null
	var model := GunModel.scene(path).instantiate() as Node3D
	var kept := 0
	for mn in model.find_children("*", "MeshInstance3D", true, false):
		if not String(mn.name).ends_with("__mag"):
			mn.get_parent().remove_child(mn)
			mn.free()
		else:
			(mn as MeshInstance3D).layers = LAYER_WORLD
			kept += 1
	if kept == 0:
		model.free()
		return null
	var box := AABB()
	var first := true
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var bb := _local_xf(mi as MeshInstance3D, model) * (mi as MeshInstance3D).get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	var holder := Node3D.new()
	holder.add_child(model)
	model.position = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
	return holder

## Blokada w gablocie (D6): stalowa linka od zaczepu na filcu przez kabłąk do kłódki i papierowa metka z ceną albo warunkiem. Broń zostaje
## w pełnym świetle (bez przyciemnienia). `w` — długość broni, `h` — wysokość [m] w układzie osi broni (spód w 0, środek długości w 0).
func _cab_lock(pivot: Node3D, w: float, h: float) -> Node3D:
	var lock := Node3D.new()
	pivot.add_child(lock)
	var cable := _cab_mat(Color(0.2, 0.2, 0.19), 0.55, 0.6)
	var pad_at := Vector3(0.17, -0.075, 0.05)
	_cab_rod(lock, Vector3(-w * 0.38, h * 0.95, -0.11), Vector3(-0.03, h * 0.3, 0.035), 0.004, cable)
	_cab_rod(lock, Vector3(-0.03, h * 0.3, 0.035), pad_at + Vector3(0.0, 0.03, 0.0), 0.004, cable)
	_cab_rod(lock, Vector3(0.1, h * 0.35, 0.03), pad_at + Vector3(0.012, 0.03, 0.0), 0.004, cable)
	var pad := _cab_prop("padlock", 0.06)
	if pad != null:
		pad.position = pad_at - Vector3(0.0, 0.03, 0.0)
		pad.rotation.z = deg_to_rad(5.0)
		lock.add_child(pad)
	var tag := _cab_tag(lock, pad_at + Vector3(0.13, -0.03, 0.008), -7.0)
	lock.set_meta("tag", tag.get_meta("label"))
	return lock

## Zawieszka z kryptonimem i slotem (D7) przy tabliczce broni, którą lokalny gracz ma w ręku: „GROT · 1” — nieśmiertelnik na szpilce
## w filcu, na lewo od tabliczki z nazwą (pod kolbą wisiał w powietrzu: spód bryły to magazynek, nie kolba).
func _cab_dogtag(pivot: Node3D, _w: float) -> Node3D:
	var t := Node3D.new()
	t.position = Vector3(-0.2, -0.032, -CAB_GUN_Z + 0.03)
	t.rotation.z = deg_to_rad(6.0)
	pivot.add_child(t)
	var metal := _cab_mat(Color(0.55, 0.55, 0.52), 0.35, 0.85)
	_cab_box(t, Vector3(0.006, 0.006, 0.012), Vector3(0.0, 0.002, -0.004), _cab_mat(Color(0.1, 0.1, 0.1), 0.4, 0.6))     # szpilka
	var plate := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.04
	cm.bottom_radius = 0.04
	cm.height = 0.002
	plate.mesh = cm
	plate.material_override = metal
	plate.rotation.x = PI * 0.5
	plate.scale = Vector3(1.0, 1.0, 0.55)
	plate.position = Vector3(0.0, -0.02, 0.0)
	plate.layers = LAYER_WORLD
	t.add_child(plate)
	var l := Label3D.new()
	l.font = UiTheme.mono_font()
	l.font_size = 32
	l.pixel_size = 0.0006
	l.modulate = Color(0.12, 0.12, 0.11)
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.layers = LAYER_WORLD
	l.position = Vector3(0.0, -0.02, 0.0015)
	t.add_child(l)
	t.set_meta("label", l)
	return t

## Pręt / linka między dwoma punktami (walec o promieniu `r`).
func _cab_rod(parent: Node3D, a: Vector3, b: Vector3, r: float, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = maxf(0.001, a.distance_to(b))
	cm.radial_segments = 6
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	mi.layers = LAYER_WORLD
	var dir := (b - a).normalized()
	var side := dir.cross(Vector3.FORWARD)
	if side.length() < 0.01:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	mi.basis = Basis(side, dir, side.cross(dir))
	mi.position = (a + b) * 0.5
	parent.add_child(mi)

## „Niebo" warstwy graczy: nie jest rysowane (tło warstwy jest przezroczyste), daje tylko otoczenie do odbić. Bez niego stal trzymanej broni nie
## miała czego odbijać i wyglądała jak tworzywo. To prawdziwa panorama HDRI z Poly Haven (CC0; `tools/polyhaven_fetch.py --hdri`): w misjach noc
## nad polem, w kryjówce wnętrze piwnicy. Panoramy mają przycięte błyski i średnią luminancję 1, więc jasność trzyma sama `ACTOR_REFLECT`
## (razem z `ACTOR_SKY_MEAN`), żeby broń nie świeciła mocniej, niż widać postać w ciemności (GDD §8.3). Bez pliku — niebo proceduralne.
static func _actor_reflection_sky(hub := false) -> Sky:
	var hdri := ACTOR_HDRI_HUB if hub else ACTOR_HDRI_MISSION
	if ResourceLoader.exists(hdri):
		var pm := PanoramaSkyMaterial.new()
		pm.panorama = load(hdri) as Texture2D
		pm.energy_multiplier = ACTOR_REFLECT * ACTOR_SKY_MEAN
		var psky := Sky.new()
		psky.sky_material = pm
		psky.radiance_size = Sky.RADIANCE_SIZE_64
		return psky
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.62, 0.70, 0.88)
	sm.sky_horizon_color = Color(0.10, 0.11, 0.14)
	sm.sky_curve = 0.35
	sm.ground_horizon_color = Color(0.07, 0.07, 0.08)
	sm.ground_bottom_color = Color(0.30, 0.24, 0.18)
	sm.ground_curve = 0.2
	sm.sun_angle_max = 0.0
	sm.sky_energy_multiplier = ACTOR_REFLECT
	sm.ground_energy_multiplier = ACTOR_REFLECT
	var sky := Sky.new()
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	return sky

## Sonda odbić przy stojakach kryjówki: stal broni na półkach odbija pokój (lampy, mur) i dwa niewidoczne dla kamer ekrany — ciepły od strony
## widza z jaśniejszymi pasami i chłodniejszy pod stropem. Działa tylko na broń ze stojaków (`LAYER_REFL`), nie zmienia reszty sceny.
func _add_rack_probe() -> ReflectionProbe:
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for g in _guns.values():
		if bool(g[4]) and is_instance_valid(g[1]):
			lo = lo.min((g[1] as Node3D).position)
			hi = hi.max((g[1] as Node3D).position)
	if lo.x == INF:
		return null
	var mid := Vector3((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5 + 0.5, RACK_GUN_Z + 0.8)
	var span := hi.x - lo.x + 5.0
	var probe := ReflectionProbe.new()
	probe.name = "RackProbe"
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.size = Vector3(span, 5.0, 6.0)
	probe.position = mid
	probe.interior = true
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	probe.cull_mask = LAYER_WORLD | LAYER_CARD
	probe.reflection_mask = LAYER_REFL
	probe.layers = LAYER_WORLD
	_geo.add_child(probe)
	# ekran od strony widza: ciepłe światło pokoju z kilkoma jaśniejszymi pasami (okna / lampy), ekran górny: chłodniejsza poświata stropu
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.18, 0.22, 0.34, 0.38, 0.6, 0.64, 0.78, 0.82, 1.0])
	grad.colors = PackedColorArray([Color(0.05, 0.04, 0.03), Color(0.10, 0.08, 0.06), Color(0.9, 0.78, 0.6), Color(0.9, 0.78, 0.6), Color(0.12, 0.10, 0.08),
			Color(0.08, 0.07, 0.06), Color(0.75, 0.68, 0.58), Color(0.75, 0.68, 0.58), Color(0.10, 0.08, 0.06), Color(0.04, 0.035, 0.03)])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 256
	gt.height = 8
	for spec in [[Vector3(0.0, 0.4, 2.6), Vector3(0.0, PI, 0.0), Vector2(span, 3.4), 2.6], [Vector3(0.0, 2.2, 0.6), Vector3(PI * 0.5, 0.0, 0.0), Vector2(span, 3.0), 1.4]]:
		var card := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = spec[2]
		card.mesh = qm
		var cm := StandardMaterial3D.new()
		cm.albedo_color = Color.BLACK
		cm.emission_enabled = true
		cm.emission_texture = gt
		cm.emission_energy_multiplier = float(spec[3])
		cm.cull_mode = BaseMaterial3D.CULL_DISABLED
		card.material_override = cm
		card.layers = LAYER_CARD
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		card.position = mid + (spec[0] as Vector3)
		card.rotation = spec[1]
		_geo.add_child(card)
	return probe

## Światła oględzin: ciepłe kluczowe z lewej od strony widza i chłodna kontra znad broni — przy kołysaniu przesuwają odblaski po krawędziach.
## Stanowisko, na które patrzy otwarty panel (workshop_ui.gd `focus_station`), albo null.
func _focus_station() -> Node2D:
	if _ws_ui == null or not is_instance_valid(_ws_ui):
		_ws_ui = get_tree().get_first_node_in_group("workshop_ui")
		if _ws_ui == null:
			return null
	return _ws_ui.call("focus_station") as Node2D

## Lampa robocza stanowiska (R1.5): ciepły stożek z góry na blat `at`, bez cienia (budżet cieni lamp — shadow_casts.gd) i bez mgły;
## jasność rośnie i gaśnie z najazdem `k`. Tworzona przy pierwszym użyciu.
func _place_work_light(at: Vector3, k: float) -> void:
	if k <= 0.0:
		if _sp_light != null:
			_sp_light.visible = false
		return
	if _sp_light == null:
		_sp_light = SpotLight3D.new()
		_sp_light.light_color = Color(1.0, 0.84, 0.62)
		_sp_light.spot_angle = 50.0
		_sp_light.spot_range = 5.0
		_sp_light.spot_attenuation = 0.35
		_sp_light.light_specular = 0.25                  # bez olśnień na blasze szafek i jasnej stali broni z Meshy
		_sp_light.shadow_enabled = false
		_sp_light.light_cull_mask = LAYER_WORLD | LAYER_ACTORS
		_sp_light.light_volumetric_fog_energy = 0.0
		_sp_light.layers = LAYER_WORLD | LAYER_ACTORS
		_world.add_child(_sp_light)
	_sp_light.visible = true
	_sp_light.global_position = at + Vector3(0.0, 1.5, 1.1)        # wisi nad krawędzią stołu od strony gracza
	_sp_light.look_at(at, Vector3.UP)
	_sp_light.light_energy = SP_LIGHT * k

## Świecą tylko na oglądaną broń (wąski stożek), jasność rośnie i gaśnie razem z najazdem kamery.
## `cab`: broń w gablocie — stożki obejmują też sąsiednie rzędy, więc słabiej i z przygaszonym odblaskiem (CAB_INSP_*).
func _place_inspect_lights(at: Vector3, k: float, cab := false) -> void:
	if _fp_lights.is_empty():
		for spec in [[Color(1.0, 0.93, 0.82), 26.0], [Color(0.72, 0.84, 1.0), 34.0]]:
			var sl := SpotLight3D.new()
			sl.light_color = spec[0]
			sl.spot_angle = float(spec[1])
			sl.spot_range = 4.0
			sl.spot_attenuation = 0.6
			sl.light_specular = 1.6
			sl.shadow_enabled = false
			sl.light_cull_mask = LAYER_WORLD
			sl.light_volumetric_fog_energy = 0.0
			sl.layers = LAYER_WORLD | LAYER_ACTORS
			_world.add_child(sl)
			_fp_lights.append(sl)
	var aim := at + Vector3(0.0, 0.12, 0.0)
	var key := _fp_lights[0] as SpotLight3D
	key.global_position = at + Vector3(-1.0, 0.5, 1.5)
	key.look_at(aim, Vector3.UP)
	key.light_energy = 2.2 * k * (CAB_INSP_KEY if cab else 1.0)
	key.light_specular = CAB_INSP_SPEC if cab else 1.6
	var rim := _fp_lights[1] as SpotLight3D
	rim.global_position = at + Vector3(0.45, 0.85, 0.12)
	rim.look_at(aim, Vector3.RIGHT)
	rim.light_energy = 5.0 * k * (CAB_INSP_RIM if cab else 1.0)
	rim.light_specular = CAB_INSP_SPEC if cab else 1.6

## Gruz po rozbitej ścianie: model `rubble` na podłodze przejścia (w głębi, żeby nie zasłaniał drogi) i dwa wyszczerbione fragmenty muru
## przy stropie — wyrwa zamiast gładkiego otworu. Żyje z geometrią mapy.
## Maska uszkodzeń zniszczalnego elementu (`damage_mask.gd`) jako `material_overlay` modelu: plamy z serwera odciskane przy każdej nowej paczce.
func _damage_overlay(n: Node, mi: MeshInstance3D, w_m: float, h_m: float) -> Dictionary:
	var chip: Array = n.call("mat_def").get("chip", [Color(1.6, 1.35, 1.2), Color(0.3, 0.24, 0.22)])
	if _damage_shader == null:
		_damage_shader = Shader.new()
		_damage_shader.code = DamageMask.OVERLAY_SHADER
	var img := DamageMask.create(w_m, h_m)
	var tex := ImageTexture.create_from_image(img)
	var sm := ShaderMaterial.new()
	sm.shader = _damage_shader
	sm.set_shader_parameter("mask", tex)
	sm.set_shader_parameter("half_size", Vector2(w_m, h_m) * 0.5)
	sm.set_shader_parameter("fresh", Vector3((chip[0] as Color).r, (chip[0] as Color).g, (chip[0] as Color).b))
	sm.set_shader_parameter("deep", Vector3((chip[1] as Color).r, (chip[1] as Color).g, (chip[1] as Color).b))
	mi.material_overlay = sm
	return {"img": img, "tex": tex, "done": 0, "holes_done": 0, "epoch": 0, "w": w_m, "h": h_m}

## Nowe plamy i dziury elementu `n` (od ostatniego odcisku) do maski i jedna aktualizacja tekstury.
func _stamp_damage(n: Node, d: Dictionary) -> void:
	var total := int(n.get("splat_total"))
	var holes_total := int(n.get("hole_total"))
	var epoch := int(n.get("damage_epoch"))
	if epoch != int(d["epoch"]):                  # reset (wipe, punkt kontrolny): maska od zera, potem wszystkie zapamiętane plamy
		(d["img"] as Image).fill(Color(0, 0, 0))
		d["done"] = 0
		d["holes_done"] = 0
		d["epoch"] = epoch
		if total == 0:
			(d["tex"] as ImageTexture).update(d["img"])
			return
	if total == int(d["done"]) and holes_total == int(d["holes_done"]):
		return
	var sp: PackedFloat32Array = n.get("splats")
	var fresh := mini(total - int(d["done"]), sp.size() / 4)
	for k in range(sp.size() / 4 - fresh, sp.size() / 4):
		DamageMask.stamp(d["img"], sp[k * 4], sp[k * 4 + 1], sp[k * 4 + 2] * PX, int(sp[k * 4 + 3]), float(d["w"]), float(d["h"]))
	var hl: PackedFloat32Array = n.get("holes")
	var fresh_h := mini(holes_total - int(d["holes_done"]), hl.size() / 3)
	for k in range(hl.size() / 3 - fresh_h, hl.size() / 3):
		DamageMask.stamp_hole(d["img"], hl[k * 3], hl[k * 3 + 1], hl[k * 3 + 2] * PX, float(d["w"]), float(d["h"]))
	(d["tex"] as ImageTexture).update(d["img"])
	d["done"] = total
	d["holes_done"] = holes_total

## Bryła przegrody wg materiału (`breakable.gd`): zamurowanie — beton ściany; deski i kratka — sama bryła niewidoczna (przezroczysta,
## bez cienia), widać konstrukcję w poprzek korytarza (`_barricade`, `_grate`) i korytarz za nią.
func _barrier_mat(mat_id: String) -> Material:
	match mat_id:
		"rubble":
			# zawał: rozbity mur z betonu — tekstura muru (Bricks097) robiła z zawału ścianę z cegieł (playtest 1.1, BARRIER_FIX_PLAN.md B0)
			var soil := Level3D.make_pbr("concrete", 0.7, Color(0.24, 0.23, 0.22), 0.95, 1.0, 1.0, false, "stone").duplicate() as StandardMaterial3D
			soil.albedo_color = soil.albedo_color * Color(0.74, 0.72, 0.68)      # rozbity mur za kupą: zwietrzały beton z brudem
			return soil
		"grate", "planks":
			var clear := StandardMaterial3D.new()
			clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			clear.albedo_color = Color(0, 0, 0, 0)
			clear.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			return clear
	return Level3D.make_pbr("wall", Level3D.BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.95, 1.0, 1.0, false, "stone")

const RUBBLE_GRAVEL := 30                  ## drobnego gruzu przy podstawie (MultiMesh)
const RUBBLE_CORE_BACK := 0.6              ## m: początek układu zawału (`tools/rubble_pile_gen.py`) za płaszczyzną przegrody
const RUBBLE_PILE_ROWS := [3, 4, 5]        ## wysokości przejść (rzędy kafli) z gotowym zawałem z symulacji (`tools/rubble_pile_gen.py`; 3 — W5)
const RUBBLE_PILE_VARIANTS := 2            ## wariantów na wysokość
const CAVE_CRACKS_M := 7.0                 ## m: bok dekala pęknięć tylnej ściany nad zawałem (`d_crack_cave.png`)
## Odcienie gruzu (mnożnik barwy): czysty beton, ciemny zawilgocony, zażółcony zaciekiem, szary brudny — kawałki nie są jednym płaskim szarym.
const RUBBLE_TINTS := [Color(1.0, 1.0, 1.0), Color(0.68, 0.67, 0.64), Color(0.92, 0.84, 0.7), Color(0.52, 0.5, 0.48)]

var _rebar_mat: StandardMaterial3D = null
var _tint_cache := {}                      ## "id materiału:odcień" → zabarwiona kopia
static var _pile_cache := {}               ## "zestaw_rzędy_wariant" → {nazwa części → ArrayMesh z materiałami gry}
var _pile_wall_cache := {}                 ## płyta przesunięta do układu przegrody (klucz: zestaw, wariant, wysokość, lico)
var _cave_crack_tex: Texture2D = null

## Pręty zbrojenia z rozbitego betonu: zardzewiała stal.
func _rubble_rebar_mat() -> StandardMaterial3D:
	if _rebar_mat == null:
		_rebar_mat = StandardMaterial3D.new()
		_rebar_mat.albedo_color = Color(0.24, 0.14, 0.09)
		_rebar_mat.roughness = 0.75
		_rebar_mat.metallic = 0.45
	return _rebar_mat

## Kopia materiału `base` zabarwiona odcieniem `k` z `RUBBLE_TINTS` (0 = bez zmian); jedna na parę, wspólna dla wszystkich kup.
func _tinted(base: Material, k: int) -> Material:
	if k <= 0 or not base is StandardMaterial3D:
		return base
	var key := "%d:%d" % [base.get_instance_id(), k]
	if not _tint_cache.has(key):
		var m := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
		m.albedo_color = m.albedo_color * (RUBBLE_TINTS[k % RUBBLE_TINTS.size()] as Color)
		_tint_cache[key] = m
	return _tint_cache[key]

## Drobny gruz przy podstawie: `count` kamyków (bryły skały w skali 5–10 cm) w MultiMesh — jedno wywołanie rysowania na kształt.
func _rubble_gravel(parent: Node3D, rng: RandomNumberGenerator, count: int, half_w: float, y0: float, z_min: float, z_max: float) -> void:
	var rocks := _fracture_meshes("rubble")
	if rocks.is_empty():
		return
	var per := ceili(float(count) / 3.0)
	for k in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = rocks[k % rocks.size()]
		mm.instance_count = per
		for i in per:
			var bs := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)).scaled(Vector3.ONE * rng.randf_range(0.18, 0.34))
			mm.set_instance_transform(i, Transform3D(bs, Vector3(rng.randf_range(-half_w, half_w), y0 + 0.03, rng.randf_range(z_min, z_max))))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Gravel%d" % k
		mmi.multimesh = mm
		mmi.layers = LAYER_WORLD
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)

## Zestaw zawału wg stropu nad strefą (`feet` — stopy przegrody w px, `rows` — wysokość w kaflach): skała i ziemia („#”) — kopalnia
## (skalny blok, deski okładziny, ziemia), inaczej budynek (płyta betonu na prętach, cegły).
func _cave_set(feet: Vector2, rows: int) -> String:
	var r := int(roundf(feet.y / 16.0)) - rows - 1
	var c := int(floorf(feet.x / 16.0))
	if r >= 0 and r < _rows.size() and c >= 0 and c < String(_rows[r]).length() and String(_rows[r])[c] == "#":
		return "mine"
	return "concrete"

## Wariant zawału strefy `zone` (`tools/rubble_pile_gen.py`: 0 — górna krawędź płyty przechylona w prawo, 1 — w lewo): z dala od
## stempla, który ją trzymał — jego koniec płyty opadł na podłogę, drugi brzeg został przy stropie. Bez stempla — 0.
func _cave_variant(zone: Node2D) -> int:
	for sp in get_tree().get_nodes_in_group("supports"):
		if String(sp.get("wall_name")) == String(zone.name) and sp is Node2D:
			return 0 if (sp as Node2D).global_position.x < zone.global_position.x else 1
	return 0

## Ziarno układu zawału z położenia przegrody na osi x — to samo przy zawale i w resztkach po odkopaniu (wariant kupy).
static func _cave_seed(x_m: float) -> int:
	return absi(int(roundf(x_m * 100.0)))

## Materiał części zawału z `rubble_pile_*.glb`: beton — `outer` lico (jasny, zwietrzały; gruz w odcieniu `tint`), `inner` przełom,
## `brick` cegły, `rebar` pręty; kopalnia — `rock` / `rock_in` skała (jak strop kopalni), `wood` deski okładziny, `earth` ziemia.
func _pile_mat(id: String, tint: int, wall: bool) -> Material:
	match id:
		"outer":
			return _rubble_slab_mat(false) if wall else _tinted(_rubble_slab_mat(false), tint)
		"brick":
			return _tinted(_rubble_brick_mat(), tint)
		"rebar":
			return _rubble_rebar_mat()
		"rock", "rock_in":
			return _tinted(_rubble_rock_mat(id == "rock_in"), 0 if wall else tint)
		"wood":
			return _prop_mat("plank", 0.9, Color(0.62, 0.5, 0.36))
		"earth":
			return _rubble_earth_mat()
	return _rubble_slab_mat(true) if wall else _tinted(_rubble_slab_mat(true), tint)

## Skała zawału w kopalni: ta sama tekstura co skała podziemi nad nią (`RockMat3D.rock_material`), triplanarna w układzie siatki, bez warstwy
## brudu; przełom (`rock_in`) szarszy. Do 1.7.948 tekstura gruntu z powierzchni — żółta płyta w szarej sztolni.
func _rubble_rock_mat(inner: bool) -> StandardMaterial3D:
	var key := "rock_inner" if inner else "rock_outer"
	if not _tint_cache.has(key):
		var m := (Level3D.make_pbr("dig_rock", 0.6, Color(0.27, 0.27, 0.28), 0.95, 1.0, 1.0, false, "")).duplicate() as StandardMaterial3D
		m.uv1_world_triplanar = false
		m.albedo_color = Color(0.74, 0.70, 0.66) if inner else Color(0.94, 0.87, 0.80)      # ton skały z modeli (`Rockskin3D`) obok
		_tint_cache[key] = m
	return _tint_cache[key]

## Miał pod zawałem w kopalni: drobny żwir w tonie skały.
func _rubble_earth_mat() -> StandardMaterial3D:
	if not _tint_cache.has("earth"):
		var m := (Level3D.make_pbr("dig_gravel", 0.7, Color(0.2, 0.19, 0.18), 1.0, 1.0, 1.0, false, "")).duplicate() as StandardMaterial3D
		m.uv1_world_triplanar = false
		m.albedo_color = Color(0.78, 0.71, 0.63)
		_tint_cache["earth"] = m
	return _tint_cache["earth"]

## Beton zawału (płyta i gruz): zwietrzałe lico (`inner` = false) i świeży przełom; tekstura triplanarna w układzie siatki (jak bryły
## pre-fraktury), bez warstwy zacieków — w świecie to plamy po ~14 m i gruz w jednej wychodził czarny.
func _rubble_slab_mat(inner: bool) -> StandardMaterial3D:
	var key := "slab_inner" if inner else "slab_outer"
	if not _tint_cache.has(key):
		var m := (Level3D.make_pbr("concrete", 0.8, Color(0.3, 0.29, 0.27), 0.95, 1.0, 1.0, false, "")).duplicate() as StandardMaterial3D
		m.uv1_world_triplanar = false
		m.albedo_color = Color(0.82, 0.77, 0.69) if inner else Color(0.95, 0.92, 0.86)
		if inner:
			m.normal_scale = 0.5
		_tint_cache[key] = m
	return _tint_cache[key]

## Cegły w gruzie zawału (obraz docelowy: czerwone cegły między szarym betonem): ten sam beton zabarwiony na wypaloną glinę.
func _rubble_brick_mat() -> StandardMaterial3D:
	if not _tint_cache.has("brick"):
		var m := _rubble_slab_mat(false).duplicate() as StandardMaterial3D
		m.albedo_color = Color(0.72, 0.4, 0.3)
		_tint_cache["brick"] = m
	return _tint_cache["brick"]

## Części zawału z symulacji (`art/items3d/rubble_pile_<zestaw>_r<rzędy>_<wariant>.glb`, `tools/rubble_pile_gen.py`): A_* przed
## odkopaniem, B_* po; materiały gry. Pusty słownik bez pliku albo z `--nomodels3d`.
func _rubble_pile(set_id: String, rows: int, variant: int) -> Dictionary:
	var key := "%s_%d_%d" % [set_id, rows, variant]
	if _pile_cache.has(key):
		return _pile_cache[key]
	var out := {}
	var path := Level3D.MODEL_DIR + "rubble_pile_%s_r%d_%d.glb" % [set_id, rows, variant]
	if ResourceLoader.exists(path) and not "--nomodels3d" in OS.get_cmdline_user_args():
		var inst := (load(path) as PackedScene).instantiate()
		for n in inst.find_children("*", "MeshInstance3D", true, false):
			var nm := String(n.name)
			var tint := 0
			if nm.contains("Fall"):
				tint = ([0, 1, 3] if set_id == "mine" else [0, 2, 3])[int(nm.right(1)) % 3]   # gruz w trzech odcieniach (beton: czysty, zaciek, brud)
			elif nm.contains("Brick"):
				tint = [0, 2][int(nm.right(1)) % 2]              # cegły czyste i przykurzone (ciemny „brud” robił z nich czarne)
			var msh := ((n as MeshInstance3D).mesh as ArrayMesh).duplicate() as ArrayMesh
			for si in msh.get_surface_count():
				var src := msh.surface_get_material(si)
				msh.surface_set_material(si, _pile_mat(String(src.resource_name) if src != null else "inner", tint, nm.contains("Wall")))
			out[nm] = msh
		inst.free()
	_pile_cache[key] = out
	return out

## Zawał do przejścia wysokości `h`: [rzędy gotowego zawału (najbliższe), skala w pionie, wariant `variant`].
static func _pile_pick(h: float, variant: int) -> Array:
	var rows := h / Level3D.T
	var best: int = RUBBLE_PILE_ROWS[0]
	for r in RUBBLE_PILE_ROWS:
		if absf(float(r) - rows) < absf(float(best) - rows):
			best = r
	return [best, rows / float(best), variant % RUBBLE_PILE_VARIANTS]

## Części `names` zawału jako dzieci `parent`: węzeł „Pile” z początkiem układu zawału w `at` (podłoga na osi przegrody), skala w pionie `sy`.
func _pile_parts(parent: Node3D, parts: Dictionary, names: Array, at: Vector3, sy: float) -> void:
	var root := Node3D.new()
	root.name = "Pile"
	root.position = at
	root.scale = Vector3(1.0, sy, 1.0)
	parent.add_child(root)
	for nm in names:
		if not parts.has(nm):
			continue
		var p := MeshInstance3D.new()
		p.name = String(nm)
		p.mesh = parts[nm]
		p.layers = LAYER_WORLD
		if String(nm).contains("Rebar"):
			p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(p)

## Pęknięcia tylnej ściany nad zawałem (obraz docelowy; zostają też po odkopaniu): dekal rzutowany na ścianę tła (świat
## z = −DEPTH_BACK + 0,3), tylko geometria świata — nie płyta ani postacie przed nią. `floor_w` — podłoga na osi przegrody w świecie.
func _cave_cracks(parent: Node3D, floor_w: Vector3, h: float) -> void:
	if _cave_crack_tex == null:
		var path := Decal3D.DECAL_DIR + "d_crack_cave.png"
		if not ResourceLoader.exists(path):
			return
		_cave_crack_tex = load(path) as Texture2D
	var dcl := Decal.new()
	dcl.name = "CaveCracks"
	dcl.texture_albedo = _cave_crack_tex
	dcl.size = Vector3(CAVE_CRACKS_M, 0.8, maxf(CAVE_CRACKS_M, h * 1.05))     # x szerokość, y głębokość rzutu, z wysokość (po obrocie)
	dcl.cull_mask = LAYER_WORLD
	dcl.upper_fade = Decal3D.DECAL_FADE
	dcl.lower_fade = Decal3D.DECAL_FADE
	dcl.rotation.x = PI * 0.5                                  # rzut wzdłuż −Y dekala → w −Z świata (na ścianę tła)
	parent.add_child(dcl)
	dcl.global_position = floor_w + Vector3(0.0, h * 0.55, -Level3D.DEPTH_BACK + 0.3)

## Zawał (D3, BARRIER_FIX_PLAN.md B0): po złamaniu stempla urwał się fragment stropu nad przejściem — górną krawędzią wisi przy
## stropie nad tylną ścianą, dolną opiera się o podłogę i zamyka przejście od podłogi do stropu; u jego stóp to, co odpadło przy
## urwaniu, ułożone symulacją fizyki (każdy kawałek na czymś leży); na tylnej ścianie pęknięcia. Zestaw wg stropu (`set_id`,
## `_cave_set`): budynek — płyta betonu na prętach i cegły; kopalnia — skalny blok, połamane deski okładziny i ziemia. Płyta to
## siatka `mi` (maska uszkodzeń na niej), reszta to dzieci `mi` — odkopanie zabiera je razem, resztki — `_spawn_cave_remains`.
## Bez pliku zawału zostaje bryła.
func _rubble_heap(mi: MeshInstance3D, h: float, front: float, seed: int, set_id: String, variant: int) -> void:
	mi.set_meta("cave_set", set_id)
	mi.set_meta("cave_variant", variant)
	if Heap3D.on(set_id, h):                                    # sztolnia: zator z modelu skały (`heap3d.gd`)
		mi.mesh = Heap3D.mesh("heap")
		mi.material_override = Heap3D.material("heap")
		mi.scale.x = -1.0 if variant == 1 else 1.0
		_heap_wood(mi, "heap", -Heap3D.ORG)
		light_stop(mi, h)
		_cave_cracks(mi, mi.global_position - Vector3(0.0, h * 0.5, mi.global_position.z), h)
		return
	var pick := _pile_pick(h, variant)
	var parts := _rubble_pile(set_id, int(pick[0]), int(pick[2]))
	var wall_z := front - RUBBLE_CORE_BACK                      # początek układu zawału w układzie przegrody
	if parts.has("A_Wall"):
		var key := "%s_%d_%d:%.3f:%.3f" % [set_id, pick[0], pick[2], h, wall_z]
		if not _pile_wall_cache.has(key):
			var src := parts["A_Wall"] as ArrayMesh
			var dst := ArrayMesh.new()
			var xf := Transform3D(Basis.from_scale(Vector3(1.0, float(pick[1]), 1.0)), Vector3(0.0, -h * 0.5, wall_z))
			for si in src.get_surface_count():
				var st := SurfaceTool.new()
				st.append_from(src, si, xf)
				st.commit(dst)
				dst.surface_set_material(dst.get_surface_count() - 1, src.surface_get_material(si))
			_pile_wall_cache[key] = dst
		mi.mesh = _pile_wall_cache[key]
		mi.material_override = null
	_pile_parts(mi, parts, ["A_Rebar", "A_Wood", "A_Earth", "A_Fall0", "A_Fall1", "A_Fall2", "A_Brick0", "A_Brick1"],
		Vector3(0.0, -h * 0.5, wall_z), float(pick[1]))
	light_stop(mi, h)
	_cave_cracks(mi, mi.global_position - Vector3(0.0, h * 0.5, mi.global_position.z), h)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + 3
	_rubble_gravel(mi, rng, RUBBLE_GRAVEL, Level3D.T * 0.9, -h * 0.5, wall_z - 0.3, front + 0.05)

## Połamane drewno obudowy w zawale z modelu (`Heap3D.WOOD`); `at` — podłoga na osi przegrody w układzie `parent`.
func _heap_wood(parent: Node3D, set_name: String, at: Vector3) -> void:
	_prop_part(parent, Heap3D.wood(set_name), at, _timber_mat(SUPPORT_TINT)).name = "HeapWood"

## Czy mapa ma strefę zawału „^” (`level.gd`): jej modele zostają wtedy w pamięci od wczytania mapy.
func _has_rubble_zone() -> bool:
	var defs: Variant = _level.get("_wall_defs") if _level != null else null
	return defs is Array and (defs as Array).any(func(wd: Dictionary) -> bool: return String(wd["material"]) == "rubble")

## Zasypane przejście nie przepuszcza światła: niewidoczna przegroda w poprzek korytarza rzuca cień na całą głębokość przekroju. Sama płyta
## opiera się ukosem o strop, więc latarka i lampy świeciły pod nią i przed nią na drugą stronę zawału. Cienka i na osi kafla: gruz po
## stronie światła zostaje oświetlony.
static func light_stop(mi: MeshInstance3D, h: float) -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(0.12, h, Level3D.DEPTH_BACK + Level3D.DEPTH_FRONT)
	var b := MeshInstance3D.new()
	b.name = "LightStop"
	b.mesh = bm
	b.layers = LAYER_WORLD
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	b.position.z = (Level3D.DEPTH_FRONT - Level3D.DEPTH_BACK) * 0.5 - mi.position.z
	mi.add_child(b)

## Po odkopaniu zawału: płyty nie ma — jej płaty leżą płasko za płaszczyzną postaci razem z resztą gruzu (druga symulacja
## w `rubble_pile_*.glb`, części B_*), ze stropu zwisają kikuty prętów (budynek) albo deski okładziny (kopalnia), pęknięcia na tylnej
## ścianie zostają. Węzeł „RubbleRemains” w `_geo` na osi przegrody (`at` = podłoga): odbudowa po wipe'ie go usuwa.
func _spawn_cave_remains(at: Vector3, h: float, seed: int, set_id: String, variant: int) -> void:
	var root := Node3D.new()
	root.name = "RubbleRemains"
	root.position = at
	_geo.add_child(root)
	if Heap3D.on(set_id, h):
		root.scale.x = -1.0 if variant == 1 else 1.0
		_prop_part(root, Heap3D.mesh("heapdug"), Vector3.ZERO, Heap3D.material("heapdug"))
		_heap_wood(root, "heapdug", Vector3.ZERO)
		_cave_cracks(root, root.global_position, h)
		return
	var pick := _pile_pick(h, variant)
	var front := 0.5                                            # płaszczyzna przegrody w świecie
	_pile_parts(root, _rubble_pile(set_id, int(pick[0]), int(pick[2])),
		["B_Rebar", "B_Wood", "B_Earth", "B_Fall0", "B_Fall1", "B_Fall2", "B_Brick0", "B_Brick1"],
		Vector3(0.0, 0.0, front - RUBBLE_CORE_BACK), float(pick[1]))
	_cave_cracks(root, root.global_position, h)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + 17
	_rubble_gravel(root, rng, RUBBLE_GRAVEL, Level3D.T * 1.2, 0.0, front - RUBBLE_CORE_BACK - 0.6, 0.2)

const SUPPORT_Z := -0.55                   ## m: oś stempla — za postaciami, przed tylną ścianą tunelu
const SUPPORT_TINT := Color(0.40, 0.355, 0.31)       ## stare drewno kopalniane: szare i zakurzone
const SUPPORT_W := 0.2                     ## m: przekrój belki

## Stempel (D3): pionowa belka do stropu z podciągiem na górze — podciąg sięga nad strefę zawału (`reach` m w stronę przeciwną do `away`),
## bo to ten fragment stropu stempel trzyma. Dzieci: „Beam” (cały, z podciągiem), „Stub” (kikut przy podłodze), „Fallen” (górna część
## leżąca na podłodze po stronie `away`: −1 w lewo, 1 w prawo, z dala od gruzu) i „CapFallen” (podciąg spadł z płytą: jeden koniec
## na podłodze przy stemplu, drugi na gruzie) — złamany pokazuje trzy ostatnie (przełącza `_sync_drawn` wg `intact`).
func _support_model(h: float, away: float, reach := 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Support3D"
	var wood := _timber_mat(SUPPORT_TINT)
	var beam := Node3D.new()
	beam.name = "Beam"
	root.add_child(beam)
	var post := MeshInstance3D.new()
	post.mesh = Timber3D.timber_box(Vector3(SUPPORT_W, h, SUPPORT_W))
	post.material_override = wood
	post.position = Vector3(0.0, h * 0.5, 0.0)
	post.layers = LAYER_WORLD
	beam.add_child(post)
	var cap := MeshInstance3D.new()
	var cap_len := maxf(1.1, reach + 1.0)                          # od 0,5 m za stemplem do 0,5 m za osią strefy zawału
	var cm := Timber3D.timber_box(Vector3(cap_len, 0.14, 0.32))
	cap.mesh = cm
	cap.material_override = wood
	cap.position = Vector3(-away * (cap_len * 0.5 - 0.5) if reach > 0.0 else 0.0, h - 0.07, 0.0)
	cap.layers = LAYER_WORLD
	beam.add_child(cap)
	var capf := MeshInstance3D.new()
	capf.name = "CapFallen"
	capf.mesh = cm
	capf.material_override = wood
	capf.layers = LAYER_WORLD
	capf.visible = false
	var lift := 0.55 if reach > 0.0 else 0.0                       # koniec nad strefą leży na gruzie
	capf.position = Vector3(cap.position.x, 0.07 + lift * 0.5, 0.15)
	capf.rotation = Vector3(0.0, 0.08 * away, -away * asin(clampf(lift / cap_len, 0.0, 0.9)))
	root.add_child(capf)
	var stub := MeshInstance3D.new()
	var sh := minf(h * 0.3, 0.6)                                   # kikut do kolan, nie do pasa — inaczej wygląda jak cały stempel
	stub.mesh = Timber3D.timber_broken(Vector3(SUPPORT_W, sh, SUPPORT_W), 5)
	stub.material_override = wood
	stub.name = "Stub"
	stub.position = Vector3(0.0, sh * 0.5, 0.0)
	stub.rotation = Vector3(0.0, 0.0, -0.12 * away)
	stub.layers = LAYER_WORLD
	stub.visible = false
	root.add_child(stub)
	var fallen := MeshInstance3D.new()
	fallen.mesh = Timber3D.timber_broken(Vector3(SUPPORT_W, h - sh, SUPPORT_W), 6)
	fallen.material_override = wood
	fallen.name = "Fallen"
	fallen.position = Vector3(away * (h - sh) * 0.45, SUPPORT_W * 0.5 + 0.02, 0.2)    # leży po stronie przejścia (`away`), nie w gruzie
	fallen.rotation = Vector3(0.0, 0.25 * away, PI * 0.5 + 0.05 * away)
	fallen.layers = LAYER_WORLD
	fallen.visible = false
	root.add_child(fallen)
	return root

## Przegrody w poprzek korytarza (BARRIER_FIX_PLAN.md B2): deski `%` / `:` i kratka `+` zamykają drogę, więc stoją w płaszczyźnie poprzecznej
## do niej (y–z) na środku kafla, na całą głębokość od ściany tła (−DEPTH_BACK) do przodu brył (DEPTH_FRONT) i od podłogi do stropu; bryła
## pod spodem jest przezroczysta. Kamera widzi przód konstrukcji i, z perspektywy, lico od strony gracza. Stany liczy każdy peer z HP
## i plam, które przychodzą z serwera; zerwane deski, odgięte skrzydło i wypadające śruby są tylko w widoku (bez fizyki symulacji).
const BAR_POST := 0.12                      ## m: przekrój słupka barykady
const BAR_BOARD_T := 0.04                   ## m: grubość deski
const BAR_POST_MID := 0.36                  ## środkowy słupek: ułamek głębokości od ściany tła (świat z ≈ −1,1 — za drogą postaci)
const GRATE_CELL := 0.1                     ## m: oczko kratki
const GRATE_FW := 0.06                      ## m: kątownik ramy kratki
const GRATE_SWING := 0.55                   ## rad: skrzydło wyrwane z przodu, odgięte na zawiasach ku stronie ciosów
const GRATE_DROOP := 0.07                   ## rad: opadnięcie przedniego brzegu wyrwanego skrzydła
const GRATE_DENT := 0.15                    ## m: wgięcie płaskowników w miejscu ciosu (od stanu „wgięta”)
const GRATE_SPRUNG := 0.08                  ## rad: skrzydło wgięte — przedni brzeg po wypadnięciu rygla lekko odstaje od ramy

var _orbit_arg := Vector2(NAN, NAN)
## Dev `--shotorbit=YAW,PITCH` (stopnie): kamera świata z ukosa na środek kadru — zrzuty konstrukcji w głąb sceny (`_sync_camera`).
func _shot_orbit() -> Vector2:
	if is_nan(_orbit_arg.x):
		_orbit_arg = Vector2.INF
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--shotorbit="):
				var p := a.substr("--shotorbit=".length()).split(",")
				_orbit_arg = Vector2(float(p[0]), float(p[1]) if p.size() > 1 else 15.0)
	return _orbit_arg

## Połowa głębokości korytarza: przegroda sięga od −tyle do +tyle w układzie swojej bryły.
static func _bar_half() -> float:
	return (Level3D.DEPTH_BACK + Level3D.DEPTH_FRONT) * 0.5

## Strona (−1 / +1 w x), z której idą ciosy albo przybito deski: najbliższy gracz w widoku; bez graczy — z nazwy przegrody.
func _bar_side(n: Node2D) -> float:
	var best := INF
	var s := 0.0
	if _players != null:
		for p in _players.get_children():
			if p is Node2D and (p as Node2D).visible:
				var dx := (p as Node2D).global_position.x - n.global_position.x
				if absf(dx) < best and absf(dx) > 0.5:
					best = absf(dx)
					s = signf(dx)
	if s != 0.0 and best < 400.0:
		return s
	return -1.0 if absi(String(n.name).hash()) % 2 == 0 else 1.0

var _nail_m: StandardMaterial3D = null
func _nail_mat() -> StandardMaterial3D:
	if _nail_m == null:
		_nail_m = StandardMaterial3D.new()
		_nail_m.albedo_color = Color(0.2, 0.18, 0.16)
		_nail_m.metallic = 0.8
		_nail_m.roughness = 0.55
	return _nail_m

## Deska wzdłuż korytarza (oś z): siatka długością w x, obrócona o 90° wokół y — słoje idą wzdłuż deski, lico deski patrzy w ±x.
## Każda deska z innego kawałka tekstury (`Timber3D.timber_piece`); do 1.7.930 były to klepki podłogi `plank` na pudle.
func _bar_board(parent: Node3D, nm: String, len: float, bh: float, at: Vector3, tilt: float, mat: Material) -> MeshInstance3D:
	var bi := _prop_part(parent, Timber3D.timber_piece(Vector3(len, bh, BAR_BOARD_T), (String(parent.name) + nm).hash()), at, mat)
	bi.set_meta("len", len)
	bi.name = nm
	bi.basis = Basis(Vector3.RIGHT, tilt) * Basis(Vector3.UP, PI * 0.5)
	bi.set_meta("rest", bi.transform)
	return bi

## Gwoździe deski w miejscach słupków (`post_z` w układzie przegrody), po dwa łebki na słupek, na licu od strony `side`.
## Meta „post” — numer słupka (0 przedni): zerwana deska zostaje na gwoździach przedniego.
func _bar_nails(bi: MeshInstance3D, bh: float, post_z: Array, side: float, rng: RandomNumberGenerator) -> void:
	var nm := CylinderMesh.new()
	nm.top_radius = 0.012
	nm.bottom_radius = 0.012
	nm.height = 0.006
	nm.radial_segments = 8
	nm.rings = 1
	for i in post_z.size():
		for j in 2:
			var lx := -(float(post_z[i]) - bi.position.z)              # z przegrody → x deski (obrót o +90° wokół y: x → −z)
			var nl := _prop_part(bi, nm, Vector3(lx + rng.randf_range(-0.02, 0.02), (float(j) - 0.5) * bh * 0.45, side * (BAR_BOARD_T * 0.5 + 0.002)), _nail_mat())
			nl.name = "Nail%d_%d" % [i, j]
			nl.rotation.x = PI * 0.5
			nl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			nl.set_meta("post", i)

## Barykada: trzy słupki zaklinowane między podłogą a stropem (przód, środek za drogą postaci, przy ścianie tła), deski wzdłuż korytarza
## przybite do nich od strony `side` (lico; w otworze `:` od strony gracza, który przybija), gwoździe na każdym słupku, w zabitej barykadzie
## `%` dwa zastrzały „Z” na licu. Każda deska trochę inna (wysokość, odcień, skos, długość) — ciąg z nazwy, u wszystkich ten sam.
## Deski dostają nakładkę uszkodzeń na lico (`_overlay_parts`: maska 2D na pasie wokół drogi postaci — dziury na wylot z D2).
func _barricade(mi: MeshInstance3D, h: float, n: Node2D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(String(n.name).hash())
	var side := _bar_side(n)
	var zf := _bar_half()
	var zb := -zf
	var post_z := [zf - 0.09, zb + (zf - zb) * BAR_POST_MID, zb + 0.08]
	var post_m := Timber3D.timber_material(Color(0.55, 0.46, 0.36), "")
	for i in post_z.size():
		var pm := Timber3D.timber_piece(Vector3(BAR_POST, h, BAR_POST), hash([String(n.name), i]))
		_prop_part(mi, pm, Vector3(0.0, 0.0, float(post_z[i])), post_m).name = "Stud%d" % i
	var x := side * (BAR_POST * 0.5 + BAR_BOARD_T * 0.5)
	var y := -h * 0.5 + rng.randf_range(0.03, 0.08)
	var k := 0
	while y < h * 0.5 - 0.12:
		var bh := minf(rng.randf_range(0.17, 0.26), h * 0.5 - y)
		var len := zf * 2.0 - rng.randf_range(0.0, 0.18)
		var bi := _bar_board(mi, "Board%d" % k, len, bh, Vector3(x, y + bh * 0.5, rng.randf_range(-0.06, 0.06)), rng.randf_range(-0.03, 0.03),
			_timber_mat(Color(0.62, 0.52, 0.4).lerp(Color(0.85, 0.72, 0.55), rng.randf())))
		bi.set_meta("dmg_part", true)
		_bar_nails(bi, bh, post_z, side, rng)
		y += bh + rng.randf_range(0.025, 0.07)
		k += 1
	if String(n.name).begins_with("Planks"):                     # zastrzały w każdym przęśle: od dołu przy przodzie ku górze w głąb
		for b in 2:
			var z0 := float(post_z[b])
			var z1 := float(post_z[b + 1])
			var dy := h - 0.3
			var br := _bar_board(mi, "Brace%d" % b, sqrt((z1 - z0) * (z1 - z0) + dy * dy), 0.15,
				Vector3(side * (BAR_POST * 0.5 + BAR_BOARD_T + 0.02), 0.0, (z0 + z1) * 0.5), 0.0, _timber_mat(Color(0.5, 0.42, 0.32)))
			br.basis = Basis(Vector3.RIGHT, atan2(dy, z0 - z1)) * Basis(Vector3.UP, PI * 0.5)
			br.set_meta("rest", br.transform)
	mi.set_meta("post_z", post_z)
	mi.set_meta("bar_side", side)

## Zerwana deska: połowa desek (z nazwy, u wszystkich ta sama) zostaje na gwoździach przedniego słupka i wisi tylnym końcem w dół (nie schodzi
## pod podłogę — kąt z wysokości gwoździa), reszta odpada. Zwraca, czy deska wisi.
func _tear_board(bi: MeshInstance3D, h: float, front_z: float) -> bool:
	var hs := absi((String(bi.get_parent().name) + String(bi.name)).hash())
	if hs % 5 >= 3:
		return false
	var rest: Transform3D = bi.get_meta("rest")
	var len := float(bi.get_meta("len"))
	var p := Vector3(rest.origin.x, rest.origin.y, front_z)
	var a := minf(1.3, asin(clampf((p.y + h * 0.5 - 0.05) / maxf(len - 0.1, 0.1), 0.0, 1.0)))
	var r := Basis(Vector3.RIGHT, -a) * Basis(Vector3.FORWARD, float(hs % 7 - 3) * 0.02)
	bi.transform = Transform3D(r * rest.basis, p + r * (rest.origin - p))
	bi.set_meta("hang", true)
	for c in bi.get_children():
		if c.has_meta("post"):
			(c as Node3D).visible = int(c.get_meta("post")) == 0          # gwoździe środkowego i tylnego słupka wyrwane razem z deską
	return true

func _untear_board(bi: MeshInstance3D) -> void:
	if bi.has_meta("hang"):
		bi.transform = bi.get_meta("rest")
		bi.remove_meta("hang")
		for c in bi.get_children():
			(c as Node3D).visible = true

## Barykada (DESTRUCTION_PLAN.md D2b, B2; SHOOT_DESTRUCTION_PLAN.md S2): deska stoi, póki stoi pas przegrody na jej wysokości
## (`breakable.band_mask`, pas = kafel od góry) — obraz = symulacja: tam, gdzie deski brak, w 2D jest szczelina dla wzroku, kul i dźwięku.
## Odłupana deska sypie drzazgą i w połowie przypadków wisi na przednim słupku; zastrzały odpadają przy pierwszym utraconym pasie.
## Przybita na nowo (punkt kontrolny, wipe, barykadowanie) wraca na miejsce.
func _sync_barricade(n: Node2D, mi: MeshInstance3D, h: float) -> void:
	var rows := maxi(int(n.get("rows")), 1)
	var want := int(n.call("band_mask")) if bool(n.call("uses_bands")) else (1 << rows) - 1
	var had := int(mi.get_meta("bands", -1))
	if want == had:
		return
	mi.set_meta("bands", want)
	var full := (1 << rows) - 1
	var front_z := float((mi.get_meta("post_z") as Array)[0])
	for c in mi.get_children():
		var nm := String(c.name)
		if nm.begins_with("Brace"):
			var up := want == full
			if (c as Node3D).visible and not up and had >= 0:
				_board_splinter(n, c as Node3D, h)
			(c as Node3D).visible = up
		elif nm.begins_with("Board"):
			var bi := c as MeshInstance3D
			var rest: Transform3D = bi.get_meta("rest") if bi.has_meta("rest") else bi.transform
			var band := clampi(int((h * 0.5 - rest.origin.y) / h * float(rows)), 0, rows - 1)
			if want & (1 << band):
				_untear_board(bi)
				bi.visible = true
			elif bi.visible and not bi.has_meta("hang"):
				if had >= 0 and had & (1 << band):
					_board_splinter(n, bi, h)
					bi.visible = _tear_board(bi, h, front_z)
				else:
					bi.visible = false

## Drzazga 2D (z modelem pre-fraktury desek) z miejsca odłupanej deski — na drodze postaci, na wysokości deski.
func _board_splinter(n: Node2D, part: Node3D, h: float) -> void:
	var at := Vector2(n.global_position.x, n.global_position.y - (h * 0.5 + part.position.y) / Level3D.PX)
	var b := Vfx.debris(_level, at, Vector2(randf_range(-40.0, 40.0), randf_range(-60.0, -10.0)), Vector2(6, 4), Color(0.42, 0.3, 0.18), 0.1, 3.0)
	if b != null:
		mirror_chunk(b, "planks", 6.0, randi())

## Rozbita barykada: słupki i wiszące deski zostają (węzeł „RubbleBoards” w `_geo`, sprzątany przy odbudowie przegrody jak gruz).
func _spawn_board_remains(mi: MeshInstance3D, h: float) -> void:
	var root := Node3D.new()
	root.name = "RubbleBoards"
	root.position = mi.position - Vector3(0.0, h * 0.5, 0.0)
	_geo.add_child(root)
	var front_z := float((mi.get_meta("post_z", [0.0]) as Array)[0])
	for c in mi.get_children():
		var bi := c as MeshInstance3D
		if bi == null or not bi.visible:
			continue
		if String(c.name).begins_with("Stud"):
			bi.reparent(root, true)
		elif String(c.name).begins_with("Board") and (bi.has_meta("hang") or _tear_board(bi, h, front_z)):
			bi.material_overlay = null
			bi.reparent(root, true)

## Materiały kratki: zardzewiała stal skrzydła (metal + brud „rust”, w układzie części — skrzydło się rusza), ciemniejsze kątowniki, śruby.
func _grate_mats() -> Array:
	var steel := Level3D.make_pbr("metal", 1.6, Color(0.36, 0.3, 0.26), 0.6, 1.0, 0.7, false, "rust").duplicate() as StandardMaterial3D
	steel.uv1_world_triplanar = false
	steel.albedo_color = Color(0.72, 0.5, 0.36)
	var frame := steel.duplicate() as StandardMaterial3D
	frame.albedo_color = Color(0.42, 0.34, 0.3)
	var bolt := steel.duplicate() as StandardMaterial3D
	bolt.albedo_color = Color(0.55, 0.5, 0.46)
	return [steel, frame, bolt]

func _grate_box(parent: Node3D, nm: String, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var bi := _prop_part(parent, b, at, mat)
	bi.name = nm
	return bi

func _grate_bolt_mesh() -> Mesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.016
	c.bottom_radius = 0.016
	c.height = 0.022
	c.radial_segments = 6                               # łeb sześciokątny
	c.rings = 1
	return c

## Skrzydło kratki `pw` (wzdłuż z) × `ph`: oś zawiasów w początku układu (przy ścianie tła), skrzydło w +z. Obrzeże, płaskowniki na sztorc
## w kratkę (oczko GRATE_CELL), trzy zawiasy, śruby: „BoltF*” przy przednim brzegu (rygle do ramy), „BoltT*” u góry, „BoltS*” u dołu.
func _grate_leaf(pw: float, ph: float, mats: Array) -> Node3D:
	var leaf := Node3D.new()
	leaf.name = "Leaf"
	var steel: Material = mats[0]
	var rim := 0.045
	var c := pw * 0.5
	for spec in [["RimB", Vector3(0.012, ph, rim), Vector3(0.0, 0.0, rim * 0.5)], ["RimF", Vector3(0.012, ph, rim), Vector3(0.0, 0.0, pw - rim * 0.5)],
			["RimT", Vector3(0.012, rim, pw), Vector3(0.0, ph * 0.5 - rim * 0.5, c)], ["RimS", Vector3(0.012, rim, pw), Vector3(0.0, -ph * 0.5 + rim * 0.5, c)]]:
		_grate_box(leaf, String(spec[0]), spec[1], spec[2], steel)
	var iw := pw - rim * 2.0
	var ih := ph - rim * 2.0
	var nv := int(round(iw / GRATE_CELL))
	for i in nv - 1:
		_grate_box(leaf, "BarV%d" % i, Vector3(0.032, ih, 0.007), Vector3(0.0, 0.0, rim + iw * float(i + 1) / float(nv)), steel)
	var nh := int(round(ih / GRATE_CELL))
	for j in nh - 1:
		_grate_box(leaf, "BarH%d" % j, Vector3(0.03, 0.007, iw), Vector3(0.0, -ih * 0.5 + ih * float(j + 1) / float(nh), c), steel)
	var bm := _grate_bolt_mesh()
	for k in 3:
		var yy := (float(k) - 1.0) * ph * 0.4
		var hg := _grate_box(leaf, "Hinge%d" % k, Vector3(0.05, 0.12, 0.05), Vector3(0.0, yy, -0.02), mats[1])
		hg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var bf := _prop_part(leaf, bm, Vector3(0.0, yy, pw - rim * 0.5), mats[2])
		bf.name = "BoltF%d" % k
		bf.scale = Vector3(1.0, 1.8, 1.0)                         # śruba przez obrzeże: łeb z obu stron skrzydła
		bf.rotation.z = PI * 0.5
	for k in 2:
		for spec in [["BoltT%d", ph * 0.5 - rim * 0.5], ["BoltS%d", -ph * 0.5 + rim * 0.5]]:
			var b := _prop_part(leaf, bm, Vector3(0.0, float(spec[1]), pw * (0.3 + 0.4 * float(k))), mats[2])
			b.name = String(spec[0]) % k
			b.scale = Vector3(1.0, 1.8, 1.0)
			b.rotation.z = PI * 0.5
	return leaf

## Kratka w niskim otworze kanału: rama z kątowników (przód, tył przy ścianie tła, nadproże, próg) na całą głębokość korytarza, a w niej
## skrzydło na zawiasach przy ścianie tła, przykręcone ryglami z przodu. Za kratką ciemny korytarz kanału; bryła przezroczysta, cień w kratkę.
func _grate(mi: MeshInstance3D, h: float) -> void:
	var mats := _grate_mats()
	var zf := _bar_half()
	var zb := -zf
	var frame := Node3D.new()
	frame.name = "Frame"
	mi.add_child(frame)
	var fw := GRATE_FW
	for spec in [["FrameF", Vector3(0.05, h, fw), Vector3(0.0, 0.0, zf - fw * 0.5)], ["FrameB", Vector3(0.05, h, fw), Vector3(0.0, 0.0, zb + fw * 0.5)],
			["FrameT", Vector3(0.05, fw, zf * 2.0), Vector3(0.0, h * 0.5 - fw * 0.5, 0.0)], ["FrameS", Vector3(0.05, 0.035, zf * 2.0), Vector3(0.0, -h * 0.5 + 0.0175, 0.0)]]:
		_grate_box(frame, String(spec[0]), spec[1], spec[2], mats[1])
	var pw := zf * 2.0 - fw * 1.2
	var ph := h - fw * 1.2
	var leaf := _grate_leaf(pw, ph, mats)
	leaf.position = Vector3(0.0, 0.0, zb + fw * 0.6)
	mi.add_child(leaf)
	mi.set_meta("grate_state", 0)
	mi.set_meta("grate_size", Vector2(pw, ph))

## Stan kratki z HP: 0 cała, 1 wgięta (> 55% HP; płaskowniki wgniecione w miejscu ostatniego ciosu, wypada rygiel najbliżej niego),
## 2 przedni brzeg wyrwany — skrzydło odgięte na zawiasach ku stronie ciosów (`_bar_side`) i opadnięte, rygle i górne śruby wypadły.
## Wypadające śruby spadają na podłogę (`_grate_bolt_fall`). Powrót HP (wipe, punkt kontrolny) prostuje skrzydło i wkręca śruby.
func _sync_grate(n: Node2D, mi: MeshInstance3D, h: float) -> void:
	var frac := float(n.get("hp")) / maxf(float(n.call("max_hp")), 0.001)
	var want := 0 if frac > 0.995 else (1 if frac > 0.55 else 2)
	var had := int(mi.get_meta("grate_state", 0))
	if want == had:
		return
	mi.set_meta("grate_state", want)
	var leaf := mi.get_node_or_null("Leaf") as Node3D
	if leaf == null:
		return
	if want > 0 and not mi.has_meta("grate_side"):
		mi.set_meta("grate_side", _bar_side(n))
	var sx := float(mi.get_meta("grate_side", 1.0))
	leaf.basis = Basis(Vector3.UP, sx * GRATE_SWING) * Basis(Vector3.RIGHT, GRATE_DROOP) if want >= 2 else Basis(Vector3.UP, sx * GRATE_SPRUNG * float(want))
	var dent := Vector2(INF, INF)                                   # miejsce ostatniego ciosu w układzie skrzydła: (z, y), z na drodze postaci
	var sp: PackedFloat32Array = n.get("splats")
	if sp.size() >= 4:
		dent = Vector2(-mi.position.z - leaf.position.z + (sp[sp.size() - 4] - 0.5) * Level3D.T, (0.5 - sp[sp.size() - 3]) * h)
	var near_bolt := "BoltF%d" % (0 if dent.y > 0.4 else (2 if dent.y < -0.4 else 1))
	for c in leaf.get_children():
		var part := c as Node3D
		if not part.has_meta("rest"):
			part.set_meta("rest", part.position)
		var rest: Vector3 = part.get_meta("rest")
		var nm := String(c.name)
		var k := 0.0
		if nm.begins_with("BarV") and want >= 1 and dent.x != INF:      # pionowe płaskowniki najbliżej ciosu wgniecione (wybrzuszenie)
			k = clampf(1.0 - absf(rest.z - dent.x) / 0.6, 0.0, 1.0)
		part.position = rest + Vector3(-sx * GRATE_DENT * k * k, 0.0, 0.0)     # od strony ciosów w głąb kanału
		var out := (want >= 2 and (nm.begins_with("BoltF") or nm.begins_with("BoltT"))) or (want >= 1 and nm == near_bolt)
		if out and part.visible and want > had:
			part.visible = false
			_grate_bolt_fall(part.global_position, mi.global_position.y - h * 0.5)
		elif not out:
			part.visible = true

## Śruba wyrwana z kratki: spada na podłogę i leży kilka sekund (sama geometria 3D, bez fizyki symulacji).
func _grate_bolt_fall(at: Vector3, floor_y: float) -> void:
	var b := MeshInstance3D.new()
	b.mesh = _grate_bolt_mesh()
	b.material_override = _grate_mats()[2]
	b.layers = LAYER_WORLD
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(b)
	b.global_position = at
	var land := Vector3(at.x + randf_range(-0.25, 0.25), floor_y + 0.012, at.z + randf_range(-0.2, 0.2))
	var tw := b.create_tween()
	tw.tween_property(b, "global_position", land, sqrt(maxf(at.y - floor_y, 0.05) / 4.9)).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(b, "rotation", Vector3(randf_range(1.0, 2.0), randf() * TAU, randf_range(-1.0, 1.0)), 0.4)
	tw.tween_interval(8.0)
	tw.tween_callback(b.queue_free)

## Rozbita kratka: rama zostaje w otworze, skrzydło wyrwane z zawiasów leży płasko na podłodze obok niej, po stronie ciosów.
## Węzeł „RubbleGrate” w `_geo`: odbudowa przegrody (wipe, punkt kontrolny) sprząta go razem z gruzem (`_sync_drawn`).
func _spawn_grate_remains(mi: MeshInstance3D, h: float, n: Node2D) -> void:
	var sx := float(mi.get_meta("grate_side", _bar_side(n) if n != null else 1.0))
	var sz: Vector2 = mi.get_meta("grate_size", Vector2(_bar_half() * 2.0, h))
	var root := Node3D.new()
	root.name = "RubbleGrate"
	root.position = mi.position - Vector3(0.0, h * 0.5, 0.0)
	_geo.add_child(root)
	var fr := mi.get_node_or_null("Frame") as Node3D
	if fr != null:
		fr.reparent(root, true)
	var leaf := _grate_leaf(sz.x, sz.y, _grate_mats())
	for c in leaf.get_children():
		if String(c.name).begins_with("BoltF") or String(c.name).begins_with("BoltT"):
			(c as Node3D).visible = false
	root.add_child(leaf)
	# na boku (normalna skrzydła ku górze), wysokość skrzydła wzdłuż x po stronie ciosów, lekko skośnie
	leaf.basis = Basis(Vector3.UP, sx * 0.12) * Basis(Vector3.BACK, -sx * PI * 0.5)
	leaf.position = Vector3(sx * (sz.y * 0.5 + 0.15), 0.03, -_bar_half() + 0.15)

## Nakładka uszkodzeń bryły (`_damage_overlay`) także na jej częściach (deski barykady): ta sama maska, przesunięta o położenie części
## (`offset`), więc plama trafienia leży na desce tam, gdzie padł strzał. Deska w poprzek korytarza (B2) bierze maskę na oba lica: szerokość
## kafla 2D wypada na pasie lica wokół drogi postaci (z = 0), wysokość bez zmian. `keep_own = false` — sama bryła bez nakładki (przezroczysta).
func _overlay_parts(mi: MeshInstance3D, keep_own: bool) -> void:
	var sm := mi.material_overlay as ShaderMaterial
	if sm == null:
		return
	for c in mi.get_children():
		if c is MeshInstance3D and c.has_meta("dmg_part"):
			var part := sm.duplicate() as ShaderMaterial
			part.set_shader_parameter("offset", Vector2(c.position.z + mi.position.z, c.position.y))   # x maski = z deski względem drogi postaci
			part.set_shader_parameter("flip", -1.0)                                                       # oś deski: x → −z przegrody
			part.set_shader_parameter("two_sided", 1.0)
			(c as MeshInstance3D).material_overlay = part
	if not keep_own:
		mi.material_overlay = null

func _spawn_rubble(floor_pos: Vector3, wall_h: float) -> void:
	var rb := _item_model("rubble")
	if rb != null:
		rb.name = "Rubble"
		rb.scale = Vector3(PX, PX, PX)
		rb.position = Vector3(floor_pos.x, floor_pos.y - 0.02, -0.95)
		rb.rotation.y = 0.3
		_geo.add_child(rb)
	var brick := Level3D.make_pbr("wall", Level3D.BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.95, 1.0, 1.0, false, "stone")
	for spec in [[-0.42, 0.34, 0.36, 0.12], [0.36, 0.26, 0.5, -0.1], [-0.1, 0.16, 0.3, 0.05]]:      # x, wysokość, szerokość, obrót
		var bm := BoxMesh.new()
		bm.size = Vector3(float(spec[2]), float(spec[1]), Level3D.DEPTH_BACK * 0.8)
		var mi := MeshInstance3D.new()
		mi.name = "RubbleStub"
		mi.mesh = bm
		mi.material_override = brick
		mi.layers = LAYER_WORLD
		mi.position = Vector3(floor_pos.x + float(spec[0]), floor_pos.y + wall_h - float(spec[1]) * 0.5, -Level3D.DEPTH_BACK * 0.5)
		mi.rotation.z = float(spec[3])
		_geo.add_child(mi)

# ---------------------------------------------------------------- bryły pre-fraktury i gruz (DESTRUCTION_PLAN.md D0)

const RUBBLE_CAP := 32                      ## leżących brył jednego kształtu (12 kształtów cegły → do 384 w kilkunastu wywołaniach rysowania)
const CHUNK_SETTLE_S := 4.0                 ## po tylu sekundach odłamek ląduje w gruzie, nawet jeśli jeszcze się kołysze
const CHUNK_REST_V := 4.0                   ## px/s: wolniej = leży

static var _frac_cache := {}                ## zestaw (materiał) → [Mesh] z `tools/fracture_gen.py`, materiały podmienione
var _rubble := {}                           ## "zestaw:kształt" → [MultiMeshInstance3D, następny indeks, PackedVector3Array pozycji]

## Bryły pre-fraktury materiału `mat_id` (`art/items3d/fracture_<mat_id>.glb`) z materiałami gry: zewnątrz tekstura materiału, w przekroju
## świeży przełom. Tekstura triplanarna w przestrzeni bryły (świat „pływałby” po lecącym odłamku). Pusta lista = brak zestawu.
func _fracture_meshes(mat_id: String) -> Array:
	if mat_id == "door_wood":
		mat_id = "planks"                                     # drzwi drewniane (DESTRUCTION_CONTENT_PLAN.md W1): drzazgi jak z barykady
	if _frac_cache.has(mat_id):
		return _frac_cache[mat_id]
	var out: Array = Heap3D.stones() if mat_id == "rubble" else []      # gruz zawału: odłamki skały z modeli
	if not out.is_empty():
		_frac_cache[mat_id] = out
		return out
	var path := Level3D.MODEL_DIR + "fracture_%s.glb" % ("rock" if mat_id == "rubble" else mat_id)      # gruz zawału: głaz pocięty na kamienie (B0)
	if ResourceLoader.exists(path) and not "--nomodels3d" in OS.get_cmdline_user_args():
		var outer: StandardMaterial3D
		var inner: StandardMaterial3D
		if mat_id == "planks":
			outer = _prop_mat("plank", 0.9, Color(0.78, 0.66, 0.5))           # te same deski co skrzynia (`_make_crate`)
			inner = outer.duplicate() as StandardMaterial3D
			inner.albedo_color = Color(1.45, 1.25, 0.95)        # świeże drewno w złamaniu: jasne, żółtawe
		elif mat_id == "rubble":
			outer = (Level3D.make_pbr("concrete", 0.9, Color(0.24, 0.23, 0.22), 0.95, 1.0, 1.0, false, "")).duplicate() as StandardMaterial3D
			outer.uv1_world_triplanar = false
			outer.albedo_color = Color(0.5, 0.47, 0.43)         # skała stropu: szarobrązowa, ciemniejsza od płyt
			inner = outer.duplicate() as StandardMaterial3D
			inner.albedo_color = Color(0.58, 0.55, 0.5)         # przełom: jaśniejszy, bez brudu
		else:
			outer = (Level3D.make_pbr("wall", Level3D.BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.95, 1.0, 1.0, false, "")).duplicate() as StandardMaterial3D
			outer.uv1_world_triplanar = false
			outer.uv1_scale = Vector3.ONE * Level3D.BRICK_PER_M
			inner = outer.duplicate() as StandardMaterial3D
			inner.albedo_color = Color(1.35, 1.05, 0.9)          # świeży przełom: jaśniejszy i cieplejszy niż ściana z brudem
		inner.normal_scale = 0.5
		var inst := (load(path) as PackedScene).instantiate()
		for n in inst.find_children("chunk_*", "MeshInstance3D", true, false):
			var msh := ((n as MeshInstance3D).mesh as ArrayMesh).duplicate() as ArrayMesh
			for si in msh.get_surface_count():
				var src := msh.surface_get_material(si)
				msh.surface_set_material(si, inner if src != null and String(src.resource_name) == "inner" else outer)
			out.append(msh)
		inst.free()
	_frac_cache[mat_id] = out
	return out

## Wołane z `breakable.crumble`: odłamek ciała `body` jako bryła pre-fraktury (`shape` wybiera kształt z zestawu) o najdłuższym
## wymiarze `sz` px świata; zastępuje ogólną bryłkę z `mirror_debris`. Po wylądowaniu przechodzi do gruzu (`_settle_chunk`).
func mirror_chunk(body: RigidBody2D, mat_id: String, sz: float, shape: int) -> void:
	var meshes := _fracture_meshes(mat_id)
	if meshes.is_empty():
		return                                                # brak zestawu: zostaje bryłka
	var k := shape % meshes.size()
	var msh: Mesh = meshes[k]
	var mi := MeshInstance3D.new()
	mi.mesh = msh
	var sc := sz * PX / maxf(msh.get_aabb().get_longest_axis_size(), 0.001)
	mi.scale = Vector3(sc, sc, sc)
	mi.layers = LAYER_WORLD
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(mi)
	body.modulate = Color(1, 1, 1, 0)
	var id := body.get_instance_id()
	if _casings.has(id) and is_instance_valid(_casings[id][1]):
		(_casings[id][1] as Node).queue_free()
	_casings[id] = [body, mi, randf_range(-0.6, 0.6), float(shape % 7) * 0.9, "%s:%d" % [mat_id, k], Time.get_ticks_msec()]

## Odłamek z pre-fraktury leży (albo leci już `CHUNK_SETTLE_S`): jego bryła przechodzi do `MultiMesh` gruzu (jedno wywołanie rysowania
## na kształt, do `RUBBLE_CAP` — najstarsze znikają), a ciało 2D i model znikają. Gruz żyje z geometrią mapy.
func _settle_chunk(cs: Array) -> void:
	var key := String(cs[4])
	var meshes := _fracture_meshes(key.get_slice(":", 0))
	var r: Array = _rubble.get(key, [])
	if r.is_empty() or not is_instance_valid(r[0]):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[int(key.get_slice(":", 1))]
		mm.instance_count = RUBBLE_CAP
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "RubbleChunks"
		mmi.multimesh = mm
		mmi.layers = LAYER_WORLD
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_geo.add_child(mmi)
		r = [mmi, 0, PackedVector3Array()]
		r[2].resize(RUBBLE_CAP)
		_rubble[key] = r
	var xf := (cs[1] as Node3D).global_transform
	var mmr := (r[0] as MultiMeshInstance3D).multimesh
	var i := int(r[1]) % RUBBLE_CAP
	mmr.set_instance_transform(i, xf)
	(r[2] as PackedVector3Array)[i] = xf.origin
	r[1] = int(r[1]) + 1
	mmr.visible_instance_count = mini(int(r[1]), RUBBLE_CAP)
	(cs[1] as Node).queue_free()
	(cs[0] as Node).queue_free()

var _destr_warm: Node3D = null              ## rozgrzewka rozbicia przed kamerą świata (`_warm_destruction`); null po zejściu planszy
var _destr_warm_frames := 0
var _destr_warm_key := ""

## Pierwsze rozbicie bez przycięcia (--hitchtest --hitchwall: było ok. 100–150 ms): model gruzu wczytany, a bryła pre-fraktury (sama
## i w `MultiMesh`) i gruz narysowane raz tuż przed kamerą świata, w rozmiarze kilku milimetrów — potoki GPU ich materiałów kompilują
## się pod planszą wczytywania. Raz na mapę i materiał; znika z planszą (bez planszy — po kilku klatkach).
func _warm_destruction(mat_id: String) -> void:
	var key := "%s|%s" % [_geo_key, mat_id]
	if _destr_warm_key.contains(key):
		return
	_destr_warm_key += key + ";"
	_destr_warm_root()
	var tiny := Basis.from_scale(Vector3.ONE * 0.004)
	if mat_id == "hitfx":
		# D4: bryłki i drzazgi trafień (cieniowany materiał z kolorem wierzchołków), cieniowany obłoczek pyłu i tekstury śladów po kulach
		# (liczone w GDScript, ok. 2–4 ms każda; w atlasie dekali) — inaczej pierwszy strzał w daną powierzchnię przycina
		for kind in ["chip", "splinter", "shaded", "gore"]:               # ten sam rodzaj węzła co obłoczek (instancje z kolorem), nie zwykła siatka
			var wp := CPUParticles3D.new()
			wp.mesh = _burst_mesh(kind, {"shaded": true})
			wp.amount = 1
			wp.lifetime = 0.5
			wp.initial_velocity_min = 0.0
			wp.initial_velocity_max = 0.0
			wp.gravity = Vector3.ZERO
			wp.scale_amount_min = 0.05
			wp.scale_amount_max = 0.05
			wp.particle_flag_disable_z = kind != "shaded"
			wp.particle_flag_align_y = kind == "gore"
			wp.color_ramp = _fade_gradient() if kind == "shaded" else null
			wp.scale_amount_curve = _chip_scale_curve() if kind != "shaded" else null
			wp.layers = LAYER_ACTORS
			wp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_destr_warm.add_child(wp)
		for kind: String in MothFx.KINDS:                                 # łuski i strzępy zabitej Ćmy: w warstwie świata
			var mp := CPUParticles3D.new()
			mp.mesh = _burst_mesh(kind, {})
			mp.amount = 1
			mp.lifetime = 0.5
			mp.initial_velocity_min = 0.0
			mp.initial_velocity_max = 0.0
			mp.gravity = Vector3.ZERO
			mp.scale_amount_min = 0.002
			mp.scale_amount_max = 0.002
			mp.anim_offset_max = 1.0
			mp.layers = LAYER_WORLD
			mp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_destr_warm.add_child(mp)
		for srf in ["concrete", "dirt", "wood", "metal"]:
			var dcl := Decal.new()
			dcl.texture_albedo = _hole_tex_for(srf)
			dcl.size = Vector3(0.002, 0.002, 0.002)
			_destr_warm.add_child(dcl)
		for nm in ImpactMarks.all_names():                    # tekstury śladów z generatora (E1–E2) trafiają do atlasu dekali pod planszą
			var tx: Dictionary = ImpactMarks.textures(nm)
			if tx.is_empty():
				continue
			var wd := Decal.new()
			wd.texture_albedo = tx["albedo"]
			wd.texture_normal = tx.get("normal")
			wd.texture_orm = tx.get("orm")
			wd.texture_emission = tx.get("emission")
			wd.size = Vector3(0.002, 0.002, 0.002)
			_destr_warm.add_child(wd)
		var wet := StalkerWet.water(1)                        # krople i ślina Stalkera (STALKER_PLAN.md ST5.3)
		wet.multimesh.set_instance_transform(0, Transform3D(tiny, Vector3.ZERO))
		wet.multimesh.set_instance_color(0, StalkerWet.WATER)
		wet.multimesh.visible_instance_count = 1
		wet.layers = LAYER_WORLD
		_destr_warm.add_child(wet)
		# fala krzyku i alarmu, sonar, bańka Podsłuchacza, prześwietlenie skanera: pierwszy krzyk wroga w grze kosztował 20–30 ms klatki
		var xray := _cab_box(_destr_warm, Vector3.ONE, Vector3.ZERO, Pulse3D.make_xray(SCAN_CALM))
		for pm: MeshInstance3D in [Pulse3D.make_wave(true, LAYER_WORLD), Pulse3D.make_wave(false, LAYER_WORLD), Pulse3D.make_shield(LAYER_WORLD), xray]:
			if pm != xray:
				_destr_warm.add_child(pm)
			pm.transform.basis = tiny
			pm.visible = true
		return
	if mat_id == "rubble" and Heap3D.on("mine", Heap3D.ROWS * Level3D.T):      # zawał z modelu: siatki i tekstury w pamięci karty przed pierwszym zawałem
		for hm: Array in Heap3D.warm():
			_prop_part(_destr_warm, hm[0], Vector3(0.0, 0.01, 0.0), hm[1]).transform.basis = tiny
	var meshes := _fracture_meshes(mat_id)
	if not meshes.is_empty():
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[0]
		mi.transform = Transform3D(tiny, Vector3(-0.01, 0.0, 0.0))
		mi.layers = LAYER_WORLD
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_destr_warm.add_child(mi)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[0]
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D(tiny, Vector3(0.01, 0.0, 0.0)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.layers = LAYER_WORLD
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_destr_warm.add_child(mmi)
	if mat_id == "wreck":
		var bx := MeshInstance3D.new()
		bx.mesh = BoxMesh.new()
		bx.material_overlay = _wreck_mat()
		bx.transform = Transform3D(tiny, Vector3(0.0, 0.01, 0.0))
		bx.layers = LAYER_WORLD
		_destr_warm.add_child(bx)
		return
	if mat_id == "vein_fx":
		for n in VeinFx.warm_nodes(LAYER_WORLD):               # fala, znaczniki, plwocina i płyty podłogi Żyły
			n.transform = Transform3D(tiny, Vector3.ZERO)
			_destr_warm.add_child(n)
		return
	if mat_id == "hint":
		# duch kilofa przy wejściu strefy wydobycia (1.7.666): sam shader ducha, bez modeli gruzu
		var gm := ShaderMaterial.new()
		gm.shader = Building3D.DoorHint3D.shader()
		gm.set_shader_parameter("fade", 0.01)
		var gb := MeshInstance3D.new()
		gb.mesh = BoxMesh.new()
		gb.material_override = gm
		gb.transform = Transform3D(tiny, Vector3(0.05, 0.01, 0.0))
		gb.layers = LAYER_WORLD
		gb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_destr_warm.add_child(gb)
		return
	if mat_id.begins_with("door_"):
		# W3: duch narzędzia (wspólny shader z przezroczystością) i osmalone skrzydło po wybuchu — potoki pod planszą, nie przy pierwszym
		# podejściu, odbudowie drzwi ani wysadzeniu
		var hm := ShaderMaterial.new()
		hm.shader = Building3D.DoorHint3D.shader()
		hm.set_shader_parameter("fade", 0.01)
		var mats := Building3D.door_mats()
		var wood := mat_id == "door_wood"                          # deski skrzydła mają inną siatkę (kolor wierzchołków), więc i potok
		for k: int in 2:
			var bx := MeshInstance3D.new()
			bx.mesh = Timber3D.timber_box(Vector3.ONE) if wood and k == 1 else BoxMesh.new()
			bx.material_override = hm if k == 0 else mats["dleaf_burnt" if wood else String(Building3D.DOOR_KEY.get(mat_id.trim_prefix("door_"), "dmetal")) + "_burnt"]
			bx.transform = Transform3D(tiny, Vector3(0.02 * float(k + 1), 0.01, 0.0))
			bx.layers = LAYER_WORLD
			bx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_destr_warm.add_child(bx)
	var rb := _item_model("rubble")
	if rb != null:
		rb.scale = Vector3.ONE * PX * 0.004
		_destr_warm.add_child(rb)

var _warm_kinds: Array = []                 ## rodzaje wrogów czekające na rozgrzewkę pod planszą (level.gd `late_kinds`)
static var _kinds_done := {}                ## rodzaje już rozgrzane w tym uruchomieniu gry (scena, dane skóry i shader zostają w pamięci)

## Wróg rodzaju, którego nie było na mapie od startu, zatrzymywał obraz na 0,05–0,4 s: wczytanie modelu, dane skóry i shader w jednej klatce.
## Pod planszą powstaje po jednym modelu na klatkę, kilkumilimetrowy przed kamerą świata, i znika razem z nią (`_destr_warm_drop`).
## Na końcu, gdy na mapie jest Mimik, także jego przebranie (`MimicDecoy.warm`). True: ta klatka zbudowała model, plansza czeka.
func _warm_next_kind() -> bool:
	while not _warm_kinds.is_empty():
		var k := String(_warm_kinds.pop_front())
		if _kinds_done.has(k) or not Enemy3D.has_model(k):
			continue
		_kinds_done[k] = true
		var e := Enemy3D.new()
		e.life_seed = 87
		if not e.setup(k, k == "stalker"):
			e.free()
			continue
		_set_layer(e, LAYER_WORLD)
		_destr_warm_root().add_child(e)
		e.call("pose", 0.016, "idle", true, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)      # reszta danych powstaje dopiero przy pierwszej pozie
		e.transform.basis = Basis.from_scale(Vector3.ONE * 0.004)
		return true
	return not _mimics.is_empty() and MimicDecoy.warm(self)

func _destr_warm_root() -> Node3D:
	if _destr_warm == null:
		_destr_warm = Node3D.new()
		_destr_warm.name = "DestructionWarm"
		_destr_warm.position = Vector3(0.0, 0.0, -1.6)
		_cam_a.add_child(_destr_warm)
		_destr_warm_frames = 0
	return _destr_warm

func _destr_warm_sync() -> void:
	if _destr_warm == null:
		return
	_destr_warm_frames += 1
	if _destr_warm_frames > 3 and not curtain_up():
		_destr_warm_drop()

func _destr_warm_drop() -> void:
	if _destr_warm != null and is_instance_valid(_destr_warm):
		_destr_warm.queue_free()
	_destr_warm = null

## Ściana odbudowana (wipe, punkt kontrolny): gruz z jej rozbicia (w pasie `half_w` m wokół `x`) znika.
func _clear_rubble_near(x: float, half_w: float) -> void:
	for key in _rubble:
		var r: Array = _rubble[key]
		if not is_instance_valid(r[0]):
			continue
		var mmr := (r[0] as MultiMeshInstance3D).multimesh
		for i in mini(int(r[1]), RUBBLE_CAP):
			var pos: Vector3 = (r[2] as PackedVector3Array)[i]
			if absf(pos.x - x) < half_w:
				mmr.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), pos))
	for id in _casings.keys():                                # bryły jeszcze w ruchu albo przed uśpieniem (do `CHUNK_SETTLE_S`) — też znikają
		var cs: Array = _casings[id]
		if cs.size() > 5 and is_instance_valid(cs[1]) and absf((cs[1] as Node3D).position.x - x) < half_w:
			(cs[1] as Node).queue_free()
			if is_instance_valid(cs[0]):
				(cs[0] as Node).queue_free()
			_casings.erase(id)

# ---------------------------------------------------------------- ogień flar

static var _soft_tex: GradientTexture2D

## Miękka, okrągła plamka do cząsteczek ognia (biały środek → przezroczysty brzeg).
static func _soft() -> Texture2D:
	if _soft_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		_soft_tex = GradientTexture2D.new()
		_soft_tex.gradient = g
		_soft_tex.fill = GradientTexture2D.FILL_RADIAL
		_soft_tex.fill_from = Vector2(0.5, 0.5)
		_soft_tex.fill_to = Vector2(0.5, 0.0)
		_soft_tex.width = 64
		_soft_tex.height = 64
	return _soft_tex

static var _tongue_tex: ImageTexture

## Język ognia: szeroki u dołu, wygięty i ostry u góry. Rozciągnięta plamka `_soft` dawała w pierścieniu ognia gniazda świecące elipsy.
static func _tongue() -> Texture2D:
	if _tongue_tex == null:
		var img := Image.create_empty(32, 80, true, Image.FORMAT_RGBA8)
		for y in 80:
			var v := 1.0 - (y + 0.5) / 80.0                       # 0 u dołu
			var half := 0.40 * sqrt(minf(v / 0.22, 1.0)) * pow(1.0 - v, 0.75) + 0.001
			var mid := 0.5 + 0.16 * sin(v * 6.5) * v
			for x in 32:
				var a := clampf(1.0 - absf((x + 0.5) / 32.0 - mid) / half, 0.0, 1.0)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * (2.0 - a) * smoothstep(0.0, 0.55, v) * (1.0 - 0.35 * v)))
		img.generate_mipmaps()
		_tongue_tex = ImageTexture.create_from_image(img)
	return _tongue_tex

static var _halo_tex: GradientTexture2D

## Poświata żarówki lampy: gaśnie z trzecią potęgą odległości. Plamka `_soft` ma przy brzegu jeszcze ponad połowę jasności i wyraźny kant,
## więc na ścianie za lampą rysowała się jako krążek.
static func _halo() -> Texture2D:
	if _halo_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		for k in range(1, 12):
			g.add_point(float(k) / 12.0, Color(1, 1, 1, pow(1.0 - float(k) / 12.0, 3.0)))
		_halo_tex = GradientTexture2D.new()
		_halo_tex.gradient = g
		_halo_tex.fill = GradientTexture2D.FILL_RADIAL
		_halo_tex.fill_from = Vector2(0.5, 0.5)
		_halo_tex.fill_to = Vector2(0.5, 0.0)
		_halo_tex.width = 128
		_halo_tex.height = 128
	return _halo_tex

func _fire_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	return m

## Ogień flary w 3D: język płomienia z cząsteczek (addytywne, rosną ku górze i gasną), iskry unoszone ciepłem i żarzący się rdzeń.
## `col` — barwa flary, `size` — szerokość płomienia [m]. Światło daje osobno światło 3D z opisu światła flary.
func _make_fire(col: Color, size: float) -> Node3D:
	var root := Node3D.new()
	var hot := col.lerp(Color(1.0, 1.0, 0.9), 0.75)
	var flame := CPUParticles3D.new()
	flame.name = "Flame"
	flame.amount = 34
	flame.lifetime = 0.5
	flame.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(size * 0.5, size * 0.5)
	q.material = _fire_mat()
	flame.mesh = q
	flame.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flame.emission_sphere_radius = size * 0.07
	flame.direction = Vector3.UP
	flame.spread = 9.0
	flame.gravity = Vector3(0.0, size * 4.5, 0.0)
	flame.initial_velocity_min = size * 0.9
	flame.initial_velocity_max = size * 2.0
	flame.scale_amount_min = 0.7
	flame.scale_amount_max = 1.15
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.7))
	sc.add_point(Vector2(0.15, 1.0))
	sc.add_point(Vector2(1.0, 0.08))
	flame.scale_amount_curve = sc
	var ramp := Gradient.new()
	ramp.set_color(0, Color(hot.r, hot.g, hot.b, 0.0))
	ramp.add_point(0.1, Color(hot.r, hot.g, hot.b, 0.5))
	ramp.add_point(0.45, Color(col.r, col.g, col.b, 0.38))
	ramp.set_color(ramp.get_point_count() - 1, Color(col.r * 0.6, col.g * 0.6, col.b * 0.6, 0.0))
	flame.color_ramp = ramp
	flame.layers = LAYER_WORLD
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(flame)
	var sparks := CPUParticles3D.new()
	sparks.name = "Sparks"
	sparks.amount = 16
	sparks.lifetime = 1.3
	sparks.local_coords = false
	var sq := QuadMesh.new()
	sq.size = Vector2(size * 0.14, size * 0.14)
	sq.material = _fire_mat()
	sparks.mesh = sq
	sparks.direction = Vector3.UP
	sparks.spread = 26.0
	sparks.gravity = Vector3(0.0, 0.5, 0.0)
	sparks.initial_velocity_min = size * 2.2
	sparks.initial_velocity_max = size * 4.4
	sparks.damping_min = 0.6
	sparks.damping_max = 1.4
	var sramp := Gradient.new()
	sramp.set_color(0, Color(hot.r, hot.g, hot.b, 1.0))
	sramp.set_color(1, Color(col.r, col.g, col.b, 0.0))
	sparks.color_ramp = sramp
	sparks.layers = LAYER_WORLD
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sparks)
	var core := MeshInstance3D.new()
	core.name = "Core"
	var sm := SphereMesh.new()
	sm.radius = size * 0.06
	sm.height = size * 0.12
	core.mesh = sm
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = Color(hot.r * 1.6, hot.g * 1.6, hot.b * 1.6)
	core.material_override = cm
	core.layers = LAYER_WORLD
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	return root

## Płomień i iskry flar (rzucanych i flary wyjścia) w scenie 3D zamiast rysunku 2D; flara wyjścia ma też pulsujący pierścień strefy na ziemi.
func _sync_fires() -> void:
	for n in get_tree().get_nodes_in_group("flares"):
		if _fires.has(n.get_instance_id()) or not (n is Node2D) or n.is_queued_for_deletion():
			continue
		var f := _make_fire(Color(1.0, 0.45, 0.18), 0.42)
		_world.add_child(f)
		_fires[n.get_instance_id()] = [n, f, "flare", null]
	for n in get_tree().get_nodes_in_group("exit_flares"):
		if _fires.has(n.get_instance_id()) or not (n is Node2D):
			continue
		var col: Color = n.call("_flare_col")
		var f2 := _make_fire(col, 0.85)
		_world.add_child(f2)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.97
		tm.outer_radius = 1.0
		tm.rings = 48
		tm.ring_segments = 6
		ring.mesh = tm
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		rm.albedo_color = col
		ring.material_override = rm
		ring.layers = LAYER_WORLD
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(ring)
		# słup światła nad flarą (znak wyjścia widoczny z daleka), dym i pierścień postępu ewakuacji — odpowiedniki 3D rysunków z exit_flare.gd
		var shaft := _glow_quad(Color(col.r, col.g, col.b, 0.0))
		shaft.name = "Shaft"
		shaft.layers = LAYER_WORLD
		f2.add_child(shaft)
		var smoke := CPUParticles3D.new()
		smoke.name = "Smoke"
		smoke.amount = 14
		smoke.lifetime = 3.0
		smoke.local_coords = false
		var smq := QuadMesh.new()
		smq.size = Vector2(0.5, 0.5)
		var smm := StandardMaterial3D.new()
		smm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		smm.billboard_keep_scale = true
		smm.vertex_color_use_as_albedo = true
		smm.albedo_texture = _soft()
		smq.material = smm
		smoke.mesh = smq
		smoke.direction = Vector3(0.15, 1.0, 0.0)
		smoke.spread = 16.0
		smoke.initial_velocity_min = 0.5
		smoke.initial_velocity_max = 1.1
		smoke.gravity = Vector3(0.1, 0.15, 0.0)
		var ssc := Curve.new()
		ssc.add_point(Vector2(0.0, 0.4))
		ssc.add_point(Vector2(1.0, 1.8))
		smoke.scale_amount_curve = ssc
		var sgr := Gradient.new()
		sgr.set_color(0, Color(0.45, 0.58, 0.46, 0.0))
		sgr.add_point(0.2, Color(0.45, 0.58, 0.46, 0.10))
		sgr.set_color(sgr.get_point_count() - 1, Color(0.4, 0.45, 0.42, 0.0))
		smoke.color_ramp = sgr
		smoke.layers = LAYER_WORLD
		smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f2.add_child(smoke)
		var prog := MeshInstance3D.new()
		prog.name = "Progress"
		prog.mesh = ImmediateMesh.new()
		var pm := StandardMaterial3D.new()
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		pm.cull_mode = BaseMaterial3D.CULL_DISABLED
		pm.vertex_color_use_as_albedo = true
		prog.material_override = pm
		prog.layers = LAYER_WORLD
		prog.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(prog)
		_fires[n.get_instance_id()] = [n, f2, "exit", ring, prog]
	for id in _fires.keys():
		var fr: Array = _fires[id]
		var src_v = fr[0]
		var fire: Node3D = fr[1]
		if not is_instance_valid(src_v) or (src_v as Node).is_queued_for_deletion():
			# źródło zgasło: cząsteczki dopalają się same, potem węzeł znika
			for ch in fire.get_children():
				if ch is CPUParticles3D:
					(ch as CPUParticles3D).emitting = false
				else:
					(ch as Node3D).visible = false
			get_tree().create_timer(1.5).timeout.connect(fire.queue_free)
			if fr[3] is Node and is_instance_valid(fr[3]):
				(fr[3] as Node).queue_free()
			if fr.size() > 4 and is_instance_valid(fr[4]):
				(fr[4] as Node).queue_free()
			_fires.erase(id)
			continue
		var src := src_v as Node2D
		if String(fr[2]) == "flare":
			var tip := src.global_position + Vector2(0.0, -1.0)
			var pv = src.get("_pv")
			if pv != null and is_instance_valid(pv):
				tip = src.global_transform * ((pv as Node2D).position + Vector2(0.0, -ItemsHd.body_wp("flare").y * 0.25).rotated((pv as Node2D).rotation))
			fire.position = Level3D.px_to_m(tip) + Vector3(0.0, 0.0, -0.2)
			# model tuby (z `_sync_items`) ma inne proporcje niż sprite — płomień siedzi na czubku modelu, nie w punkcie wyliczonym ze sprite'a
			if pv != null and is_instance_valid(pv):
				for ch in (pv as Node).get_children():
					if ch is ItemsHd.ItemMark and _items.has(ch.get_instance_id()) and bool(_items[ch.get_instance_id()][5]):
						var tube := _items[ch.get_instance_id()][1] as Node3D
						if fr[3] == null:
							var top := 0.0
							for mn in tube.find_children("*", "MeshInstance3D", true, false):
								var bb := _local_xf(mn as Node3D, tube) * (mn as MeshInstance3D).get_aabb()
								top = maxf(top, bb.position.y + bb.size.y)
							fr[3] = top
						fire.position = tube.global_transform * Vector3(0.0, float(fr[3]), 0.0)
						break
			# ostatnie 3 s: płomień przygasa. Grupa „flares” jest dla AI tylko źródłem światła (ćma, Pijawka, boss) — `life` ma flara z flare.gd,
			# a np. flara z --enemytest to goły Node2D: float(null) sypał błędem skryptu co klatkę i przerywał resztę `_sync_fires`
			var life_v = src.get("life")
			var a := clampf(float(life_v) / 3.0, 0.0, 1.0) if life_v != null else 1.0
			fire.scale = Vector3.ONE * lerpf(0.35, 1.0, a)
			fire.visible = src.is_visible_in_tree() and src.get("held") != true
		else:
			var on: bool = src.get("_active") == true
			fire.visible = on
			for ch in fire.get_children():
				if ch is CPUParticles3D:
					(ch as CPUParticles3D).emitting = on
			var fl := float(src.get("_flick")) if src.get("_flick") != null else 1.0
			fire.position = Level3D.px_to_m(src.global_position + Vector2(0.0, -13.0)) + Vector3(0.0, 0.0, 0.05)
			fire.scale = Vector3.ONE * lerpf(0.8, 1.15, clampf(fl, 0.7, 1.2) - 0.2)
			var ring := fr[3] as MeshInstance3D
			ring.visible = on
			if on:
				var m_v = src.get("_m")
				var rx := (float(m_v.EXIT_RADIUS_X) if m_v != null else 40.0) * PX
				var ph := fmod(_life, 2.2) / 2.2
				var r := lerpf(0.4, rx + 0.3, ph)
				ring.position = Level3D.px_to_m(src.global_position) + Vector3(0.0, 0.03, 0.0)
				ring.scale = Vector3(r, 1.0, r * 0.55)
				(ring.material_override as StandardMaterial3D).albedo_color.a = 0.5 * (1.0 - ph)
			var fcol: Color = src.call("_flare_col")
			var shaft := fire.get_node("Shaft") as MeshInstance3D
			var sh_h := 9.0 * fl
			_span_quad(shaft, Vector3(0.0, 0.2, -0.1), Vector3(0.0, sh_h, -0.1), 1.5)
			(shaft.material_override as StandardMaterial3D).albedo_color = Color(fcol.r, fcol.g, fcol.b, 0.10 * fl if Settings.quality_idx >= 1 else 0.0)
			var fsm := fire.get_node("Smoke") as CPUParticles3D
			fsm.emitting = on and Settings.quality_idx >= 1
			fsm.gravity = Vector3(0.1, 0.15, 0.0) + _wind_at(src.global_position)      # dym znosi wiatr pogody (W3), pod dachem nie
			# pierścień postępu ewakuacji na ziemi wokół flary (0 → 360°)
			var pmesh := (fr[4] as MeshInstance3D).mesh as ImmediateMesh
			(fr[4] as MeshInstance3D).visible = on
			(fr[4] as MeshInstance3D).position = Level3D.px_to_m(src.global_position) + Vector3(0.0, 0.04, 0.0)
			pmesh.clear_surfaces()
			var m_p = src.get("_m")
			var pr := clampf(float(m_p.extract_progress), 0.0, 1.0) if m_p != null else 0.0
			var inside_n := 0
			for hp in src.call("_humans"):
				if not hp.dead and bool(src.call("_inside", hp)):
					inside_n += 1
			if on and (pr > 0.001 or inside_n > 0):
				var r0 := 14.0 * PX
				var hot := fcol.lerp(Color(1, 1, 0.9), 0.55)
				for pass_i in 2:                                   # 0: blady pełny okrąg, 1: jasny łuk postępu
					var frac := 1.0 if pass_i == 0 else pr
					if frac <= 0.001:
						continue
					var cc := Color(fcol.r, fcol.g, fcol.b, 0.16) if pass_i == 0 else Color(hot.r, hot.g, hot.b, 0.95)
					var w := 0.09 if pass_i == 0 else 0.10
					pmesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
					var segs := maxi(3, int(64.0 * frac))
					for si in segs + 1:
						var ang := -PI * 0.5 + TAU * frac * float(si) / float(segs)
						var dirv := Vector3(cos(ang), 0.0, sin(ang) * 0.55)
						pmesh.surface_set_color(cc)
						pmesh.surface_add_vertex(dirv * (r0 - w))
						pmesh.surface_set_color(cc)
						pmesh.surface_add_vertex(dirv * (r0 + w))
					pmesh.surface_end()

# ---------------------------------------------------------------- efekty strzału

## Addytywna płaszczyzna z miękką plamką (nie billboard): do języków ognia, smug i promieni rozciąganych wzdłuż kierunku.
func _glow_quad(col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = _soft()
	m.albedo_color = col
	mi.material_override = m
	mi.layers = LAYER_ACTORS
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Ustawia płaszczyznę `mi` jako pas od `a` do `b` (świat 3D) o szerokości `w`, zwróconą do kamery (kamera patrzy wzdłuż −Z).
func _span_quad(mi: MeshInstance3D, a: Vector3, b: Vector3, w: float) -> void:
	var d := b - a
	var len := maxf(d.length(), 0.001)
	mi.position = (a + b) * 0.5
	mi.basis = Basis(d / len * len, Vector3(-d.y, d.x, 0.0).normalized() * w, Vector3(0, 0, 1))

## Falowanie powietrza nad gorącą lufą (GUNSMITH_PLAN §5.5): pas nad lufą przesuwa obraz za sobą (tekstura ekranu) drobną, płynącą falą.
## UV.y = 0 u góry pasa, 1 przy lufie; `k` = siła (0..1) z temperatury lufy. Pas jest na warstwie świata: obraz graczy (VpActors) ma puste,
## przezroczyste tło, więc do 1.7.1071 falowała tam pustka zamiast ściany za lufą.
const HAZE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float k = 0.0;
void fragment() {
	float fx = smoothstep(0.0, 0.2, UV.x) * smoothstep(1.0, 0.8, UV.x);
	float fy = smoothstep(0.0, 0.55, UV.y) * smoothstep(1.0, 0.85, UV.y);
	float a = fx * fy * k;
	float t = TIME;
	// fala dłuższa niż kilka pikseli pasa (ok. 30 × 15 px w 1080p): gęstsza daje ziarno zamiast drgania
	vec2 off = vec2(sin(UV.y * 9.0 + t * 9.0 + sin(UV.x * 5.0 - t * 2.0) * 1.2), 0.7 * sin(UV.x * 8.0 + UV.y * 5.0 + t * 7.0)) * 0.0018 * a;
	ALBEDO = texture(screen, SCREEN_UV + off).rgb;
	ALPHA = clamp(a * 4.0, 0.0, 1.0);
}
"""
const HAZE_H := 0.18                       ## m — wysokość pasa falowania nad lufą
const HAZE_LIFT := 0.035                   ## m — pas zaczyna się tyle nad osią lufy (nie zniekształca samej broni)

## Rozbłysk wylotowy, ładowanie broni energetycznej, promień LR-7, płomień miotacza oraz dym i falowanie powietrza nad gorącą lufą
## w scenie 3D — przy lufie modelu broni. Stan czytany z `weapon_view.gd` gracza (`_flash_t`, `w_state`, `w_firing`, `_beam_end`, `flame_on`)
## i z gracza (`w_hot` — temperatura lufy, replikowana).
func _sync_weapon_fx() -> void:
	for p in _rigs.keys():
		if not is_instance_valid(p):
			continue
		var rig: Dictionary = _rigs[p]
		var wv = p.get("view")
		var c3 = p.get("c3d")
		if wv == null or not is_instance_valid(wv) or c3 == null or rig["gun"] == null or not is_instance_valid(rig["gun"]):
			continue
		if not rig.has("wfx"):
			var root := Node3D.new()
			_world.add_child(root)
			var star := _glow_quad(Color.WHITE)                 # jądro rozbłysku (billboard)
			(star.material_override as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			var tongue := _glow_quad(Color.WHITE)               # język ognia wzdłuż lufy
			var cross := _glow_quad(Color.WHITE)                # poprzeczny błysk (gwiazda)
			var charge := _glow_quad(Color.WHITE)
			(charge.material_override as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			var beam_a := _glow_quad(Color.WHITE)               # poświata promienia
			var beam_b := _glow_quad(Color.WHITE)               # rdzeń promienia
			var beam_hit := _glow_quad(Color.WHITE)
			(beam_hit.material_override as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			for n in [star, tongue, cross, charge, beam_a, beam_b, beam_hit]:
				root.add_child(n)
			var flame := CPUParticles3D.new()                    # miotacz: strumień ognia
			flame.emitting = false
			flame.amount = 70
			flame.lifetime = 0.5
			flame.local_coords = false
			var fq := QuadMesh.new()
			fq.size = Vector2(0.34, 0.34)
			fq.material = _fire_mat()
			flame.mesh = fq
			flame.gravity = Vector3(0.0, 0.5, 0.0)
			var fsc := Curve.new()
			fsc.add_point(Vector2(0.0, 0.35))
			fsc.add_point(Vector2(0.6, 1.3))
			fsc.add_point(Vector2(1.0, 1.6))
			flame.scale_amount_curve = fsc
			var fg := Gradient.new()
			fg.set_color(0, Color(1.0, 0.95, 0.65, 0.8))
			fg.add_point(0.4, Color(1.0, 0.5, 0.12, 0.6))
			fg.set_color(fg.get_point_count() - 1, Color(0.25, 0.1, 0.06, 0.0))
			flame.color_ramp = fg
			flame.layers = LAYER_ACTORS
			flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(flame)
			# gorąca lufa: smużki dymu z całej lufy (spalany smar) i falujące nad nią powietrze
			var hsmoke := CPUParticles3D.new()
			hsmoke.emitting = false
			hsmoke.amount = 30
			hsmoke.lifetime = 1.8
			hsmoke.local_coords = false
			hsmoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
			var hq := QuadMesh.new()
			hq.size = Vector2(0.08, 0.08)
			var hm := StandardMaterial3D.new()
			hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			hm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			hm.billboard_keep_scale = true
			hm.vertex_color_use_as_albedo = true
			hm.albedo_texture = _soft()
			hq.material = hm
			hsmoke.mesh = hq
			hsmoke.direction = Vector3(0.0, 1.0, 0.0)
			hsmoke.spread = 14.0
			hsmoke.initial_velocity_min = 0.1
			hsmoke.initial_velocity_max = 0.28
			hsmoke.gravity = Vector3(0.04, 0.14, 0.0)
			var hsc := Curve.new()
			hsc.add_point(Vector2(0.0, 0.5))
			hsc.add_point(Vector2(1.0, 2.6))
			hsmoke.scale_amount_curve = hsc
			var hgr := Gradient.new()
			hgr.set_color(0, Color(0.5, 0.5, 0.52, 0.0))
			hgr.add_point(0.15, Color(0.5, 0.5, 0.52, 0.2))
			hgr.set_color(hgr.get_point_count() - 1, Color(0.42, 0.42, 0.45, 0.0))
			hsmoke.color_ramp = hgr
			hsmoke.layers = LAYER_ACTORS
			hsmoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(hsmoke)
			var haze := MeshInstance3D.new()
			var hzq := QuadMesh.new()
			hzq.size = Vector2.ONE
			haze.mesh = hzq
			var hsh := Shader.new()
			hsh.code = HAZE_SHADER
			var hzm := ShaderMaterial.new()
			hzm.shader = hsh
			haze.material_override = hzm
			haze.layers = LAYER_WORLD
			haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			haze.visible = false
			root.add_child(haze)
			rig["wfx"] = {"root": root, "star": star, "tongue": tongue, "cross": cross, "charge": charge, "beam_a": beam_a, "beam_b": beam_b, "beam_hit": beam_hit,
				"flame": flame, "hsmoke": hsmoke, "haze": haze}
		var fx: Dictionary = rig["wfx"]
		var gun := rig["gun"] as Node3D
		var dead := bool(p.get("dead"))
		var muzzle: Vector3 = gun.global_transform * (c3._gun_info["muzzle"] as Vector3)
		var aim2: Vector2 = p.get("aim_dir")
		var aim := Vector3(aim2.x, -aim2.y, 0.0).normalized()
		var d = wv.Weapons.def(p.get("weapon"))
		# rozbłysk
		var ft := float(wv.get("_flash_t"))
		var on_flash := ft > 0.0 and float(d.flash_size) > 0.0 and not dead and gun.visible
		for k in ["star", "tongue", "cross"]:
			(fx[k] as Node3D).visible = on_flash
		if on_flash:
			var k := clampf(ft / (float(wv.FLASH_TIME) * (1.0 + float(d.flash_size) / 12.0)), 0.0, 1.0)
			var r := float(d.flash_size) * PX * (0.55 + 0.45 * k)
			var col: Color = d.flash_color
			var seed := float(wv.get("_flash_seed"))
			(fx["star"] as Node3D).position = muzzle + aim * r * 0.25
			(fx["star"] as Node3D).scale = Vector3.ONE * r * 1.7
			((fx["star"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.97, 0.85, k)
			_span_quad(fx["tongue"], muzzle, muzzle + aim * r * 2.6, r * 0.9)
			((fx["tongue"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, 0.9 * k)
			var side := Vector3(-aim.y, aim.x, 0.0).rotated(Vector3(0, 0, 1), sin(seed * 7.0) * 0.35)
			_span_quad(fx["cross"], muzzle + aim * r * 0.3 - side * r * 1.1, muzzle + aim * r * 0.3 + side * r * 1.1, r * 0.5)
			((fx["cross"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, 0.7 * k)
		# ładowanie
		var charging := int(p.get("w_state")) == int(wv.Controller.State.CHARGE) and not dead
		(fx["charge"] as Node3D).visible = charging
		if charging:
			var ch := clampf(float(p.get("w_charge")), 0.0, 1.0)
			var tc: Color = d.tracer_color
			(fx["charge"] as Node3D).position = muzzle
			(fx["charge"] as Node3D).scale = Vector3.ONE * (3.0 + 9.0 * ch) * PX * (1.0 + 0.12 * sin(_life * 40.0) * ch)
			((fx["charge"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = Color(lerpf(tc.r, 1.0, ch * 0.6), lerpf(tc.g, 1.0, ch * 0.6), lerpf(tc.b, 1.0, ch * 0.6), 0.4 + 0.6 * ch)
		# promień
		var beaming := bool(p.get("w_firing")) and int(d.kind) == int(wv.WeaponDef.Kind.BEAM) and not dead
		for k in ["beam_a", "beam_b", "beam_hit"]:
			(fx[k] as Node3D).visible = beaming
		if beaming:
			var bc: Color = d.tracer_color
			var end2: Vector2 = wv.get("_beam_end")
			var end3 := Level3D.px_to_m((wv as Node2D).to_global(end2)) + Vector3(0.0, 0.0, muzzle.z)
			var fl := randf_range(0.85, 1.0)
			_span_quad(fx["beam_a"], muzzle, end3, 9.0 * PX)
			((fx["beam_a"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = Color(bc.r, bc.g, bc.b, 0.55 * fl)
			_span_quad(fx["beam_b"], muzzle, end3, 2.6 * PX)
			((fx["beam_b"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = Color(1, 1, 1, 0.95 * fl)
			(fx["beam_hit"] as Node3D).position = end3
			(fx["beam_hit"] as Node3D).scale = Vector3.ONE * 8.0 * PX * fl
			((fx["beam_hit"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = Color(bc.r, bc.g, bc.b, 0.9)
		# płomień miotacza
		var flame3 := fx["flame"] as CPUParticles3D
		var burning: bool = wv.get("flame_on") == true and not dead
		flame3.emitting = burning
		if burning:
			flame3.position = muzzle
			flame3.direction = aim
			flame3.spread = float(wv.get("flame_spread"))
			flame3.initial_velocity_min = 80.0 * PX
			flame3.initial_velocity_max = float(wv.get("flame_vmax")) * PX
			flame3.lifetime = 0.5
		# gorąca lufa: dym od HOT_SMOKE, falowanie powietrza od HOT_HAZE (efekty zależne od jakości; bez nich przy LOW)
		var hot := float(p.get("w_hot")) if p.get("w_hot") != null else 0.0
		var hsm := fx["hsmoke"] as CPUParticles3D
		var haze := fx["haze"] as MeshInstance3D
		var show_hot := not dead and gun.visible and Settings.quality_idx >= 1
		var smoking := show_hot and hot > float(wv.Controller.HOT_SMOKE)
		hsm.emitting = smoking
		var rear: Vector3 = gun.global_transform * (c3._gun_info["rear"] as Vector3)
		if smoking:
			var s := clampf((hot - float(wv.Controller.HOT_SMOKE)) / (1.0 - float(wv.Controller.HOT_SMOKE)), 0.0, 1.0)
			hsm.position = muzzle
			var pts := PackedVector3Array()
			for t in [0.0, 0.2, 0.4, 0.55]:
				pts.append((rear - muzzle) * float(t))         # przód lufy (od wylotu do połowy broni) — tam lufa nie jest zakryta łożem
			hsm.emission_points = pts
			hsm.color = Color(1.0, 1.0, 1.0, 0.35 + 0.65 * s)
		var hazing := show_hot and hot > float(wv.Controller.HOT_HAZE)
		haze.visible = hazing
		if hazing:
			var hk := clampf((hot - float(wv.Controller.HOT_HAZE)) / (1.0 - float(wv.Controller.HOT_HAZE)), 0.0, 1.0)
			var a3 := rear.lerp(muzzle, 0.35)
			var dv := muzzle - a3
			haze.position = (a3 + muzzle) * 0.5 + Vector3(0.0, HAZE_LIFT + HAZE_H * 0.5, 0.0)
			haze.basis = Basis(Vector3(dv.x, dv.y, 0.0), Vector3(0.0, HAZE_H, 0.0), Vector3(0.0, 0.0, 1.0))
			(haze.material_override as ShaderMaterial).set_shader_parameter("k", 0.35 + 0.65 * hk)

## Wołane z `Vfx.streak`: smuga pocisku / szyny jako dwa addytywne pasy (poświata i rdzeń), gasnące przez `life` s.
func mirror_streak(a: Vector2, b: Vector2, color: Color, width: float, life: float) -> void:
	var a3 := Level3D.px_to_m(a) + Vector3(0.0, 0.0, 0.3)
	var b3 := Level3D.px_to_m(b) + Vector3(0.0, 0.0, 0.3)
	var halo := _glow_quad(Color(color.r, color.g, color.b, 0.6))
	var core := _glow_quad(Color(1, 1, 1, 0.95))
	_world.add_child(halo)
	_world.add_child(core)
	_span_quad(halo, a3, b3, width * 3.4 * PX)
	_span_quad(core, a3, b3, maxf(width * 0.9, 1.0) * PX)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(halo.material_override, "albedo_color:a", 0.0, life)
	tw.tween_property(core.material_override, "albedo_color:a", 0.0, life)
	tw.chain().tween_callback(halo.queue_free)
	tw.tween_callback(core.queue_free)

## Szerokość smugi szybkiej kuli [m]: (poświata, rdzeń) — kula i śrucina.
const TRACE_W := Vector2(0.22, 0.055)
const TRACE_W_PELLET := Vector2(0.13, 0.034)
const ROCKET_W := Vector2(0.15, 0.05)                      ## płomień mikrorakiety (FALCON-6) [m]: (poświata, rdzeń)
static var _tracer_tex: Texture2D

## Tekstura smugi: wzdłuż (u) od przezroczystego ogona do jasnej głowy z zaokrąglonym czołem, w poprzek (v) miękki profil.
static func _tracer_texture() -> Texture2D:
	if _tracer_tex == null:
		var img := Image.create(64, 16, false, Image.FORMAT_RGBA8)
		for x in 64:
			var u := (float(x) + 0.5) / 64.0
			var along := pow(u, 1.6) * (1.0 - smoothstep(0.9, 1.0, u) * 0.85)
			for y in 16:
				var v := ((float(y) + 0.5) / 16.0 - 0.5) / 0.5
				img.set_pixel(x, y, Color(1, 1, 1, along * exp(-v * v * 3.2)))
		_tracer_tex = ImageTexture.create_from_image(img)
	return _tracer_tex

## Pas smugi (addytywny, jak `_glow_quad`, ale z teksturą ogon → głowa; `_span_quad` kładzie oś U wzdłuż lotu).
func _trace_quad(col: Color) -> MeshInstance3D:
	var mi := _glow_quad(col)
	(mi.material_override as StandardMaterial3D).albedo_texture = _tracer_texture()
	mi.layers = LAYER_ACTORS
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Wołane z `Vfx.trace`: ostatni odcinek lotu szybkiej kuli (trafienie, ściana, koniec zasięgu) dogasa przez `life` s zamiast zniknąć w klatce.
func mirror_trace(a: Vector2, b: Vector2, color: Color, pellet: bool, life: float) -> void:
	var w: Vector2 = TRACE_W_PELLET if pellet else TRACE_W
	var halo := _trace_quad(Color(color.r, color.g, color.b, 0.5 if pellet else 0.8))
	var core := _trace_quad(Color(1.0, 0.97, 0.85, 0.85 if pellet else 1.0))
	_world.add_child(halo)
	_world.add_child(core)
	var a3 := Level3D.px_to_m(a) + Vector3(0.0, 0.0, 0.3)
	var b3 := Level3D.px_to_m(b) + Vector3(0.0, 0.0, 0.3)
	_span_quad(halo, a3, b3, w.x)
	_span_quad(core, a3, b3, w.y)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(halo.material_override, "albedo_color:a", 0.0, life)
	tw.tween_property(core.material_override, "albedo_color:a", 0.0, life)
	tw.chain().tween_callback(halo.queue_free)
	tw.tween_callback(core.queue_free)

# ---------------------------------------------------------------- ślady po kulach i osmalenia (od 1.7.312)

const MAX_HOLES := 160                      ## dawny limit (od E1 limit wg jakości: `ImpactMarks.limit`)
const MAX_SCORCH := 24
const HOLE_M := 0.09                        ## średnica śladu po kuli [m]
const MARK_Z := 0.3                         ## głębokość płaszczyzny lotu kul w scenie (jak smugi)
var _holes: Array = []
var _scorches: Array = []
var max_holes := -1                         ## limit śladów po kulach na siłę (pomiar w `--fxtest`); -1 — wg jakości (`ImpactMarks.limit`)
var _hole_pts := PackedVector2Array()       ## punkty śladów z `_holes` (px) — scalanie bliskich (`ImpactMarks.merge_index`)
var _hole_kinds := PackedStringArray()      ## rodzaje śladów z `_holes`
var _pellets := {}                          ## kafel:rodzaj → [czas, liczba, dekale] — śruciny jednego strzału w jednym kaflu (gniazdo śrutu)
var _marks_root: Node3D                     ## rodzic śladów (IMPACT_MARKS_PLAN.md E0): w `_world`, czyszczony przy zmianie mapy i wipe'ie (`clear_marks`)
var _marks_dug := {}                        ## id strefy wydobycia → ślady na jej skale (znikają z wykopanymi komórkami, `_prune_dug_marks`)
static var _hole_tex: Texture2D
static var _scorch_tex: Texture2D

## Tekstura śladu po kuli: ciemny otwór, poszarpany jaśniejszy pierścień odprysku, miękki brzeg.
static func _make_mark_tex(scorch: bool) -> Texture2D:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 87 if scorch else 7
	var bumps: Array = []
	for i in 16:
		bumps.append(rng.randf_range(0.82, 1.18))
	for y in n:
		for x in n:
			var v := Vector2((x + 0.5) / n - 0.5, (y + 0.5) / n - 0.5) * 2.0
			var r := v.length()
			var a := fposmod(v.angle() / TAU, 1.0) * 16.0
			var j := lerpf(bumps[int(a) % 16], bumps[(int(a) + 1) % 16], a - floorf(a))
			var rr := r / j
			var c: Color
			if scorch:
				var k := clampf(1.0 - rr, 0.0, 1.0)
				c = Color(0.02, 0.018, 0.015, clampf(pow(k, 0.45) * 1.15, 0.0, 0.95) * (0.8 + 0.2 * rng.randf()))     # sadza: gęsta w środku, postrzępiony brzeg
			elif rr < 0.28:
				c = Color(0.02, 0.02, 0.02, 1.0)
			elif rr < 0.62:
				c = Color(0.55, 0.52, 0.48, (1.0 - (rr - 0.28) / 0.34) * 0.55)
			else:
				c = Color(0.1, 0.09, 0.08, clampf((1.0 - rr) / 0.38, 0.0, 1.0) * 0.25)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

const HOLE_SIZE := {"dirt": 1.5, "snow": 1.6, "metal": 0.7, "wood": 0.9}   ## mnożnik średnicy śladu po kuli wg powierzchni
static var _hole_texs := {}                 ## rodzaj śladu → tekstura (`_hole_tex_for`)

## Tekstura śladu po kuli dla powierzchni kafla (surfaces.gd); beton i nieznane — dawny krater (`_make_mark_tex`).
static func _hole_tex_for(surface: String) -> Texture2D:
	var kind := surface if surface in ["dirt", "wood", "metal", "snow"] else "concrete"
	if kind == "snow":
		kind = "dirt"
	if _hole_texs.has(kind):
		return _hole_texs[kind]
	var tex: Texture2D
	if kind == "concrete":
		if _hole_tex == null:
			_hole_tex = _make_mark_tex(false)
		tex = _hole_tex
	else:
		var n := 64
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(kind)
		var lobes := 24 if kind == "wood" else 16          # drewno: bardziej poszarpany brzeg
		var bumps: Array = []
		for i in lobes:
			bumps.append(rng.randf_range(0.7, 1.3) if kind == "wood" else rng.randf_range(0.85, 1.15))
		for y in n:
			for x in n:
				var v := Vector2((x + 0.5) / n - 0.5, (y + 0.5) / n - 0.5) * 2.0
				var a := fposmod(v.angle() / TAU, 1.0) * float(lobes)
				var j := lerpf(bumps[int(a) % lobes], bumps[(int(a) + 1) % lobes], a - floorf(a))
				var rr := v.length() / j
				var c := Color(0, 0, 0, 0)
				match kind:
					"dirt":                                   # wbita kula: miękka, ciemna, wilgotna plama bez jasnego pierścienia
						if rr < 1.0:
							c = Color(0.06, 0.045, 0.03, clampf(pow(1.0 - rr, 0.6) * 0.9, 0.0, 0.9) * (0.85 + 0.15 * rng.randf()))
					"wood":                                   # dziura z jasnym przełomem drewna
						if rr < 0.3:
							c = Color(0.03, 0.02, 0.015, 1.0)
						elif rr < 0.66:
							c = Color(0.66, 0.5, 0.32, (1.0 - (rr - 0.3) / 0.36) * 0.8)
						elif rr < 1.0:
							c = Color(0.12, 0.08, 0.05, (1.0 - rr) / 0.34 * 0.3)
					"metal":                                  # wgniecina: ciemny środek, goły metal, rdzawa obwódka
						if rr < 0.22:
							c = Color(0.05, 0.05, 0.055, 1.0)
						elif rr < 0.5:
							c = Color(0.78, 0.77, 0.74, 0.85 - (rr - 0.22) / 0.28 * 0.35)
						elif rr < 1.0:
							c = Color(0.32, 0.16, 0.07, (1.0 - rr) / 0.5 * 0.4)
				img.set_pixel(x, y, c)
		tex = ImageTexture.create_from_image(img)
	_hole_texs[kind] = tex
	return tex

## Decal 3D w punkcie `pos` (px) na powierzchni o normalnej `normal` (2D): rzut wzdłuż −normalnej, tylko na geometrię świata.
## `texs` — tekstury z generatora (`ImpactMarks.textures`: normalna i ORM dają głębię, którą łapie latarka; E1). `along` — kierunek lotu
## (2D): oś X dekala wzdłuż jego rzutu na powierzchnię, a `stretch` wydłuża ślad w tę stronę (owal, rysa); bez niego obrót z punktu.
func _mark(pos: Vector2, normal: Vector2, size_m: float, tex: Texture2D, depth: float, texs := {}, along := Vector2.ZERO, stretch := 1.0) -> Decal:
	var dcl := Decal.new()
	dcl.texture_albedo = texs.get("albedo", tex)
	if texs.has("normal"):
		dcl.texture_normal = texs["normal"]
	if texs.has("orm"):
		dcl.texture_orm = texs["orm"]
	dcl.size = Vector3(size_m * stretch, depth, size_m)
	dcl.cull_mask = LAYER_WORLD
	dcl.upper_fade = Decal3D.DECAL_FADE
	dcl.lower_fade = Decal3D.DECAL_FADE
	dcl.normal_fade = 0.35 if not texs.is_empty() else 0.0     # nie zawija się na sąsiednią ścianę w narożniku
	var up := Vector3(normal.x, -normal.y, 0.0).normalized()
	var side := up.cross(Vector3(0, 0, 1)).normalized()
	var t2 := Vector2(-normal.y, normal.x)                       # styczna w płaszczyźnie gry (2D)
	if along.length() > 0.01 and absf(along.dot(t2)) > 0.01:
		if Vector2(side.x, -side.y).dot(along) < 0.0:
			side = -side                                         # oś X dekala w stronę lotu: wlot rysy z tyłu
		dcl.basis = Basis(side, up, side.cross(up)).orthonormalized()
	else:
		dcl.basis = Basis(side, up, side.cross(up)).orthonormalized().rotated(up, ImpactMarks.spin(pos) if not texs.is_empty() else randf() * TAU)
	dcl.position = Level3D.px_to_m(pos) + Vector3(0.0, 0.0, MARK_Z)
	if _marks_root == null or not is_instance_valid(_marks_root):
		_marks_root = Node3D.new()
		_marks_root.name = "ImpactMarks"
		_world.add_child(_marks_root)
	_marks_root.add_child(dcl)
	_track_dug_mark(dcl, pos, normal)
	return dcl

## Odprysk na czole bryły (IMPACT_MARKS_PLAN.md E1, `ImpactMarks.FRONT_*`): dekal rzutowany od kamery (−Z) na przód kafla trafienia, przy
## krawędzi, w którą weszła kula — dziecko śladu `parent` (znika i gaśnie razem z nim). Tylko kafle z czołem (`FRONT_TILES`) i strefy
## wydobycia; w strefie przekroju czoło to ściana przekroju (`Front3D.LAYER_WALL`, przód na `SHELL_Z`).
func _front_mark(parent: Decal, pos: Vector2, normal: Vector2, size_m: float, texs: Dictionary) -> void:
	if texs.is_empty():
		return
	var under := pos - normal.normalized() * 2.0
	var c := floori(under.x / 16.0)
	var r := floori(under.y / 16.0)
	var tile := String(_level.call("tile_char_at", pos, normal)) if _level != null and _level.has_method("tile_char_at") else ""
	if not (tile in ImpactMarks.FRONT_TILES) and not parent.has_meta("under"):
		return
	var zf := Shell3D.front_z(c, r)
	var f := Decal.new()
	f.texture_albedo = texs["albedo"]
	f.texture_normal = texs.get("normal")
	f.texture_orm = texs.get("orm")
	f.size = Vector3(size_m, 0.3, size_m)
	f.cull_mask = LAYER_WORLD | (Front3D.LAYER_WALL if zf > Level3D.DEPTH_FRONT + 0.01 else 0)
	f.upper_fade = Decal3D.DECAL_FADE
	f.lower_fade = Decal3D.DECAL_FADE
	f.normal_fade = 0.35
	var side := Vector3(1, 0, 0)
	var up := Vector3(0, 0, 1)
	f.basis = Basis(side, up, side.cross(up)).rotated(up, ImpactMarks.spin(pos + Vector2(3, 1)))
	var at := pos - normal.normalized() * (size_m * ImpactMarks.FRONT_IN / PX)
	_marks_root.add_child(f)
	f.global_position = Level3D.px_to_m(at) + Vector3(0.0, 0.0, zf)
	parent.set_meta("front", f)
	parent.tree_exiting.connect(f.queue_free)

## Rodzaj śladu w punkcie: strefa wydobycia — materiał komórki (skała, ziemia, żwir), kafel mapy — wygląd (`ImpactMarks.kind_for`).
func _mark_kind(pos: Vector2, normal: Vector2, surface: String) -> String:
	var under := pos - normal.normalized() * 2.0
	for z in get_tree().get_nodes_in_group("dig_zones"):
		if z.has_method("rect_px") and (z.call("rect_px") as Rect2).has_point(under) and bool(z.call("solid_at_px", under)):
			var m := String(z.call("material_at_px", under))
			return "rock" if m in ["rock", "vein", "ore"] else "dirt"
	var tile := String(_level.call("tile_char_at", pos, normal)) if _level != null and _level.has_method("tile_char_at") else ""
	var ug := bool(_level.call("is_underground", pos)) if _level != null and _level.has_method("is_underground") else false
	return ImpactMarks.kind_for(tile, surface, ug)

func _hole_limit() -> int:
	return max_holes if max_holes > 0 else ImpactMarks.limit(Settings.quality_idx)

## Najstarszy ślad gaśnie przez 1 s i znika (zamiast znikać od razu, także w kadrze).
func _retire_mark(d) -> void:
	if not is_instance_valid(d):
		return
	var tw := (d as Node).create_tween()
	tw.tween_property(d, "modulate:a", 0.0, 1.0)
	var fr = (d as Node).get_meta("front") if (d as Node).has_meta("front") else null
	if fr != null and is_instance_valid(fr):
		tw.parallel().tween_property(fr, "modulate:a", 0.0, 1.0)
	tw.tween_callback((d as Node).queue_free)

## Ślad na skale strefy wydobycia (D5) zapamiętany przy strefie: komórka pod nim może zostać wykopana, a dekal wisiałby w powietrzu albo
## kładł się na nowej ścianie wykopu. Punkt pod śladem: 2 px w głąb powierzchni (jak `level.surface_at_hit`).
func _track_dug_mark(dcl: Decal, pos: Vector2, normal: Vector2) -> void:
	var under := pos - normal.normalized() * 2.0
	for z in get_tree().get_nodes_in_group("dig_zones"):
		if (z as Node2D) != null and z.has_method("rect_px") and (z.call("rect_px") as Rect2).grow(4.0).has_point(under):
			dcl.set_meta("under", under)
			var id: int = z.get_instance_id()
			if not _marks_dug.has(id):
				_marks_dug[id] = []
			(_marks_dug[id] as Array).append(dcl)
			return

## Po przebudowie siatki strefy: ślady, pod którymi nie ma już skały, znikają.
func _prune_dug_marks(z: Node) -> void:
	var lst: Array = _marks_dug.get(z.get_instance_id(), [])
	if lst.is_empty():
		return
	var keep: Array = []
	for d in lst:
		if not is_instance_valid(d):
			continue
		if bool(z.call("solid_at_px", (d as Node).get_meta("under"))):
			keep.append(d)
		else:
			var i := _holes.find(d)
			if i >= 0:
				_holes.remove_at(i)
				_hole_pts.remove_at(i)
				_hole_kinds.remove_at(i)
			_scorches.erase(d)
			(d as Node).queue_free()
	_marks_dug[z.get_instance_id()] = keep

## Wszystkie ślady po kulach i osmalenia znikają (zmiana mapy, wipe, nowa misja; IMPACT_MARKS_PLAN.md E0). Punkt kontrolny bossa ich nie rusza.
func clear_marks() -> void:
	if _marks_root != null and is_instance_valid(_marks_root):
		for ch in _marks_root.get_children():
			ch.queue_free()
	_holes.clear()
	_hole_pts.clear()
	_hole_kinds.clear()
	_pellets.clear()
	_scorches.clear()
	_marks_dug.clear()
	if _damp != null and is_instance_valid(_damp):
		_damp.clear()
	for m in _dropped_mags:
		if is_instance_valid(m["node"]):
			(m["node"] as Node).queue_free()
	_dropped_mags.clear()

## Liczba śladów w scenie (testy): [po kulach, osmalenia].
func marks_count() -> Vector2i:
	return Vector2i(_holes.size(), _scorches.size())

## Wołane z `Vfx.impact`: ślad po kuli w murze, gruncie, blasze (ciecze bez śladu — Vfx tego pilnuje).
## Od D4 ślad zależy od powierzchni (`_hole_tex_for`): beton — krater z jasnym pyłem, ziemia — większa, miękka ciemna plama,
## drewno — ciemna dziura z jasnym, poszarpanym przełomem, blacha — mała wgniecina z gołym metalem i rdzawą obwódką.
## Od E1 (IMPACT_MARKS_PLAN.md): rodzaj z wyglądu kafla (`_mark_kind`), tekstury z generatora z normalną i ORM w 3 wariantach (wariant
## i obrót z punktu), średnica z kalibru (`size`), owal i rysa wg kąta padania (`dir`), śrut — gniazdo zamiast wielu dziurek, seria w jeden
## punkt powiększa stary ślad zamiast dokładać nowe, limit wg jakości, najstarszy gaśnie.
func mark_hit(pos: Vector2, normal: Vector2, surface: String, dir := Vector2.ZERO, size := 1.0) -> void:
	var kind := _mark_kind(pos, normal, surface)
	var inc: Array = ImpactMarks.incidence(dir, normal, kind)
	var graze := bool(inc[1])
	var pellet := size < 0.6
	var texs: Dictionary = ImpactMarks.textures(ImpactMarks.hole_name(kind, graze, false, ImpactMarks.variant(pos, 6)))
	if texs.is_empty():                                             # brak tekstur generatora — dawny ślad
		_push_hole(_mark(pos, normal, HOLE_M * float(HOLE_SIZE.get(surface, 1.0)) * randf_range(0.8, 1.2), _hole_tex_for(surface), 0.12), pos, kind)
		return
	var d_m := ImpactMarks.hole_size(kind, size) * (0.9 + 0.2 * float(ImpactMarks.variant(pos, 5, 1)) / 4.0)
	if pellet and _pellet_mark(pos, normal, kind):
		return
	if not graze and not pellet:
		var mi := ImpactMarks.merge_index(_hole_pts, _hole_kinds, pos, kind, d_m / PX)
		if mi >= 0 and is_instance_valid(_holes[mi]):
			var old := _holes[mi] as Decal
			var base := float(old.get_meta("base", old.size.z))
			var k := minf(ImpactMarks.MERGE_GROW, base * ImpactMarks.MERGE_MAX / maxf(old.size.z, 0.001))
			if k > 1.0:
				old.size = Vector3(old.size.x * k, old.size.y, old.size.z * k)
			return
	var stretch := float(inc[0]) * (1.6 if graze else 1.0)
	var d := _mark(pos, normal, d_m, null, 0.12, texs, dir if (graze or stretch > 1.05) else Vector2.ZERO, minf(stretch, ImpactMarks.STRETCH_MAX))
	d.set_meta("base", d_m)
	_front_mark(d, pos, normal, d_m * ImpactMarks.FRONT_SCALE,
		texs if not graze else ImpactMarks.textures(ImpactMarks.hole_name(kind, false, false, ImpactMarks.variant(pos, 6))))
	_push_hole(d, pos, kind)
	if pellet:
		_pellet_note(pos, kind, d)

func _push_hole(d: Decal, pos: Vector2, kind: String) -> void:
	_holes.append(d)
	_hole_pts.append(pos)
	_hole_kinds.append(kind)
	var lim := _hole_limit()
	while _holes.size() > lim:
		_retire_mark(_holes.pop_front())
		_hole_pts.remove_at(0)
		_hole_kinds.remove_at(0)

func _pellet_key(pos: Vector2, kind: String) -> String:
	return "%d,%d:%s" % [floori(pos.x / 16.0), floori(pos.y / 16.0), kind]

## Śrucina w kafel, w który ten sam strzał trafił już CLUSTER_AT − 1 razy (w 0,12 s): zamiast kolejnej dziurki jedno gniazdo śrutu na
## środku skupienia (pojedyncze dziurki znikają). Gniazdo już jest — śrucina nic nie dokłada. True — ślad załatwiony.
func _pellet_mark(pos: Vector2, normal: Vector2, kind: String) -> bool:
	var now := _life
	for k in _pellets.keys():
		if now - float(_pellets[k][0]) > 0.12:
			_pellets.erase(k)
	var key := _pellet_key(pos, kind)
	if not _pellets.has(key):
		return false
	var e: Array = _pellets[key]
	e[1] = int(e[1]) + 1
	if e[3] != null:
		return true
	if int(e[1]) < ImpactMarks.CLUSTER_AT:
		return false
	var mid := pos
	for it in e[2]:
		mid += it[1] as Vector2
	mid /= float((e[2] as Array).size() + 1)
	for it in e[2]:
		var d = it[0]
		var i := _holes.find(d)
		if i >= 0:
			_holes.remove_at(i)
			_hole_pts.remove_at(i)
			_hole_kinds.remove_at(i)
		if is_instance_valid(d):
			(d as Node).queue_free()
	var texs: Dictionary = ImpactMarks.textures(ImpactMarks.hole_name(kind, false, true, ImpactMarks.variant(mid, 4)))
	var c := _mark(mid, normal, ImpactMarks.CLUSTER_M, null, 0.12, texs)
	_front_mark(c, mid, normal, ImpactMarks.CLUSTER_M * ImpactMarks.FRONT_SCALE, texs)
	_push_hole(c, mid, "cluster:" + kind)
	e[3] = c
	e[2] = []
	return true

func _pellet_note(pos: Vector2, kind: String, d: Decal) -> void:
	var key := _pellet_key(pos, kind)
	if not _pellets.has(key):
		_pellets[key] = [_life, 1, [[d, pos]], null]
	else:
		(_pellets[key][2] as Array).append([d, pos])

const SCORCH_DEPTH := 0.3                  ## m: głębokość rzutu osmalenia (od E2; było 0,5 i czerniło stopy wrogów na osmaleniu)
const SCORCH_GLOW := 2.4                   ## energia emisji żaru tuż po wybuchu
const SCORCH_GLOW_S := 3.5                 ## s: żar gaśnie
const SOOT_ALPHA := 0.55                   ## krycie sadzy po plamie ognia (E3)

## Wołane z `Vfx.explosion` (IMPACT_MARKS_PLAN.md E2): osmalenie na każdej powierzchni w zasięgu fali (`ImpactMarks.blast_marks`: grunt,
## ściana, strop — jedno na płaszczyznę), tekstura wg rodzaju (ziemia — krater z wałem, beton i skała — sadza z odpryskiem i dziobakami,
## blacha — wgniecenia, drewno — zwęglenie), żar w środku gasnący przez kilka sekund, dwa obłoczki dymu znad osmalenia; przy `frag`
## dziobaki odłamków na ścianach i stropie dalej od wybuchu. Ciecze bez śladu. Bez tekstur generatora — dawna plama sadzy na gruncie.
func mark_blast(pos: Vector2, radius_px: float, frag := true) -> void:
	if _level == null or not (_level is Node2D):
		return
	var space := (_level as Node2D).get_world_2d().direct_space_state
	var q := clampi(Settings.quality_idx, 0, 2)
	var pts: Array = ImpactMarks.blast_marks(space, pos, radius_px, int(ImpactMarks.BLAST_RAYS[q]), PX)
	var first := true
	for g in pts:
		var p: Vector2 = g["pos"]
		var n: Vector2 = g["normal"]
		if n.is_zero_approx():                 # trafienie bez normalnej nie wyznacza płaszczyzny osmalenia
			continue
		var srf := String(_level.call("surface_at_hit", p, n)) if _level.has_method("surface_at_hit") else "concrete"
		if srf in ["water", "mud", "oil"]:
			continue
		var kind := _mark_kind(p, n, srf)
		var texs: Dictionary = ImpactMarks.textures(ImpactMarks.scorch_name(kind, ImpactMarks.variant(p, 4, 3)))
		if texs.is_empty():
			if n.dot(Vector2.UP) > 0.7:
				mark_scorch(p, radius_px * (1.0 - p.distance_to(pos) / radius_px * 0.6))
			continue
		var d := _mark(p, n, float(g["size_m"]), null, SCORCH_DEPTH, texs)
		d.upper_fade = 0.4
		_front_mark(d, p, n, float(g["size_m"]) * 0.8, texs)          # sadza na czole bryły przy krawędzi (bok ściany kamera widzi krawędzią)
		if texs.has("emission"):
			d.texture_emission = texs["emission"]
			d.emission_energy = SCORCH_GLOW
			var tw := d.create_tween()
			tw.tween_property(d, "emission_energy", 0.0, SCORCH_GLOW_S).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		_push_scorch(d)
		if first:
			first = false
			var lvl := _level
			get_tree().create_timer(0.45).timeout.connect(func() -> void:
				if is_instance_valid(lvl):
					Vfx.puff(lvl, p, n, Color(0.14, 0.13, 0.12, 0.45), 1.3)
					Vfx.puff(lvl, p + Vector2(n.y, -n.x) * 6.0, n, Color(0.12, 0.11, 0.1, 0.35), 1.0))
	if not frag:
		return
	for pk in ImpactMarks.pock_marks(space, pos, radius_px):
		var pp: Vector2 = pk["pos"]
		var pn: Vector2 = pk["normal"]
		var srf2 := String(_level.call("surface_at_hit", pp, pn)) if _level.has_method("surface_at_hit") else "concrete"
		if srf2 in ["water", "mud", "oil"]:
			continue
		var tx: Dictionary = ImpactMarks.textures("pock_%d" % int(pk["v"]))
		if tx.is_empty():
			continue
		var pd := _mark(pp, pn, ImpactMarks.POCK_M, null, 0.12, tx)
		_front_mark(pd, pp, pn, ImpactMarks.POCK_M * ImpactMarks.FRONT_SCALE, tx)
		_push_hole(pd, pp, "pock")

## Sadza po plamie ognia (fire_patch.gd, IMPACT_MARKS_PLAN.md E3): przygaszone osmalenie bez żaru i dziobaków na podłodze pod ogniem;
## kolejne plamy w tym samym miejscu (strumień HKM-9) nie dokładają dekali.
func mark_soot(pos: Vector2, width_px: float) -> void:
	if _level == null or not (_level is Node2D):
		return
	var q := PhysicsRayQueryParameters2D.create(pos + Vector2(0, -4), pos + Vector2(0, 24), Layers.FLOOR)
	var hit := (_level as Node2D).get_world_2d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var p: Vector2 = hit["position"]
	var n: Vector2 = hit["normal"]
	var size_m := clampf(width_px * PX, 0.6, 1.6)
	for s in _scorches:
		if is_instance_valid(s) and bool((s as Node).get_meta("soot", false)) and ((s as Node).get_meta("px", Vector2.INF) as Vector2).distance_to(p) < size_m / PX * 0.45:
			return
	var srf := String(_level.call("surface_at_hit", p, n)) if _level.has_method("surface_at_hit") else "concrete"
	if srf in ["water", "mud", "oil"]:
		return
	var texs: Dictionary = ImpactMarks.textures(ImpactMarks.scorch_name(_mark_kind(p, n, srf), ImpactMarks.variant(p, 4, 5)))
	if texs.is_empty():
		return
	var only := {"albedo": texs["albedo"], "normal": texs.get("normal"), "orm": texs.get("orm")}
	var d := _mark(p, n, size_m, null, SCORCH_DEPTH, only)
	d.upper_fade = 0.4
	d.modulate = Color(1, 1, 1, SOOT_ALPHA)
	d.set_meta("soot", true)
	d.set_meta("px", p)
	_push_scorch(d)

func _push_scorch(d: Decal) -> void:
	_scorches.append(d)
	var lim := ImpactMarks.scorch_limit(Settings.quality_idx)
	while _scorches.size() > lim:
		_retire_mark(_scorches.pop_front())

## Wołane z `Vfx.explosion` do E2 (dziś zapas bez tekstur generatora i test): osmalenie gruntu pod wybuchem, średnica wg zasięgu fali (`radius_px`).
func mark_scorch(pos: Vector2, radius_px: float) -> void:
	if _scorch_tex == null:
		_scorch_tex = _make_mark_tex(true)
	var d := _mark(pos, Vector2.UP, clampf(radius_px * PX * 0.5, 0.6, 2.5), _scorch_tex, 0.5)        # WRATH-4 (48 px): ok. 2 m
	_scorches.append(d)
	while _scorches.size() > MAX_SCORCH:
		var old = _scorches.pop_front()
		if is_instance_valid(old):
			(old as Node).queue_free()

## Wołane z `Vfx.casing`: łuska jako mosiężny (śrutowa: czerwony) walec 3D podążający za ciałem fizycznym 2D; rysunek 2D jest chowany.
## Wymiary naturalne względem broni (ta ma od 1.7.213 naturalną skalę): łuska karabinowa ok. 42 × 13 mm, śrutowa kal. 12 ok. 72 × 21 mm.
## Ciało fizyczne jest większe od bryłki, więc ta leży niżej o różnicę — inaczej łuska wisiałaby nad ziemią.
func mirror_casing(body: RigidBody2D, big: bool) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0105 if big else 0.0065
	cm.bottom_radius = cm.top_radius
	cm.height = 0.072 if big else 0.042
	mi.set_meta("drop", (1.0 if big else 0.5) * PX - cm.top_radius)
	cm.radial_segments = 8
	cm.rings = 0
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.5, 0.12, 0.1) if big else Color(0.8, 0.6, 0.25)
	m.metallic = 0.2 if big else 0.85
	m.roughness = 0.6 if big else 0.32
	mi.material_override = m
	mi.layers = LAYER_ACTORS
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(mi)
	body.modulate = Color(1, 1, 1, 0)
	if _casings.has(body.get_instance_id()) and is_instance_valid(_casings[body.get_instance_id()][1]):
		(_casings[body.get_instance_id()][1] as Node).queue_free()       # ogólna bryłka z `mirror_debris`
	_casings[body.get_instance_id()] = [body, mi, randf_range(-0.5, 0.5)]

## Niewypał 40 mm (Vfx.dud): oliwkowy granat — walec 4 × 10 cm z mosiężnym denkiem, prowadzony przez ciało 2D jak łuska.
func mirror_dud(body: RigidBody2D) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.02
	cm.bottom_radius = 0.02
	cm.height = 0.1
	cm.radial_segments = 10
	cm.rings = 0
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.27, 0.3, 0.17)
	m.metallic = 0.3
	m.roughness = 0.55
	mi.material_override = m
	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.0205
	bm.bottom_radius = 0.0205
	bm.height = 0.03
	bm.radial_segments = 10
	bm.rings = 0
	base.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.72, 0.55, 0.25)
	bmat.metallic = 0.85
	bmat.roughness = 0.35
	base.material_override = bmat
	base.position = Vector3(0.0, -0.035, 0.0)
	mi.add_child(base)
	for g in [mi, base]:
		(g as GeometryInstance3D).layers = LAYER_ACTORS
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("drop", 1.0 * PX - cm.top_radius)
	_world.add_child(mi)
	body.modulate = Color(1, 1, 1, 0)
	if _casings.has(body.get_instance_id()) and is_instance_valid(_casings[body.get_instance_id()][1]):
		(_casings[body.get_instance_id()][1] as Node).queue_free()       # ogólna bryłka z `mirror_debris`
	_casings[body.get_instance_id()] = [body, mi, randf_range(-0.2, 0.2)]

func _sync_casings() -> void:
	for id in _casings.keys():
		var cs: Array = _casings[id]
		if not is_instance_valid(cs[0]) or (cs[0] as Node).is_queued_for_deletion():
			if is_instance_valid(cs[1]):
				(cs[1] as Node).queue_free()
			_casings.erase(id)
			continue
		var b := cs[0] as RigidBody2D
		var mi := cs[1] as Node3D
		mi.position = Level3D.px_to_m(b.global_position) + Vector3(0.0, -float(mi.get_meta("drop", 0.0)) - _sink_step(mi, b), 0.35 + float(cs[2]) * 0.3)
		mi.rotation = Vector3(float(cs[2]), 0.0, -b.global_rotation + (float(cs[3]) if cs.size() > 3 else PI * 0.5))       # łuska: walec wzdłuż osi łuski 2D; szczątek: płasko
		if cs.size() > 5 and float(mi.get_meta("sink", 0.0)) > 0.0:
			if not mi.visible:                                 # bryła utonęła w basenie Pijawki: znika, a nie wraca jako gruz na tafli
				mi.queue_free()
				b.queue_free()
				_casings.erase(id)
			continue
		var age := Time.get_ticks_msec() - int(cs[5]) if cs.size() > 5 else 0
		if cs.size() > 5 and (age > 600 and (b.sleeping or b.linear_velocity.length() < CHUNK_REST_V and absf(b.angular_velocity) < 0.5)
				or age > CHUNK_SETTLE_S * 1000.0):
			_settle_chunk(cs)                                  # bryła pre-fraktury leży: do gruzu
			_casings.erase(id)

## Łuski, odłamki i szczątki, które spadły do basenu Pijawki, toną: obraz schodzi pod taflę i znika, ciało 2D zostaje na dnie [m].
const SINK_V := 0.5                      ## m/s
const SINK_M := 0.45
func _sink_step(mi: Node3D, b: RigidBody2D) -> float:
	if _leechfx.is_empty():
		return 0.0
	var s := float(mi.get_meta("sink", 0.0))
	if s <= 0.0 and (b.linear_velocity.length() > 40.0 or _leech_water_at(b.global_position + Vector2(0.0, 3.0)) == null):
		return 0.0
	s = minf(s + get_process_delta_time() * SINK_V, SINK_M)
	mi.set_meta("sink", s)
	mi.visible = s < SINK_M
	return s

# ---------------------------------------------------------------- ogień, wybuchy, dym

## Pas ognia o szerokości `width` [m]: języki płomieni z całej długości, iskry i żar przy ziemi (plamy ognia miotacza, płonące ciała).
func _make_fire_line(width: float, height: float, col := Color(1.0, 0.5, 0.15)) -> Node3D:
	var root := Node3D.new()
	var hot := col.lerp(Color(1.0, 0.95, 0.7), 0.7)
	var flame := CPUParticles3D.new()
	flame.name = "Flame"
	flame.amount = int(clampf(width * 20.0, 12.0, 80.0))
	flame.lifetime = 0.7
	flame.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(height * 0.42, height * 0.42)
	q.material = _fire_mat()
	flame.mesh = q
	flame.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flame.emission_box_extents = Vector3(width * 0.5, 0.02, 0.18)
	flame.direction = Vector3.UP
	flame.spread = 14.0
	flame.gravity = Vector3(0.0, height * 3.4, 0.0)
	flame.initial_velocity_min = height * 0.9
	flame.initial_velocity_max = height * 2.0
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.6))
	sc.add_point(Vector2(0.2, 1.0))
	sc.add_point(Vector2(1.0, 0.1))
	flame.scale_amount_curve = sc
	var ramp := Gradient.new()
	ramp.set_color(0, Color(hot.r, hot.g, hot.b, 0.0))
	ramp.add_point(0.08, Color(hot.r, hot.g, hot.b, 0.36))
	ramp.add_point(0.35, Color(col.r, col.g, col.b, 0.36))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.5, 0.1, 0.03, 0.0))
	flame.color_ramp = ramp
	flame.layers = LAYER_WORLD
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(flame)
	var sparks := CPUParticles3D.new()
	sparks.name = "Sparks"
	sparks.amount = int(clampf(width * 8.0, 5.0, 24.0))
	sparks.lifetime = 1.2
	sparks.local_coords = false
	var sq := QuadMesh.new()
	sq.size = Vector2(0.045, 0.045)
	sq.material = _fire_mat()
	sparks.mesh = sq
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	sparks.emission_box_extents = Vector3(width * 0.5, 0.05, 0.18)
	sparks.direction = Vector3.UP
	sparks.spread = 28.0
	sparks.gravity = Vector3(0.0, 0.6, 0.0)
	sparks.initial_velocity_min = height * 1.5
	sparks.initial_velocity_max = height * 3.2
	var sr := Gradient.new()
	sr.set_color(0, Color(1.0, 0.9, 0.6, 1.0))
	sr.set_color(1, Color(1.0, 0.4, 0.1, 0.0))
	sparks.color_ramp = sr
	sparks.layers = LAYER_WORLD
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sparks)
	return root

func _stop_fire(root: Node3D, after := 1.4) -> void:
	for ch in root.get_children():
		if ch is CPUParticles3D:
			(ch as CPUParticles3D).emitting = false
		else:
			(ch as Node3D).visible = false
	get_tree().create_timer(after).timeout.connect(root.queue_free)

## Plamy ognia miotacza, płonące ciała i chmury dymu w scenie 3D (rysunek 2D chowany przez `self_modulate`).
func _sync_burning() -> void:
	for n in get_tree().get_nodes_in_group("fire_patches"):
		if _burn.has(n.get_instance_id()) or not (n is Node2D) or n.is_queued_for_deletion():
			continue
		var f := _make_fire_line(float(n.HALF_W) * 2.0 * PX, 0.9)
		_world.add_child(f)
		(n as CanvasItem).self_modulate = Color(1, 1, 1, 0)
		_burn[n.get_instance_id()] = [n, f, "patch", 0.0]
	for n in get_tree().get_nodes_in_group("smoke_clouds"):
		if _burn.has(n.get_instance_id()) or not (n is Node2D) or n.is_queued_for_deletion():
			continue
		var root := Node3D.new()
		_world.add_child(root)
		var fv := FogVolume.new()                               # prawdziwy dym: bryła mgły oświetlana latarką i ogniem (jakość MEDIUM / HIGH)
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		var fm := FogMaterial.new()
		fm.density = 2.2
		fm.albedo = Color(0.42, 0.44, 0.47)
		fm.edge_fade = 0.5
		fv.material = fm
		root.add_child(fv)
		var puffs := CPUParticles3D.new()                       # kłęby: widoczne także bez mgły wolumetrycznej
		puffs.amount = 22
		puffs.lifetime = 3.2
		puffs.local_coords = false
		var pq := QuadMesh.new()
		pq.size = Vector2(1.6, 1.6)
		var pm := StandardMaterial3D.new()
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		pm.billboard_keep_scale = true
		pm.vertex_color_use_as_albedo = true
		pm.albedo_texture = n.puff_texture()
		pq.material = pm
		puffs.mesh = pq
		puffs.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		puffs.gravity = Vector3(0.0, 0.12, 0.0)
		puffs.initial_velocity_min = 0.05
		puffs.initial_velocity_max = 0.25
		puffs.spread = 180.0
		puffs.angle_min = 0.0
		puffs.angle_max = 360.0
		var pr := Gradient.new()
		pr.set_color(0, Color(0.16, 0.17, 0.19, 0.0))
		pr.add_point(0.25, Color(0.20, 0.21, 0.24, 0.34))
		pr.set_color(pr.get_point_count() - 1, Color(0.26, 0.27, 0.3, 0.0))
		puffs.color_ramp = pr
		puffs.layers = LAYER_ACTORS
		puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(puffs)
		(n as CanvasItem).self_modulate = Color(1, 1, 1, 0)
		_burn[n.get_instance_id()] = [n, root, "smoke", 0.0]
	for id in _burn.keys():
		var br: Array = _burn[id]
		var src_v = br[0]
		var node := br[1] as Node3D
		var kind := String(br[2])
		var gone: bool = not is_instance_valid(src_v) or (src_v as Node).is_queued_for_deletion()
		if kind == "host" and not gone and _life > float(br[3]):
			gone = true
		if kind == "host" and not gone and (src_v.get("alive") == false or not (src_v as CanvasItem).is_visible_in_tree()):
			gone = true
		if gone:
			if is_instance_valid(node):
				if kind == "smoke":
					node.queue_free()
				else:
					_stop_fire(node)
			_burn.erase(id)
			continue
		var src := src_v as Node2D
		if kind == "patch":
			node.position = Level3D.px_to_m(src.global_position) + Vector3(0.0, 0.02, 0.25)
			var fade := clampf(float(src.get("life")) / 0.8, 0.0, 1.0)
			node.scale = Vector3(1.0, lerpf(0.3, 1.0, fade), 1.0)
		elif kind == "host":
			node.position = Level3D.px_to_m(src.global_position + Vector2(0.0, -4.0)) + Vector3(0.0, 0.0, 0.35 + (_nest_lift(id) if src.is_in_group("nests") else 0.0))      # (gniazdo: w jego osi)
			if node.has_meta("lick"):
				var body = (_enemies[id] as Array)[1] if _enemies.has(id) else null
				if is_instance_valid(body):
					node.position = _world.to_local((body as Enemy3D).back_point()) + Vector3(MOLE_FIRE_AT.x * signf((body as Enemy3D)._face), MOLE_FIRE_AT.y, MOLE_FIRE_AT.z)      # benzyna z lampy: płonie grzbiet
		else:
			var r := maxf(float(src.get("radius")), 1.0) * PX
			var fade2 := clampf(float(src.get("life")) / 2.0, 0.0, 1.0)
			node.position = Level3D.px_to_m(src.global_position) + Vector3(0.0, 0.0, 0.2)
			var fv2 := node.get_child(0) as FogVolume
			fv2.size = Vector3(r * 2.0, r * 1.7, 3.0)
			(fv2.material as FogMaterial).density = 2.2 * fade2
			var pf := node.get_child(1) as CPUParticles3D
			pf.emission_sphere_radius = r * 0.7
			pf.scale_amount_min = r * 0.5
			pf.scale_amount_max = r * 0.9
			pf.emitting = fade2 > 0.35
			pf.gravity = Vector3(0.0, 0.12, 0.0) + _wind_at(src.global_position) * 0.6

## Wołane z `Vfx.burning`: płomienie na ciele (wróg, beczka) przez `seconds` s.
func mirror_burning(host: Node2D, seconds: float) -> void:
	var id := host.get_instance_id()
	if _burn.has(id):
		_burn[id][3] = _life + seconds
		return
	var nest := host.is_in_group("nests")
	var mole := String(host.get("kind")) == "lupacz"
	var f := _make_fire_line(1.5, 0.8) if nest else _make_fire_line(MOLE_FIRE.x, MOLE_FIRE.y, Color(1.0, 0.36, 0.08)) if mole else _make_fire_line(0.6, 0.75)
	if mole:
		_lick_fire(f)
		lights_changed()                       # blask ognia razem z płomieniem, a nie po najbliższym przeglądzie świateł (do 0,5 s)
	if nest:
		_ring_fire(f)
	_world.add_child(f)
	_burn[id] = [host, f, "host", _life + seconds]

const MOLE_FIRE := Vector2(0.34, 0.42)   ## m: szerokość i wysokość płomienia na zadzie Łupacza
const MOLE_FIRE_AT := Vector3(0.24, 0.02, 0.36)   ## m od lampy ku pyskowi, w górę i do kamery: bliżej osi płomienie chowały się w ciele i widać było tylko te za zadem
## Rozbita lampa Łupacza: kilka wąskich języków na grzbiecie. Miękkie kółka `_make_fire_line` nakładały się na boku w białą kulę większą niż płyta.
func _lick_fire(root: Node3D) -> void:
	root.set_meta("lick", true)
	var p := root.get_node("Flame") as CPUParticles3D
	var q := p.mesh as QuadMesh
	q.size = Vector2(0.13, 0.34)
	(q.material as StandardMaterial3D).albedo_texture = _tongue()
	p.amount = maxi(6, roundi(11.0 * Settings.vfx_mult()))
	p.lifetime = 0.5
	p.emission_box_extents = Vector3(MOLE_FIRE.x * 0.5, 0.05, 0.05)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.15
	p.color_ramp.set_color(1, Color(1.0, 0.50, 0.14, 0.30))      # addytywne: kremowy środek dawał białą plamę
	p.color_ramp.set_color(2, Color(1.0, 0.30, 0.05, 0.26))

## Wołane z `Vfx.extinguish`: płomienie na ciele gasną w następnej klatce.
func mirror_extinguish(host: Node2D) -> void:
	if _burn.has(host.get_instance_id()):
		_burn[host.get_instance_id()][3] = -1.0

## Gniazdo jest grube na 2 m: płomienie z linii w jego osi paliły się w środku i nie było ich widać. Pierścień wychodzi przed skorupę i na boki.
func _ring_fire(root: Node3D) -> void:
	for ch in root.get_children():
		var p := ch as CPUParticles3D
		if p == null:
			continue
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		p.emission_ring_axis = Vector3.UP
		p.emission_ring_radius = NEST_FIRE_R
		p.emission_ring_inner_radius = NEST_FIRE_R * 0.85
		p.emission_ring_height = 1.2                            # ogień wspina się po skorupie, nie leży u podstawy
		p.position.y = 0.4
		if p.name == "Flame":
			var q := p.mesh as QuadMesh
			q.size = Vector2(0.42, 1.0)
			(q.material as StandardMaterial3D).albedo_texture = _tongue()
			p.scale_amount_min = 0.45
			p.scale_amount_max = 1.05
			p.amount = maxi(20, roundi(NEST_FLAMES * Settings.vfx_mult()))
			p.color_ramp.set_color(1, Color(1.0, 0.62, 0.26, 0.36))      # addytywne języki nakładają się w pierścieniu: kremowe dawały białą plamę
		else:
			p.amount = maxi(4, roundi(p.amount * Settings.vfx_mult()))

## Wołane z `Vfx.shock`: fala uderzeniowa jako rozszerzający się pierścień zwrócony do kamery.
func mirror_shock(pos: Vector2, radius: float) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.93
	tm.outer_radius = 1.0
	tm.rings = 40
	tm.ring_segments = 6
	ring.mesh = tm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(1.0, 0.85, 0.55, 0.7)
	ring.material_override = m
	ring.layers = LAYER_ACTORS
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Level3D.px_to_m(pos) + Vector3(0.0, 0.0, 0.3)
	ring.rotation.x = PI * 0.5
	var r0 := radius * PX * 0.25
	var r1 := radius * PX * 1.1
	ring.scale = Vector3(r0, r0, r0)
	_world.add_child(ring)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(r1, r1, r1), 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.3)
	tw.chain().tween_callback(ring.queue_free)

## Wołane z `Vfx.explosion`: kula ognia (błysk rosnący i gasnący), języki ognia rozrzucone wybuchem i unoszący się kłąb dymu.
func mirror_explosion(pos: Vector2, radius: float) -> void:
	var at := Level3D.px_to_m(pos) + Vector3(0.0, 0.0, 0.3)
	var r := radius * PX
	var ball := _glow_quad(Color(1.0, 0.8, 0.5, 0.55))
	(ball.material_override as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	ball.position = at
	ball.scale = Vector3.ONE * r * 0.5
	_world.add_child(ball)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ball, "scale", Vector3.ONE * r * 1.5, 0.22).set_ease(Tween.EASE_OUT)
	tw.tween_property(ball.material_override, "albedo_color", Color(1.0, 0.4, 0.1, 0.0), 0.3)
	tw.chain().tween_callback(ball.queue_free)
	var fire := CPUParticles3D.new()
	fire.one_shot = true
	fire.explosiveness = 0.95
	fire.amount = int(clampf(r * 9.0, 14.0, 50.0))
	fire.lifetime = 0.55
	var q := QuadMesh.new()
	q.size = Vector2(r * 0.4, r * 0.4)
	q.material = _fire_mat()
	fire.mesh = q
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = r * 0.2
	fire.spread = 180.0
	fire.initial_velocity_min = r * 0.8
	fire.initial_velocity_max = r * 3.2
	fire.damping_min = 3.0
	fire.damping_max = 6.0
	fire.gravity = Vector3(0.0, 1.5, 0.0)
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.5))
	sc.add_point(Vector2(0.25, 1.0))
	sc.add_point(Vector2(1.0, 0.2))
	fire.scale_amount_curve = sc
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.9, 0.65, 0.3))
	g.add_point(0.35, Color(1.0, 0.45, 0.1, 0.24))
	g.set_color(g.get_point_count() - 1, Color(0.25, 0.08, 0.04, 0.0))
	fire.color_ramp = g
	fire.layers = LAYER_WORLD
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire.position = at
	_world.add_child(fire)
	fire.emitting = true
	get_tree().create_timer(1.4).timeout.connect(fire.queue_free)
	ceiling_dust(pos, radius)
	kick_lamps(pos, radius)

# ---------------------------------------------------------------- D4: pył ze stropu, chwiejące się lampy (tylko obraz, bez stanu)

const TILE_PX := Level3D.TILE        ## kafel mapy [px]
const CEIL_DUST_ROWS := 7                ## strop najwyżej tyle kafli nad wybuchem; wyżej (hala, niebo) pył nie sypie
const CEIL_DUST_SPAN := 5                ## najwyżej tyle kolumn w każdą stronę od wybuchu

## Pył i kamyki ze stropu po wybuchu (DESTRUCTION_PLAN.md D4): spód litych kafli nad miejscem wybuchu (z mapy, jak pył finału kopalni) —
## pod gołym niebem i w wysokich halach nic, spod dachu szopy z blachy tylko słabszy, rdzawy pył bez kamyków. Pył jest cieniowany (widać go
## w latarce), sypie się z lekkim opóźnieniem po fali, kamyki lecą tylko do podłogi. `strength` — mnożnik (zawał stempla: 1,5).
func ceiling_dust(pos: Vector2, radius: float, strength := 1.0) -> void:
	if _rows.is_empty() or Settings.vfx_mult() <= 0.0 or _world == null:
		return
	var c0 := int(floor(pos.x / TILE_PX))
	var r0 := int(floor(pos.y / TILE_PX))
	var span := clampi(int(ceil(radius * 1.2 / TILE_PX)), 1, CEIL_DUST_SPAN)
	var k := clampf(radius / 48.0, 0.5, 2.0) * strength
	var runs: Array = []                                  # [pierwsza kolumna, ostatnia, wiersz pod stropem, wysokość do podłogi px, dach z blachy]
	for c in range(c0 - span, c0 + span + 1):
		var ceil_r := -1
		var roof := false
		for r in range(r0 - 1, r0 - CEIL_DUST_ROWS - 1, -1):
			if r < 0:
				break                                     # nad mapą jest niebo
			var ch := Level3D._ch(_rows, c, r)
			if Level3D.is_solid_ch(ch):
				ceil_r = r + 1
				roof = Level3D.is_roof_cell(_rows, c, r)
				break
		if ceil_r < 0:
			continue
		var floor_r := ceil_r
		while floor_r < _rows.size() and floor_r < ceil_r + 12 and not Level3D.is_solid_ch(Level3D._ch(_rows, c, floor_r)) \
				and not Level3D.is_platform_ch(Level3D._ch(_rows, c, floor_r)):
			floor_r += 1
		var h := float((floor_r - ceil_r) * TILE_PX)
		if not runs.is_empty() and int(runs[-1][1]) == c - 1 and int(runs[-1][2]) == ceil_r and bool(runs[-1][4]) == roof:
			runs[-1][1] = c
			runs[-1][3] = minf(float(runs[-1][3]), h)
		else:
			runs.append([c, c, ceil_r, h, roof])
	var q := Settings.vfx_mult()
	for run in runs:
		var cols := int(run[1]) - int(run[0]) + 1
		var mid := Vector2((float(run[0]) + float(run[1]) + 1.0) * 0.5 * TILE_PX, float(run[2]) * TILE_PX + 1.0)
		var near := 1.0 - clampf(absf(mid.x - pos.x) / (float(span + 1) * TILE_PX), 0.0, 0.85)
		var hh := float(run[3])
		var roof := bool(run[4])
		var dust := {"color": Color(0.5, 0.36, 0.26, 0.4) if roof else Color(0.64, 0.61, 0.55, 0.5),
			"amount": maxi(2, int(round((2.0 if roof else 5.0) * cols * k * near * q))), "life": clampf(hh / 28.0, 0.7, 2.0),
			"dir": Vector2.DOWN, "spread": 14.0, "vmin": 3.0, "vmax": 14.0, "gravity": Vector2(0.0, 18.0), "smin": 1.4, "smax": 3.4,
			"shaded": true, "fade": true, "explosiveness": 0.55, "box": Vector2(cols * TILE_PX * 0.5, 1.0)}
		var g := 480.0
		var pebbles := {"color": Color(0.36, 0.33, 0.3), "amount": maxi(1, int(round(1.5 * cols * k * near * q))), "life": clampf(sqrt(2.0 * hh / g) * 0.95, 0.25, 0.9),
			"dir": Vector2.DOWN, "spread": 10.0, "vmin": 0.0, "vmax": 12.0, "gravity": Vector2(0.0, g), "smin": 0.5, "smax": 1.1,
			"mesh": "chip", "explosiveness": 0.6, "box": Vector2(cols * TILE_PX * 0.5, 1.0)}
		var delay := 0.12 + 0.25 * (1.0 - near)
		get_tree().create_timer(delay).timeout.connect(_ceiling_dust_fire.bind(mid, dust, {} if roof else pebbles))

## Opóźniona część `ceiling_dust` (metoda, nie lambda: sygnał minutnika odłącza się sam, gdy widok 3D zniknie w międzyczasie).
func _ceiling_dust_fire(at: Vector2, dust: Dictionary, pebbles: Dictionary) -> void:
	spawn_burst(at, dust)
	if not pebbles.is_empty():
		spawn_burst(at, pebbles)

const LAMP_SWAY_W := 3.3                 ## częstość wahadła lampy na kablu ok. 0,9 m: √(g / l) [rad/s]
const LAMP_SWAY_DAMP := 1.0              ## tłumienie wahań [1/s] — po granacie obok lampa buja się ok. 5–6 s
const LAMP_SWAY_MAX := 0.55              ## największe wychylenie [rad] (ok. 30°)
var _lamp_sway := {}                     ## id lampy → [lampa (Node2D), kąt, prędkość kątowa]

## Wybuch (albo zawał) w pobliżu rozbuja wiszące lampy (`lamp.gd`: kryjówka `l` i lampy misji `I`): od strony wybuchu, słabiej z odległością.
## Tylko obraz — model, poświata i światło 3D obracają się wokół punktu pod sufitem; światło 2D (Stalker, ćmy) zostaje na miejscu.
func kick_lamps(pos: Vector2, radius: float, strength := 1.0) -> void:
	if Settings.fx_mult() <= 0.0:
		return
	var reach := radius * 4.0 + 120.0
	for n in get_tree().get_nodes_in_group("lamps"):
		if not (n is Node2D) or (n as Node).is_queued_for_deletion():
			continue
		var d := (n as Node2D).global_position - pos
		var dist := d.length()
		if dist > reach:
			continue
		var kick := (1.0 - dist / reach) * clampf(radius / 48.0, 0.5, 2.0) * 1.6 * strength
		var side := signf(d.x) if absf(d.x) > 1.0 else (1.0 if randf() < 0.5 else -1.0)
		var id := (n as Node).get_instance_id()
		var s: Array = _lamp_sway.get(id, [n, 0.0, 0.0])
		s[2] = float(s[2]) + side * kick            # obrót wokół osi Z: dodatni kąt wychyla dół lampy w prawo — wybuch z lewej pcha ją w prawo
		_lamp_sway[id] = s

## Wahadło lamp (po `_sync_items`, `_sync_lamps` i `_sync_lights`, które co klatkę stawiają model, poświatę i światło w pozycji spoczynku).
func _sway_lamps(delta: float) -> void:
	if _lamp_sway.is_empty():
		return
	var dt := minf(delta, 0.05)
	for id in _lamp_sway.keys():
		var s: Array = _lamp_sway[id]
		var lamp = s[0]
		if not is_instance_valid(lamp) or (lamp as Node).is_queued_for_deletion():
			_lamp_sway.erase(id)
			continue
		var a := float(s[1])
		var v := float(s[2])
		v += (-LAMP_SWAY_W * LAMP_SWAY_W * sin(a) - LAMP_SWAY_DAMP * v) * dt
		a = clampf(a + v * dt, -LAMP_SWAY_MAX, LAMP_SWAY_MAX)
		if absf(a) < 0.008 and absf(v) < 0.04:          # ok. 7 mm na dole lampy: spoczynek
			_lamp_sway.erase(id)
			a = 0.0
		else:
			s[1] = a
			s[2] = v
		var piv := Level3D.px_to_m((lamp as Node2D).global_position)
		var rot := Basis(Vector3(0.0, 0.0, 1.0), a)
		var swing := func(n3: Node3D) -> void:
			var off := n3.position - Vector3(piv.x, piv.y, n3.position.z)
			n3.position = Vector3(piv.x, piv.y, n3.position.z) + rot * off
			n3.rotation.z += a
		for ch in (lamp as Node).get_children():
			if ch is ItemsHd.ItemMark and _items.has(ch.get_instance_id()):
				swing.call(_items[ch.get_instance_id()][1] as Node3D)
		if _lampfx.has(id) and is_instance_valid(_lampfx[id][1]):
			swing.call(_lampfx[id][1] as Node3D)
		var gl = lamp.get("_light")
		if gl != null and is_instance_valid(gl) and _lights.has((gl as Object).get_instance_id()):
			var pair: Array = _lights[(gl as Object).get_instance_id()]
			for li in [pair[1], pair[2]]:
				if li != null and is_instance_valid(li):
					swing.call(li as Node3D)

## Liczba rozbujanych lamp (test).
func swaying_lamps() -> int:
	return _lamp_sway.size()

## Wołane z `Vfx.debris`: odłamek / szczątek jako nieregularna bryłka 3D w kolorze 2D, podążająca za ciałem fizycznym.
func mirror_debris(body: RigidBody2D, size: Vector2, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radial_segments = 6
	sm.rings = 3
	sm.radius = 0.5
	sm.height = 1.0
	mi.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b).darkened(0.45)
	m.roughness = 0.32                                         # mokre
	m.metallic_specular = 0.7
	mi.material_override = m
	mi.scale = Vector3(maxf(size.x, 1.0) * randf_range(0.5, 0.8), maxf(size.y, 1.0) * randf_range(0.3, 0.5), maxf(size.y, 1.0) * randf_range(0.45, 0.8)) * PX
	mi.layers = LAYER_ACTORS
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(mi)
	body.modulate = Color(1, 1, 1, 0)
	_casings[body.get_instance_id()] = [body, mi, randf_range(-0.5, 0.5), 0.0]

const GIB_MODELS := [["gib_meat_b", "gib_meat_c"], ["gib_bone_a", "gib_bone_b"], ["gib_gut_a"]]      # rodzaj z `Vfx._gibs_hd`: 0 mięso, 1 kość, 2 wnętrzności

## Wołane z `Vfx._gibs_hd`: szczątek jako model 3D (art/items3d/gib_*.glb, generowane lokalnie — `tools/comfy_gen.py`), podążający za
## ciałem fizycznym; zastępuje ogólną bryłkę z `mirror_debris`. `sz` — rozmiar szczątka w pikselach świata.
func mirror_gib(body: RigidBody2D, kind: int, sz: float) -> void:
	var names: Array = GIB_MODELS[clampi(kind, 0, GIB_MODELS.size() - 1)]
	var mm := Level3D.model_mesh(String(names[randi() % names.size()]))
	if mm.is_empty():
		return                                                # brak modelu: zostaje bryłka
	var gname := String((mm[0] as Mesh).resource_path)
	if not _item_tuned.has(gname):                             # jednorazowo: mapy metalu i normalnych z generatora dawały połysk „zmiętej folii”
		_item_tuned[gname] = true
		for si in (mm[0] as Mesh).get_surface_count():
			var gm := (mm[0] as Mesh).surface_get_material(si) as BaseMaterial3D
			if gm != null:
				gm.metallic = 0.0
				gm.metallic_texture = null
				gm.roughness_texture = null
				gm.roughness = 0.82                               # matowe: w snopie latarki (bardzo jasny reflektor) gładsza powierzchnia skrzyła się jak folia
				gm.metallic_specular = 0.12
				gm.normal_scale = 0.3
				gm.albedo_color = Color(0.62, 0.55, 0.55)
	var pivot := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = mm[0]
	var xf: Transform3D = mm[1]
	var box: AABB = xf * (mm[0] as Mesh).get_aabb()
	mi.transform = Transform3D(xf.basis, xf.origin - box.get_center())       # obrót wokół środka bryły
	mi.layers = LAYER_ACTORS
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi)
	var k := sz * PX * (1.25 if kind == 1 else 0.95) / maxf(box.get_longest_axis_size(), 0.001)
	pivot.scale = Vector3(k, k, k)
	_world.add_child(pivot)
	body.modulate = Color(1, 1, 1, 0)
	var id := body.get_instance_id()
	if _casings.has(id) and is_instance_valid(_casings[id][1]):
		(_casings[id][1] as Node).queue_free()
	_casings[id] = [body, pivot, randf_range(-0.6, 0.6), randf() * TAU]

# ---------------------------------------------------------------- plwocina, kwas i efekty Żyły

## Materiał addytywny dla siatek rysowanych co klatkę (łuki, pasma): kolor i przezroczystość z wierzchołków.
func _add_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	return m

func _imm(parent: Node3D, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = ImmediateMesh.new()
	mi.material_override = mat
	mi.layers = LAYER_WORLD
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## Plwocina Żyły (`boss.gd: SpitGlob`, grupa „spit_globs") i kwas Pijawki (`acid_spit.gd`, grupa „acid"): świecąca kula 3D ze smugą kropel
## i własnym zielonym światłem; rysunek 2D jest chowany. Lot liczy nadal węzeł 2D.
func _sync_globs(delta: float) -> void:
	for g in ["spit_globs", "acid"]:
		for n in get_tree().get_nodes_in_group(g):
			if not (n is Node2D) or n.is_queued_for_deletion() or _globs.has(n.get_instance_id()):
				continue
			var root := Node3D.new()
			root.name = "Glob"
			if g == "spit_globs":
				var gob := VeinFx.glob(3.4 * PX)
				gob.layers = LAYER_WORLD
				root.add_child(gob)
				root.set_meta("off", _vein_maw_offset(Level3D.px_to_m((n as Node2D).global_position) + Vector3(0.0, 0.0, 0.3)))
			else:
				_sphere(root, 3.4 * PX, Vector3.ZERO, Color(0.45, 0.95, 0.25))
				_sphere(root, 1.5 * PX, Vector3(-1.0 * PX, 1.0 * PX, 2.6 * PX), Color(0.85, 1.0, 0.6))
			var drips := CPUParticles3D.new()
			drips.name = "Drips"
			drips.local_coords = false
			drips.amount = 18
			drips.lifetime = 0.4
			var q := QuadMesh.new()
			q.size = Vector2(0.13, 0.13)
			var qm := StandardMaterial3D.new()
			qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			qm.billboard_keep_scale = true
			qm.vertex_color_use_as_albedo = true
			qm.albedo_texture = _soft()
			q.material = qm
			drips.mesh = q
			drips.spread = 180.0
			drips.initial_velocity_min = 0.1
			drips.initial_velocity_max = 0.5
			drips.gravity = Vector3(0.0, -5.0, 0.0)
			var sc := Curve.new()
			sc.add_point(Vector2(0.0, 1.0))
			sc.add_point(Vector2(1.0, 0.2))
			drips.scale_amount_curve = sc
			var gr := Gradient.new()
			gr.set_color(0, Color(0.5, 0.95, 0.3, 0.8))
			gr.set_color(1, Color(0.3, 0.7, 0.2, 0.0))
			drips.color_ramp = gr
			drips.layers = LAYER_ACTORS
			drips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(drips)
			var gl := OmniLight3D.new()
			gl.light_color = Color(0.55, 1.0, 0.35)
			gl.light_energy = 1.4
			gl.omni_range = 2.6
			gl.light_volumetric_fog_energy = 0.6
			gl.layers = LAYER_WORLD | LAYER_ACTORS
			root.add_child(gl)
			_world.add_child(root)
			(n as CanvasItem).self_modulate = Color(1, 1, 1, 0)
			_globs[n.get_instance_id()] = [n, root]
	for id in _globs.keys():
		var src = _globs[id][0]
		var g3: Node3D = _globs[id][1]
		if not is_instance_valid(src) or (src as Node).is_queued_for_deletion():
			if is_instance_valid(g3):
				g3.queue_free()
			_globs.erase(id)
			continue
		g3.position = Level3D.px_to_m((src as Node2D).global_position) + Vector3(0.0, 0.0, 0.3)
		if g3.has_meta("off"):                       # plwocina Żyły wylatuje z gardła modelu i w 0,15 s schodzi na tor liczony przez serwer
			var life := float(g3.get_meta("life", 0.0)) + delta
			g3.set_meta("life", life)
			g3.position += (g3.get_meta("off") as Vector3) * (1.0 - smoothstep(0.0, 0.15, life))

## Różnica między gardłem modelu Żyły a miejscem `at`, w którym rodzi się plwocina.
func _vein_maw_offset(at: Vector3) -> Vector3:
	for eid in _enemies:
		var e3: Variant = _enemies[eid][1]
		if e3 == null or not is_instance_valid(e3) or String((e3 as Node).get("kind")) != "vein":
			continue
		var pts: Dictionary = (e3 as Node).call("vein_points")
		if pts.has("maw") and (pts["maw"] as Vector3).distance_to(at) < 1.6:
			return (pts["maw"] as Vector3) - at
	return Vector3.ZERO

## Głaz Wołka (`boulder.gd`, grupa „boulders"): kamień z modelu `rock_b` (skan Poly Haven) o średnicy ok. 16 px, obracający się w locie. Lot liczy węzeł 2D.
## Głaz rodzi się w punkcie wyrzutu z serwera (`grab.rock` — tam, gdzie obraz trzymał kamień w prawej dłoni), ale prawa dłoń jest bliżej
## albo dalej od kamery niż oś głazów (0,3 m): różnicę do kamienia z dłoni (enemy3d.gd `_throw_rock`) bryła wygasza w BOULDER_BLEND s.
func _sync_boulders(delta: float) -> void:
	for n in get_tree().get_nodes_in_group("boulders"):
		if not (n is Node2D) or n.is_queued_for_deletion() or _boulders.has(n.get_instance_id()):
			continue
		var root := Node3D.new()
		root.name = "Boulder"
		var mdl := _item_model("rock_b")
		if mdl != null:
			var big := 0.001
			for mi in mdl.find_children("*", "MeshInstance3D", true, false):
				if (mi as MeshInstance3D).mesh != null:
					big = maxf(big, (mi as MeshInstance3D).mesh.get_aabb().size.length())
			var k := 16.0 * PX / big
			mdl.scale = Vector3(k, k, k)
			root.add_child(mdl)
		else:
			_sphere(root, 7.0 * PX, Vector3.ZERO, Color(0.45, 0.42, 0.38))
		_world.add_child(root)
		(n as CanvasItem).self_modulate = Color(1, 1, 1, 0)
		root.set_meta("off", _boulder_hand_offset(Level3D.px_to_m((n as Node2D).global_position) + Vector3(0.0, 0.0, 0.3)))
		root.set_meta("age", 0.0)
		_boulders[n.get_instance_id()] = [n, root]
	for id in _boulders.keys():
		var src = _boulders[id][0]
		var b3: Node3D = _boulders[id][1]
		if not is_instance_valid(src) or (src as Node).is_queued_for_deletion():
			if is_instance_valid(b3):
				b3.queue_free()
			_boulders.erase(id)
			continue
		var age := float(b3.get_meta("age", 9.0)) + delta
		b3.set_meta("age", age)
		var off: Vector3 = b3.get_meta("off", Vector3.ZERO)
		var kxy := 1.0 - smoothstep(0.0, BOULDER_BLEND.x, age)
		var kz := 1.0 - smoothstep(0.0, BOULDER_BLEND.y, age)
		b3.position = Level3D.px_to_m((src as Node2D).global_position) + Vector3(off.x * kxy, off.y * kxy, 0.3 + off.z * kz)
		b3.rotation.z -= 0.25 * (1.0 if (src as Node2D).get("vel").x >= 0.0 else -1.0) * 0.5
		b3.rotation.x += 0.1

## Różnica: kamień w prawej dłoni Wołka, który właśnie rzucił (najbliższy, do 0,6 m) − miejsce narodzin głazu; bez takiego Wołka zero.
func _boulder_hand_offset(at: Vector3) -> Vector3:
	for eid in _enemies:
		var e3: Variant = _enemies[eid][1]
		if e3 == null or not is_instance_valid(e3) or String((e3 as Node).get("kind")) != "wolek":
			continue
		var rk: Variant = (e3 as Node).get("_throw_rock")
		if rk is Node3D and (rk as Node3D).global_position.distance_to(at) < 0.6:
			return (rk as Node3D).global_position - at
	return Vector3.ZERO

## Brama z korzeni hali Żyły (`VEIN_PLAN.md` §6.3): pęk stożkowych korzeni w otworze zachodniej ściany przez całą głębię bryły,
## wyrasta z podłogi przy zamknięciu i chowa się przy otwarciu. Mapa bez hali — nic.
func _sync_vein_gate(delta: float) -> void:
	var has := _level != null and not (_level.get("vein_arena") as Dictionary).is_empty()
	if not has:
		if _vein_gate3d != null and is_instance_valid(_vein_gate3d):
			_vein_gate3d.queue_free()
		_vein_gate3d = null
		_vein_gate_k = 0.0
		return
	var r: Rect2 = _level.vein_gate_rect()
	if _vein_gate3d == null or not is_instance_valid(_vein_gate3d) or not _vein_gate3d.is_inside_tree():
		_vein_gate3d = _build_vein_gate(r)
	_vein_gate3d.position = Level3D.px_to_m(Vector2(r.get_center().x, r.end.y))
	_vein_gate_k = move_toward(_vein_gate_k, 1.0 if bool(_level.vein_gate_closed) else 0.0, delta / VEIN_GATE_GROW)
	_vein_gate3d.visible = _vein_gate_k > 0.001
	_vein_gate3d.scale = Vector3(1.0, maxf(ease(_vein_gate_k, 0.4), 0.001), 1.0)

func _build_vein_gate(r: Rect2) -> Node3D:
	var root := Node3D.new()
	root.name = "VeinGate"
	_world.add_child(root)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.07, 0.08)
	mat.roughness = 0.5
	mat.emission_enabled = true
	mat.emission = Color(0.45, 0.07, 0.05)
	mat.emission_energy_multiplier = 0.35
	var h := r.size.y * PX
	var rng := RandomNumberGenerator.new()
	rng.seed = 1987
	for i in 12:
		var hh := h * rng.randf_range(0.9, 1.2)
		var cm := CylinderMesh.new()
		cm.height = hh
		cm.bottom_radius = rng.randf_range(0.11, 0.19)
		cm.top_radius = 0.025
		cm.radial_segments = 7
		cm.rings = 2
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = mat
		mi.layers = LAYER_WORLD
		mi.position = Vector3(rng.randf_range(-0.4, 0.4) * r.size.x * PX, hh * 0.45, lerpf(-Level3D.DEPTH_BACK + 0.3, Level3D.DEPTH_FRONT - 0.15, float(i) / 11.0))
		mi.rotation = Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))
		root.add_child(mi)
	return root

## Efekty walki Żyły: stan z `boss.gd`, rysuje `vein_fx.gd`.
func _sync_boss_fx(delta: float) -> void:
	for n in get_tree().get_nodes_in_group("boss"):
		if not (n is Node2D) or n.is_queued_for_deletion() or _bossfx.has(n.get_instance_id()) or not n.has_method("_tick_wave_spray"):
			continue
		var fx := VeinFx.new()
		_world.add_child(fx)
		fx.setup(n as Node2D, LAYER_WORLD)
		_bossfx[n.get_instance_id()] = [n, fx]
		_warm_destruction("vein_fx")
	for id in _bossfx.keys():
		var b = _bossfx[id][0]
		var fx = _bossfx[id][1]
		if not is_instance_valid(b) or (b as Node).is_queued_for_deletion() or not is_instance_valid(fx):
			if is_instance_valid(fx):
				(fx as Node).queue_free()
			_bossfx.erase(id)
			continue
		var model: Variant = _enemies[id][1] if _enemies.has(id) and is_instance_valid(_enemies[id][1]) else null
		(fx as VeinFx).sync(delta, model as Node3D, VeinFx.hall_clip(_level))

# ---------------------------------------------------------------- Pijawka: znacznik kwasu i woda areny; lampy

## Kwas Pijawki: zewnętrzne zęby sięgają promienia trafienia. Wewnątrz krople zbiegają do celu, szybciej podczas lotu.
func _draw_leech_spit_mark(mark: ImmediateMesh, sm: Vector2, base: Vector3, hit_r: float, drop_phase: float) -> void:
	mark.clear_surfaces()
	if not sm.is_finite():
		return
	var center := Level3D.px_to_m(sm) - base + Vector3.UP * 0.08
	var acid := Color(0.55, 1.0, 0.25)
	var sectors := 12
	mark.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in sectors:
		var angle := TAU * float(i) / float(sectors)
		var radial := Vector3(cos(angle), 0.0, 0.55 * sin(angle))
		var arc := angle + TAU / float(sectors) * (0.58 + 0.13 * sin(3.0 * angle))
		var edge_end := Vector3(cos(arc), 0.0, 0.55 * sin(arc))
		mark.surface_set_color(Color(acid, 0.92))
		mark.surface_add_vertex(center + radial * hit_r)
		mark.surface_add_vertex(center + edge_end * hit_r * 0.97)
		mark.surface_set_color(Color(acid, 0.50))
		var tooth := center + radial * hit_r * (0.72 + 0.06 * cos(5.0 * angle))
		mark.surface_add_vertex(tooth + Vector3.UP * (0.06 + 0.045 * sin(5.0 * angle)))
		if i % 2 == 0:
			var phase := fposmod(drop_phase + float(i) * 0.37, 1.0)
			var head := center + radial * hit_r * lerpf(0.78, 0.08, phase)
			head.y += sin(phase * PI) * 0.22
			var across := Vector3(-sin(angle), 0.0, cos(angle) * 0.55) * hit_r * 0.045
			mark.surface_set_color(Color(acid, 0.85 * sin(phase * PI)))
			mark.surface_add_vertex(head - across)
			mark.surface_add_vertex(head + across + Vector3.UP * 0.07)
			mark.surface_set_color(Color(acid, 0.16))
			mark.surface_add_vertex(head + radial * hit_r * 0.16 + Vector3.UP * 0.13)
	mark.surface_end()

## Pierścień na wodzie w płaszczyźnie XZ, spłaszczony w głąb.
func _water_ring(im: ImmediateMesh, c: Vector3, r: float, w: float, col: Color) -> void:
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 33:
		var a := TAU * float(i) / 32.0
		var d := Vector3(cos(a), 0.0, sin(a) * 0.55)
		im.surface_set_color(col)
		im.surface_add_vertex(c + d * (r - w))
		im.surface_set_color(col)
		im.surface_add_vertex(c + d * (r + w))
	im.surface_end()

## Efekty Pijawki w scenie 3D: znacznik lądowania kwasu tutaj, a cała woda (kręgi, sylwetka, pluski, fala, mokry ślad) w `leech_water.gd`
## ze stanu `leech.gd: fx_state`.
func _sync_leech_fx(delta: float) -> void:
	for n in get_tree().get_nodes_in_group("boss"):
		if not (n is Node2D) or n.is_queued_for_deletion() or _leechfx.has(n.get_instance_id()) or not n.has_method("fx_state"):
			continue
		var root := Node3D.new()
		root.name = "LeechFx"
		_world.add_child(root)
		var spit_km := _add_mat()                              # jak u Żyły: bez testu głębi, znacznik widać przez wodę i trzciny
		spit_km.no_depth_test = true
		spit_km.render_priority = 3                            # po wodzie fali (2), która rysuje obraz sceny bez przezroczystych
		_imm(root, spit_km).name = "SpitMark"
		var water := LeechWater.new()
		water.name = "LeechWater"
		_world.add_child(water)                                # w świecie, nie przy Pijawce: woda stoi w miejscu
		water.setup(Liquid3D.LIQUID_COMMON, Liquid3D.water_look(), _water_mats.duplicate(), float(n.pool_x0) - float(n.SURGE_PAD), float(n.pool_x1) + float(n.SURGE_PAD), float(n.surf_y))
		_leechfx[n.get_instance_id()] = [n, root, water, 0.0]
	for id in _leechfx.keys():
		var b = _leechfx[id][0]
		var root: Node3D = _leechfx[id][1]
		var water = _leechfx[id][2]
		if not is_instance_valid(b) or (b as Node).is_queued_for_deletion():
			for k in [root, water]:
				if is_instance_valid(k):
					(k as Node).queue_free()
			_leechfx.erase(id)
			continue
		var base := Level3D.px_to_m((b as Node2D).global_position)
		root.position = base
		var drop_phase := 0.0
		if b.spit_mark.is_finite():
			drop_phase = fposmod(float(_leechfx[id][3]) + delta * (1.5 if b.spit_flying() else 0.85), 1.0)
		_leechfx[id][3] = drop_phase
		_draw_leech_spit_mark((root.get_node("SpitMark") as MeshInstance3D).mesh as ImmediateMesh, b.spit_mark, base, float(b.SPIT_HIT_R) * PX, drop_phase)
		root.visible = (b as Node2D).is_visible_in_tree()
		var actor = (_enemies.get(id, [null, null]) as Array)[1]
		var up: bool = is_instance_valid(actor) and bool(b.call("above_water"))
		(water as LeechWater).foot = float(actor.call("water_foot")) if up else 0.0
		(water as LeechWater).sync(b as Node2D, delta, _life)
		if up:
			_leech_bleed(water as LeechWater, actor.call("take_leech_opened"))
		_leech_drip(root, actor if up and (actor as Node3D).visible else null)
		for p in get_tree().get_nodes_in_group(LeechPlanks.GROUP):
			if not p.cracked.is_connected(_on_planks_cracked):
				p.cracked.connect(_on_planks_cracked)
				p.landed.connect(_on_planks_landed)
			p.sync(actor.call("body_axis") if up else PackedVector3Array(), LeechMotion.BODY_R, delta)

## Pijawka przebija kładkę: trzask i drzazgi, a po jej zanurzeniu stuk opadających desek. Tylko obraz i dźwięk, bez hałasu dla wrogów.
func _on_planks_cracked(at: Vector3, width: float) -> void:
	var pos := Vector2(at.x, -at.y) / PX
	Audio.play_variant_at("wood_break", 3, pos, Audio.BUS_WORLD, -3.0, 0.88)
	for side: float in [-1.0, 1.0]:
		Vfx.chips(_level, pos + Vector2(side * width * 0.6 / PX, -2.0), Vector2(side * 0.7, -1.0).normalized(), Color(0.60, 0.46, 0.30), 7, "splinter", 150.0, Vector2(0.7, 1.6))

func _on_planks_landed(at: Vector3) -> void:
	Audio.play_variant_at("wood_hit", 3, Vector2(at.x, -at.y) / PX, Audio.BUS_WORLD, -10.0, 0.8)

const DRIP_FROM := 0.3                    ## poniżej tylu wody na skórze (`LeechSkin.soak`) nic już nie kapie
const DRIPS := 80                         ## kropel naraz przy pełnej jakości efektów

## Po wynurzeniu z karku i łba leci woda: krople wydłużone w spadku, cieniowane, giną na tafli. Jeden emiter na bossa, stoi w świecie.
func _leech_drip(root: Node3D, actor: Node3D) -> void:
	var p := root.get_node_or_null("Drip") as CPUParticles3D
	if p == null:
		p = CPUParticles3D.new()
		p.name = "Drip"
		p.top_level = true
		p.layers = LAYER_ACTORS
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.emitting = false
		p.lifetime = 0.85
		p.randomness = 0.6
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
		p.direction = Vector3.DOWN
		p.spread = 12.0
		p.initial_velocity_min = 0.1
		p.initial_velocity_max = 0.7
		p.gravity = Vector3(0.0, -9.0, 0.0)
		p.particle_flag_align_y = true
		p.particle_flag_disable_z = true
		p.anim_offset_max = 1.0
		p.color = Color(0.30, 0.30, 0.28, 0.42)
		p.mesh = _gore_mesh(-1000.0, Vector2(0.06, 0.34))
		(p.mesh as QuadMesh).material.set_shader_parameter("roughness", 0.15)
		root.add_child(p)
	var wet := float(actor.call("leech_soak")) if actor != null else 0.0
	p.emitting = wet > DRIP_FROM
	if not p.emitting:
		return
	var count := maxi(1, int(round(float(DRIPS) * Settings.vfx_mult())))
	if p.amount != count:
		p.amount = count
	# górna połowa ciała, od strony kamery: punkty na skórze w bieżącej pozie, więc nic nie kapie z powietrza nad zgiętym karkiem
	var line: PackedVector3Array = actor.call("body_axis")
	var from := PackedVector3Array()
	p.global_position = line[line.size() - 1]
	for k in 24:
		var t := lerpf(0.45, 1.0, fposmod(float(k) * 0.618, 1.0)) * float(line.size() - 1)
		var i := mini(int(t), line.size() - 2)
		var along := (line[i + 1] - line[i]).normalized()
		var side := lerpf(-0.8, 0.8, fposmod(float(k) * 0.382, 1.0))
		var out := Vector3(-along.y, along.x, 0.0) * side
		if out.y > 0.25:                             # z leżącego ciała kapie od spodu, nie z grzbietu
			out = -out
		from.append(line[i].lerp(line[i + 1], t - float(i)) - p.global_position + (out + Vector3(0.0, 0.0, sqrt(1.0 - side * side))) * LeechMotion.BODY_R[i])
	p.emission_points = from
	p.scale_amount_min = 0.35 * wet
	p.scale_amount_max = 1.1 * wet
	(p.mesh as QuadMesh).material.set_shader_parameter("floor_y", _leech_floor(root.position.x / PX))

## Rozdarcie otwarte zmianą fazy (leech_skin.gd): krew tryska z rany i rozchodzi się w wodzie pod nią.
func _leech_bleed(water: LeechWater, opened: Array) -> void:
	for w: Array in opened:
		var at: Vector3 = w[0]
		var out: Vector3 = w[1]
		Vfx.blood(_level, Vector2(at.x, -at.y) / PX, Vector2(out.x, -0.35 - out.y).normalized(), 12)
		water.blood(at.x / PX, clampf(at.z + out.z * 0.6, -0.8, 0.6), 0.8)

const BLOOD_PAD := 60.0                   ## px: tyle za końcem basenu Pijawki krew to jeszcze bryzgi (ugryzienie na brzegu)

## Krew nad basenem Pijawki i przy jego końcach to wydłużone bryzgi zamiast kropel (`Vfx.blood`). Na innych mapach zawsze false.
func pool_blood(pos: Vector2) -> bool:
	for id in _leechfx:
		var b = _leechfx[id][0]
		if is_instance_valid(b) and pos.x > float(b.pool_x0) - BLOOD_PAD and pos.x < float(b.pool_x1) + BLOOD_PAD:
			return true
	return false

## Wydłużone krople cieczy (`Vfx.gore_texture`), cieniowane; nikną na wysokości `floor_y` (m).
func _gore_mesh(floor_y: float, size: Vector2) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = size
	var m := _drop_material(false, true, floor_y)
	m.set_shader_parameter("tex", Vfx.gore_texture())
	m.set_shader_parameter("kinds", float(Vfx.GORE_KINDS))
	m.set_shader_parameter("roughness", 0.35)
	q.material = m
	return q

## Wysokość tafli basenu Pijawki (m) w kolumnie `x` (px), razem z falą; −1000 poza basenem, gdzie krople spadają swobodnie.
func _leech_floor(x: float) -> float:
	for id in _leechfx:
		var b = _leechfx[id][0]
		if is_instance_valid(b) and is_instance_valid(_leechfx[id][2]) and x > float(b.pool_x0) and x < float(b.pool_x1):
			return (_leechfx[id][1] as Node3D).position.y - Liquid3D.LIQUID_SINK + (_leechfx[id][2] as LeechWater).top_at(x)
	return -1000.0

## Skóra Pijawki od strony kamery w punkcie `pos` (px): Z w metrach, −INF, gdy nic tam nie ma. Ciało ma ponad metr promienia, więc krew
## z rany puszczona w płaszczyźnie gry zostawała w środku i wychodziła dopiero za obrysem.
func _leech_front(pos: Vector2) -> float:
	var at := Level3D.px_to_m(pos)
	var z := -INF
	for id in _leechfx:
		var actor = (_enemies.get(id, [null, null]) as Array)[1]
		if not is_instance_valid(actor) or not (actor as Node3D).visible:
			continue
		var line: PackedVector3Array = actor.call("body_axis")
		for i in line.size():
			var r := LeechMotion.BODY_R[mini(i, LeechMotion.BODY_R.size() - 1)]
			var d := Vector2(line[i].x - at.x, line[i].y - at.y).length()
			if d < r:
				z = maxf(z, line[i].z + sqrt(r * r - d * d))
	return z

const WADE_MAX := 0.9                    ## m: gdy fala Pijawki sięga wyżej, kroki po dnie basenu nie pluskają na jej tafli

## Woda areny Pijawki albo null (inna mapa, brak bossa, punkt poza wodą).
func _leech_water_at(pos: Vector2) -> LeechWater:
	if _leechfx.is_empty() or _liquid_kind(pos) != 2:
		return null
	for id in _leechfx:
		if is_instance_valid(_leechfx[id][2]):
			return _leechfx[id][2]
	return null

## Ciało Pijawki przebija taflę (`Vfx.body_splash`): piana, krąg i korona wody, a z nich jasne krople dwóch rozmiarów.
func body_splash(pos: Vector2, strength: float, geyser := false, lean := 0.0) -> void:
	var w := _leech_water_at(pos)
	if w == null:
		for id in _leechfx:                                       # wysoka fala stoi też na brzegach
			if is_instance_valid(_leechfx[id][2]) and ((_leechfx[id][2] as LeechWater).top_at(pos.x) > 0.05 or geyser and is_instance_valid(_leechfx[id][0]) and bool(_leechfx[id][0].call("flooded"))):      # w zapowiedzi fali woda na brzegu faluje do zera
				w = _leechfx[id][2]
		if w == null:
			return
	w.splash(pos.x, strength)
	if geyser:
		w.geyser(pos.x, lean)
		for k in [[22.0, 150.0, 0.25, 0.7, 9.0], [16.0, 90.0, 0.6, 1.2, 15.0]]:            # słup kropel nad gejzerem, węższy niż pluski ciała
			spawn_burst(pos + Vector2(0.0, -4.0), {"color": Color(0.40, 0.39, 0.34, 0.85), "amount": int(float(k[0]) * Settings.vfx_mult()) + 1, "life": 1.1,
				"dir": Vector2(0.8 * lean, -1.0).normalized(), "spread": k[4], "vmin": 70.0, "vmax": float(k[1]) * 1.4, "gravity": Vector2(0.0, 300.0), "smin": k[2], "smax": k[3],
				"shaded": true, "floor_px": pos.y, "box": Vector2(4.0, 1.0), "body": true})
	for k in [[16.0, 95.0, 0.20, 0.55, 26.0], [9.0, 60.0, 0.5, 1.05, 40.0]]:       # sztuk, px/s, rozmiar od–do, rozrzut
		spawn_burst(pos + Vector2(0.0, -2.0), {"color": Color(0.40, 0.39, 0.34, 0.85), "amount": int(float(k[0]) * strength * Settings.vfx_mult()) + 1, "life": 0.8,
			"dir": Vector2.UP, "spread": k[4], "vmin": 40.0, "vmax": float(k[1]) * sqrt(strength) * 1.4, "gravity": Vector2(0.0, 300.0), "smin": k[2], "smax": k[3],
			"shaded": true, "floor_px": pos.y, "box": Vector2(11.0, 0.5), "body": true})

const WIN_FRAME_M := 0.07                ## grubość ramy okna [m]
const WIN_FRAME_D := 0.14                ## głębokość ramy (przy froncie ściany)
const WIN_FRONT_Z := 0.5                 ## front ściany z kafli (jak zamurowane przejście w `_sync_walls`)

## Okna ze szkłem (`window_glass.gd`, znacznik „|"): drewniana rama ze ślemieniem przy froncie ściany i szyba; stłuczona — szyba znika,
## w rogach zostają ostre resztki szkła. Odłamki sypie `Vfx.debris` (jak przy lampie).
func _sync_windows() -> void:
	for n in get_tree().get_nodes_in_group("windows"):
		if not (n is Node2D) or n.is_queued_for_deletion() or _winfx.has(n.get_instance_id()):
			continue
		var h := float(n.get("rows")) * Level3D.T
		var w := Level3D.T
		var root := Node3D.new()
		root.name = "Window"
		root.position = Level3D.px_to_m((n as Node2D).global_position) + Vector3(0.0, 0.0, WIN_FRONT_Z - WIN_FRAME_D * 0.5)
		_world.add_child(root)
		var wood := _timber_mat(Color(0.42, 0.34, 0.27))
		var f := WIN_FRAME_M
		for b in [[Vector3(w, f, WIN_FRAME_D), Vector3(0.0, f * 0.5, 0.0)], [Vector3(w, f, WIN_FRAME_D), Vector3(0.0, h - f * 0.5, 0.0)],
				[Vector3(f, h, WIN_FRAME_D), Vector3(-w * 0.5 + f * 0.5, h * 0.5, 0.0)], [Vector3(f, h, WIN_FRAME_D), Vector3(w * 0.5 - f * 0.5, h * 0.5, 0.0)],
				[Vector3(w, f * 0.7, WIN_FRAME_D * 0.6), Vector3(0.0, h * 0.55, 0.0)], [Vector3(f * 0.7, h, WIN_FRAME_D * 0.6), Vector3(0.0, h * 0.5, 0.0)]]:
			var mi := MeshInstance3D.new()
			mi.mesh = Timber3D.timber_box(b[0])
			mi.material_override = wood
			mi.layers = LAYER_WORLD
			mi.position = b[1]
			root.add_child(mi)
		var glass := StandardMaterial3D.new()
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.albedo_color = Color(0.62, 0.72, 0.74, 0.3)            # brudnawa szyba: widać ją i to, co za nią
		glass.roughness = 0.06
		glass.metallic_specular = 0.9
		glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		var pm := QuadMesh.new()
		pm.size = Vector2(w - f, h - f)
		var pane := MeshInstance3D.new()
		pane.mesh = pm
		pane.material_override = glass
		pane.layers = LAYER_WORLD
		pane.position = Vector3(0.0, h * 0.5, 0.0)
		root.add_child(pane)
		var shards := Node3D.new()                             # resztki szkła w rogach ramy po stłuczeniu
		var rng := RandomNumberGenerator.new()
		rng.seed = String(n.name).hash()
		for k in 4:
			var tri := PrismMesh.new()
			tri.size = Vector3(rng.randf_range(0.18, 0.34), rng.randf_range(0.22, 0.42), 0.006)
			tri.left_to_right = rng.randf()
			var sm := MeshInstance3D.new()
			sm.mesh = tri
			sm.material_override = glass
			sm.layers = LAYER_WORLD
			var sx := (w * 0.5 - f) * (1.0 if k % 2 == 0 else -1.0)
			var top := k >= 2
			sm.position = Vector3(sx - signf(sx) * tri.size.x * 0.4, (h - f - tri.size.y * 0.4) if top else (f + tri.size.y * 0.4), 0.0)
			sm.rotation.z = PI if top else 0.0
			shards.add_child(sm)
		root.add_child(shards)
		_winfx[n.get_instance_id()] = [n, root, pane, shards]
	for id in _winfx.keys():
		var src = _winfx[id][0]
		var root: Node3D = _winfx[id][1]
		if not is_instance_valid(src) or (src as Node).is_queued_for_deletion():
			if is_instance_valid(root):
				root.queue_free()
			_winfx.erase(id)
			continue
		var whole := bool(src.get("intact"))
		(_winfx[id][2] as Node3D).visible = whole
		(_winfx[id][3] as Node3D).visible = not whole

## Lampy na mapach (`lamp.gd`): model stawia `_sync_items`, światło — `_scan_lights` (smugę w powietrzu daje mgła wolumetryczna).
## Tu dochodzi poświata żarówki w scenie.
func _sync_lamps() -> void:
	for n in get_tree().get_nodes_in_group("lamps"):
		if not (n is Node2D) or n.is_queued_for_deletion() or _lampfx.has(n.get_instance_id()):
			continue
		var g := _glow_quad(Color(1.0, 0.8, 0.5, 0.0))
		g.name = "LampGlow"
		(g.material_override as StandardMaterial3D).albedo_texture = _halo()
		g.layers = LAYER_WORLD
		_world.add_child(g)
		_lampfx[n.get_instance_id()] = [n, g]
	for id in _lampfx.keys():
		var src = _lampfx[id][0]
		var g: MeshInstance3D = _lampfx[id][1]
		if not is_instance_valid(src) or (src as Node).is_queued_for_deletion():
			if is_instance_valid(g):
				g.queue_free()
			_lampfx.erase(id)
			continue
		var z := 0.0
		for ch in (src as Node).get_children():                # głębia modelu lampy (ta sama, w której stawia go _sync_items)
			if ch is ItemsHd.ItemMark and _items.has(ch.get_instance_id()):
				z = float(_items[ch.get_instance_id()][3])
		var tt := float(src.get("_t"))
		var f := 0.8 + 0.2 * sin(tt * 9.0) * sin(tt * 3.7)
		g.visible = (src as Node2D).is_visible_in_tree() and src.get("lit") != false        # stłuczona lampa misji: bez poświaty
		g.position = Level3D.px_to_m((src as Node2D).global_position + Vector2(0.0, 11.0)) + Vector3(0.0, 0.0, z + 0.12)
		g.scale = Vector3.ONE * (0.87 + 0.1 * f)
		(g.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.82, 0.55, 0.34 * f)

# ---------------------------------------------------------------- lampki, diody, oczy w mroku, tablica wyników

const FP_EYE_M := 1.5                    ## oględziny: wysokość oczu gracza nad stopami [m]
const FP_Z := 0.75                       ## …i głębia kamery (tuż przed płaszczyzną gry, twarzą do ściany)
const FP_FOV := 62.0                     ## kąt widzenia z oczu gracza [°]
const DREAD_Z := -1.3                    ## oczy w mroku: w głębi sceny, za płaszczyzną gry

## Chowa rysunek 2D węzła (tylko jego własny `_draw`, dzieci zostają) i zapamiętuje go do przywrócenia.
func _hide2d(n) -> void:
	if n != null and is_instance_valid(n) and (n as CanvasItem).self_modulate.a > 0.0:
		(n as CanvasItem).self_modulate = Color(1, 1, 1, 0)
		_hid2d.append(n)

## Przód (największe Z) modelu 3D postawionego przez `_sync_items` dla sprite'a `hd_name` będącego dzieckiem `owner`; NAN, gdy modelu jeszcze nie ma.
func _model_front(owner: Node, hd_name: String) -> float:
	for ch in owner.find_children("*", "", true, false):          # także głębiej (tablica wyników wisi na węźle „Hang”)
		if not (ch is ItemsHd.ItemMark) or String(ch.get_meta("hd_name", "")) != hd_name or not _items.has(ch.get_instance_id()):
			continue
		var root := _items[ch.get_instance_id()][1] as Node3D
		var zmax := -INF
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			var ab: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			zmax = maxf(zmax, ab.end.z)
		if zmax > -INF:
			return zmax
	return NAN

## Świecący punkt (miękki krążek zwrócony do kamery) dopisany do siatki punktów.
func _dot(im: ImmediateMesh, c: Vector3, r: float, col: Color) -> void:
	for k in [0, 1, 2, 2, 1, 3]:
		var u := float(k % 2)
		var v := float(k / 2)
		im.surface_set_uv(Vector2(u, v))
		im.surface_set_color(col)
		im.surface_add_vertex(c + Vector3((u * 2.0 - 1.0) * r, (v * 2.0 - 1.0) * r, 0.0))

## Drobne elementy świata rysowane dotąd na płaskiej nakładce — teraz w scenie 3D (stan czytany z ich skryptów, rysunek 2D chowany):
##  - lampka generatora (czerwona / bursztynowa przy rozruchu / zielona, gdy pracuje) i spaliny z tłumika,
##  - latarnia drezyny, diody min i ładunków, oczy w mroku (`dread.gd`) — świecące punkty,
##  - tablica wyników: kreda rysowana przez `results_wall.gd` do tekstury i położona na powierzchni tablicy (bierze światło lamp).
func _sync_world_fx(delta: float) -> void:
	if _dots_mi == null:
		var dm := _add_mat()
		dm.albedo_texture = _soft()
		_dots_mi = _imm(_world, dm)
		_dots_mi.name = "Dots"
	var im := _dots_mi.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_dot(im, Vector3(0.0, -1000.0, 0.0), 0.001, Color(0, 0, 0, 0))      # siatka nie może być pusta
	# --- generatory
	for g in get_tree().get_nodes_in_group("generators"):
		if not (g is Node2D) or g.get("_hd") == null:
			continue
		var id: int = g.get_instance_id()
		if not _worldfx.has(id):
			var sm := CPUParticles3D.new()                     # spaliny z tłumika pracującego generatora
			sm.name = "GenSmoke"
			sm.emitting = false
			sm.amount = 12
			sm.lifetime = 1.5
			sm.local_coords = false
			var q := QuadMesh.new()
			q.size = Vector2(0.5, 0.5)
			var qm := StandardMaterial3D.new()
			qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			qm.billboard_keep_scale = true
			qm.vertex_color_use_as_albedo = true
			qm.albedo_texture = _soft()
			qm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			q.material = qm
			sm.mesh = q
			sm.direction = Vector3(0.15, 1.0, 0.0)
			sm.spread = 12.0
			sm.initial_velocity_min = 0.8
			sm.initial_velocity_max = 1.4
			sm.gravity = Vector3(0.1, 0.3, 0.0)
			var sc := Curve.new()
			sc.add_point(Vector2(0.0, 0.35))
			sc.add_point(Vector2(1.0, 1.6))
			sm.scale_amount_curve = sc
			var gr := Gradient.new()
			gr.set_color(0, Color(0.55, 0.58, 0.58, 0.0))
			gr.add_point(0.15, Color(0.55, 0.58, 0.58, 0.32))
			gr.set_color(gr.get_point_count() - 1, Color(0.5, 0.52, 0.52, 0.0))
			sm.color_ramp = gr
			sm.layers = LAYER_WORLD
			sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_world.add_child(sm)
			_worldfx[id] = {"src": g, "nodes": [sm], "z": NAN}
		var gf: Dictionary = _worldfx[id]
		if is_nan(float(gf["z"])):
			gf["z"] = _model_front(g, "generator")
		var gz := 0.4 if is_nan(float(gf["z"])) else float(gf["z"]) + 0.03
		var gt := float(g.get("_t"))
		var run: bool = g.get("running") == true
		var busy: bool = not run and g.work.rising()                 # rozruch trwa; cofający się postęp to znów wolna czerwona lampka
		var blink := 0.5 + 0.5 * sin(gt * (14.0 if busy else 3.0))
		var gcol := Color(0.35, 1.0, 0.45) if run else (Color(1.0, 0.7, 0.2, 0.5 + 0.5 * blink) if busy else Color(0.95, 0.22, 0.18, 0.55 + 0.45 * blink))
		var hs := float(g.HD_SCALE)
		var gpos := Level3D.px_to_m((g as Node2D).global_position + Vector2(-4.0, -11.4) * hs)
		if (g as Node2D).is_visible_in_tree():
			_dot(im, gpos + Vector3(0.0, 0.0, gz), 3.2 * PX, Color(gcol.r, gcol.g, gcol.b, gcol.a * 0.35))
			_dot(im, gpos + Vector3(0.0, 0.0, gz + 0.01), 1.1 * PX, gcol)
		var gsm := gf["nodes"][0] as CPUParticles3D
		gsm.emitting = run and (g as Node2D).is_visible_in_tree()
		gsm.position = Level3D.px_to_m((g as Node2D).global_position + Vector2(10.0, -26.5) * hs) + Vector3(0.0, 0.0, gz - 0.25)
	# --- drezyna: latarnia
	for hc in get_tree().get_nodes_in_group("handcar"):
		if not (hc is Node2D) or hc.get("_hd") != true:
			continue
		if not (hc as Node2D).is_visible_in_tree():
			continue
		var on: bool = hc.get("enabled") == true
		var hcol := Color(1.0, 0.85, 0.5) if on else Color(0.5, 0.15, 0.12)
		var hpos := Level3D.px_to_m((hc as Node2D).global_position + (hc.LANTERN as Vector2)) + Vector3(0.0, -Level3D.TRENCH_D, TRACK_ZC + 0.17)      # tuż przed soczewką latarni modelu (drezyna stoi w korycie)
		_dot(im, hpos, (2.2 if on else 1.6) * PX, Color(hcol.r, hcol.g, hcol.b, 0.38 if on else 0.25))      # poświata ledwie większa od soczewki (Ø 0,17 m), obudowa 0,3 m zostaje widoczna
		_dot(im, hpos + Vector3(0.0, 0.0, 0.01), 0.9 * PX, hcol)
	# --- miny i ładunki: dioda
	for pl in get_tree().get_nodes_in_group("placed"):
		if pl.get("_hd") == null or not (pl is Node2D):
			continue
		if not (pl as Node2D).is_visible_in_tree() or pl.get("held") == true:
			continue
		var data: Dictionary = pl.get("_data")
		var pc: Color = data["color"]
		var pt := float(pl.get("_t"))
		var lit: bool
		var lp: Vector2
		if String(pl.get("kind")) == "mine":
			lit = pl.call("is_armed") or fmod(pt * 6.0, 1.0) < 0.5
			lp = Vector2(-5.4 * (-1.0 if (pl.get("dir") as Vector2).x < 0.0 else 1.0) * 0.8, -5.1 * 0.8)
		else:
			lit = fmod(pt * (2.0 + 10.0 * (pt / float(data["fuse"]))), 1.0) < 0.5
			lp = Vector2(0.6, -4.5)
		if lit:
			var ppos := Level3D.px_to_m((pl as Node2D).global_position + lp) + Vector3(0.0, 0.0, 0.55)
			_dot(im, ppos, 1.9 * PX, Color(pc.r, pc.g, pc.b, 0.45))
			_dot(im, ppos + Vector3(0.0, 0.0, 0.01), 0.7 * PX, Color(1.0, 0.85, 0.7, 0.95))
	# --- oczy w mroku
	var dread := _named_node("Dread")
	var eyes = dread.get("_eyes") if dread != null else null
	if eyes != null and is_instance_valid(eyes) and not ResultScreen.showing():     # pod raportem po akcji oczy w lesie należą do Stalkera (_sync_lurker)
		if (eyes as Node2D).visible and float(dread.get("_eyes_life")) > 0.0:
			var el := float(dread.get("_eyes_life"))
			var ea := minf(float(dread.get("_eyes_age")) / 0.6, 1.0) * 0.55
			if el < 0.5 and int(el * 14.0) % 2 == 0:
				ea = 0.0
			var epos := Level3D.px_to_m((eyes as Node2D).global_position) + Vector3(0.0, 0.0, DREAD_Z)
			for ex in [-3.0, 3.0]:
				_dot(im, epos + Vector3(ex * PX, 0.0, 0.0), 2.6 * PX, Color(1.0, 0.92, 0.6, ea * 0.5))
				_dot(im, epos + Vector3(ex * PX, 0.0, 0.01), 1.2 * PX, Color(1.0, 0.92, 0.6, ea))
	im.surface_end()
	# --- tablica wyników: kreda z `results_wall.gd` w teksturze na powierzchni tablicy
	_surf_t -= delta
	var refresh := _surf_t <= 0.0
	if refresh:
		_surf_t = 0.4
	for rw in get_tree().get_nodes_in_group("results_wall"):
		var ov = rw.get("_ov")
		if not (rw is Node2D) or ov == null or _geo_key == "":
			continue
		_hide2d(ov)
		var id: int = rw.get_instance_id()
		if _worldfx.has(id) and not is_instance_valid(_worldfx[id]["nodes"][1]):
			for wn in _worldfx[id]["nodes"]:
				if is_instance_valid(wn):
					(wn as Node).queue_free()
			_worldfx.erase(id)
		if not _worldfx.has(id):
			var rect := Rect2(-56.0, -64.0, 112.0, 58.0)       # pole tablicy w px świata (jak w `_draw_content`)
			var k := 8.0
			var vp := SubViewport.new()
			vp.name = "ResultsChalk"
			vp.size = Vector2i(int(rect.size.x * k), int(rect.size.y * k))
			vp.transparent_bg = true
			vp.disable_3d = true
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			if "oversampling_override" in vp:
				vp.set("oversampling_override", k)             # ostre litery przy powiększeniu
			var ci := Node2D.new()
			ci.name = "Chalk"
			ci.position = -rect.position * k
			ci.scale = Vector2(k, k)
			ci.draw.connect(func() -> void:
				if is_instance_valid(rw):
					rw.call("_draw_content", ci))
			vp.add_child(ci)
			add_child(vp)
			var board := MeshInstance3D.new()
			board.name = "ResultsText"
			var bq := QuadMesh.new()
			bq.size = rect.size * PX * _rw_scale(rw)
			board.mesh = bq
			var bmat := StandardMaterial3D.new()
			bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			bmat.albedo_texture = vp.get_texture()
			bmat.roughness = 1.0
			bmat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			bmat.emission_enabled = true                       # kreda lekko czytelna także poza światłem lampy
			bmat.emission_texture = vp.get_texture()
			bmat.emission_energy_multiplier = 0.05
			board.material_override = bmat
			board.layers = LAYER_WORLD
			board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_geo.add_child(board)
			_worldfx[id] = {"src": rw, "nodes": [vp, board], "z": NAN, "rect": rect}
		var wf: Dictionary = _worldfx[id]
		if is_nan(float(wf["z"])):
			wf["z"] = _model_front(rw, "results_board")
		var bd := wf["nodes"][1] as MeshInstance3D
		bd.visible = not is_nan(float(wf["z"]))
		if bd.visible:
			var rc: Rect2 = wf["rect"]
			bd.position = Level3D.px_to_m((ov as Node2D).global_position + rc.get_center() * _rw_scale(rw))      # nakładka wisi z tablicą (LIFT_PX)
			bd.position.z = float(wf["z"]) + 0.012
		if refresh:
			var vp2 := wf["nodes"][0] as SubViewport
			(vp2.get_child(0) as Node2D).queue_redraw()
			vp2.render_target_update_mode = SubViewport.UPDATE_ONCE

## Skala ściany wyników (`results_wall.gd` SCALE; 1 bez stałej).
func _rw_scale(rw: Node) -> float:
	var sc = rw.get("SCALE")
	return float(sc) if sc != null else 1.0

# ---------------------------------------------------------------- gniazda, pierścień alarmu, pył w powietrzu

## Żar unoszący się nad gniazdem (widać je z daleka w mroku): iskry 3D zamiast cząsteczek 2D z `nest.gd` (te są chowane).
func _sync_nests() -> void:
	for n in get_tree().get_nodes_in_group("nests"):
		if not (n is Node2D) or n.is_queued_for_deletion() or _nestfx.has(n.get_instance_id()):
			continue
		var p := CPUParticles3D.new()
		p.name = "NestEmbers"
		p.amount = 24
		p.lifetime = 1.8
		p.local_coords = false
		var q := QuadMesh.new()
		q.size = Vector2(0.09, 0.09)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = _soft()
		q.material = m
		p.mesh = q
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(12.0 * PX, 3.0 * PX, 0.35)
		p.direction = Vector3.UP
		p.spread = 25.0
		p.initial_velocity_min = 6.0 * PX
		p.initial_velocity_max = 16.0 * PX
		p.gravity = Vector3(0.0, 4.0 * PX, 0.0)
		p.scale_amount_min = 0.4
		p.scale_amount_max = 1.5
		var gr := Gradient.new()                              # kolor porów i oczu Żyły (enemy3d.gd `nest`)
		gr.set_color(0, Color(1.0, 0.36, 0.06, 0.0))
		gr.add_point(0.15, Color(1.0, 0.34, 0.06, 0.9))
		gr.set_color(gr.get_point_count() - 1, Color(0.9, 0.12, 0.02, 0.0))
		p.color_ramp = gr
		p.layers = LAYER_WORLD
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(p)
		_nestfx[n.get_instance_id()] = [n, p]
	for id in _nestfx.keys():
		var src = _nestfx[id][0]
		var p: CPUParticles3D = _nestfx[id][1]
		if not is_instance_valid(src) or (src as Node).is_queued_for_deletion():
			if is_instance_valid(p):
				p.queue_free()
			_nestfx.erase(id)
			continue
		p.emitting = (src as Node2D).is_visible_in_tree() and (src.get("alive") == null or src.get("alive") == true)
		p.position = Level3D.px_to_m((src as Node2D).global_position + Vector2(0.0, -16.0)) + Vector3(0.0, 0.0, 0.3 + _nest_lift(id))

## Krzyki wrogów w 3D (do 1.7.566 płaskie tarcze i pierścienie w płaszczyźnie gry — wyglądały jak 2D):
## • fala alarmu (`enemy.gd: _ring`, gdy stwór krzyczy: Podsłuchacz, wybuch fali Kapłana) — kula jak krzyk gracza, w czerwieni;
## • pole ochronne Podsłuchacza w trakcie krzyku (`shield_up`) — bańka wokół tułowia, przy opadnięciu pęka na zewnątrz;
## • zapowiedź fali Kapłana (`view_info()["tele"]` = promień w px) — sonar o stałym zasięgu: stały brzeg strefy na podłodze i ścianach,
##   fale ściągane od brzegu do niego (nabiera powietrza) — gracz widzi, dokąd się cofnąć;
## • światło i drobiny Kapłana w leczeniu i wezwaniu (priest_fx.gd).
## Do 1.7.566 zapowiedź i wiązki w ogóle się nie rysowały: `view_info` pytano tylko o wrogów z podniesioną tarczą, a ma ją tylko Podsłuchacz.
func _sync_enemy_rings() -> void:
	if _ring_mi == null:
		var soft := _add_mat()
		soft.albedo_texture = PriestFx.glow_texture()
		_ring_mi = _imm(_world, soft)
		_ring_mi.name = "EnemyBeams"
	var im := _ring_mi.mesh as ImmediateMesh
	im.clear_surfaces()
	_priest_fx.begin()
	var dt := get_process_delta_time()
	var now := Time.get_ticks_msec() * 0.001
	var calm := Settings.reduce_fx
	var seen_alarm := {}
	var seen_shield := {}
	var seen_tele := {}
	for n: Node2D in _crowd():
		var dfn = n.get("_def")
		if not (dfn is Dictionary):
			continue                                               # Stalker, Żyła, Pijawka, gniazda — nie krzyczą jak zwykli wrogowie
		var id := n.get_instance_id()
		var pos := (n as Node2D).global_position
		var size: Vector2 = (dfn as Dictionary)["size"]
		var rv = n.get("_ring")
		if rv != null and float(rv) > 0.0:
			seen_alarm[id] = true
			var mi := _fx_pool(_alarmfx, id, func() -> MeshInstance3D: return Pulse3D.make_wave(true, LAYER_WORLD))
			var k := clampf(1.0 - float(rv) / ALARM_T, 0.0, 1.0)
			var reach := float((dfn as Dictionary).get("ring_r", 70.0)) * PX
			var from := 8.0 * PX
			if (dfn as Dictionary).has("shield"):
				from = _shield_height(n as Node2D, size) * SHIELD_R + ALARM_GAP      # Podsłuchacz: fala rusza od brzegu bańki, sylwetki nie zasłania
				reach += from
			var r := from + (reach - from) * (1.0 - pow(1.0 - k, 2.2)) if from > 8.0 * PX else from + reach * (1.0 - pow(1.0 - k, 2.2))
			Pulse3D.place(mi, Level3D.px_to_m(pos + Vector2(0.0, -size.y * 0.7)), r, reach + 0.8,
				{"tint": ALARM_TINT, "fade": pow(1.0 - k, 1.2), "width": 0.22 + 0.3 * k, "distort": 0.0 if calm else 0.7})
		var bk := String((dfn as Dictionary).get("behavior", ""))
		if bk != "listener" and bk != "priest" or not n.has_method("view_info"):
			continue                                               # view_info co klatkę dla stu wrogów to koszt bez korzyści
		var info: Dictionary = n.view_info()
		if bool(info.get("shield", false)):
			seen_shield[id] = true
			var sh: Array = _shieldfx.get(id, [])
			if sh.is_empty() or not is_instance_valid(sh[0]):
				var b := Pulse3D.make_shield(LAYER_WORLD)
				_world.add_child(b)
				var past := float(((dfn as Dictionary).get("shield", {}) as Dictionary).get("time", 0.0)) - float(info.get("shield_left", 0.0))
				sh = [b, maxf(past, 0.0), -1.0, int(info.get("hit_seq", 0)), 0.0, 0.0, 0.0, int(info.get("resets", 0))]      # dołączający w środku krzyku: pole już stoi
				_shieldfx[id] = sh
			sh[1] = float(sh[1]) + dt
			sh[2] = -1.0
			sh[5] = float(info.get("shield_left", 0.0))             # u klienta między paczkami odlicza je zachowanie (`enemy_listener.gd: present`)
			var grow := 1.0 - pow(1.0 - clampf(float(sh[1]) / SHIELD_IN, 0.0, 1.0), 3.0)
			# ostatnie SHIELD_WARN s ochrony: pole rzednie, gracz widzi, że zaraz puści
			sh[6] = grow * (1.0 - 0.5 * smoothstep(SHIELD_WARN, 0.0, float(sh[5])))
			_place_shield(sh[0], n as Node2D, size, 0.7 + 0.3 * grow, sh[6])
			_shield_hit(sh, info, dt, _shield_height(n as Node2D, size))
		var tele := float(info.get("tele", 0.0))
		if tele > 0.0:
			seen_tele[id] = true
			var tm := _fx_pool(_telefx, id, func() -> MeshInstance3D: return Pulse3D.make_wave(false, LAYER_WORLD))
			var tr := tele * PX
			var tp := 0.5 + 0.5 * sin(now * 20.0)
			var pull := fmod(now * TELE_PULL, 1.0)                  # fala ściągana od brzegu do Kapłana
			Pulse3D.place(tm, Level3D.px_to_m(pos + Vector2(0.0, -size.y * 0.5)), tr * (1.0 - pull), tr,
				{"tint": TELE_TINT, "max_r": tr, "width": 0.3, "edge": 0.75 + 0.25 * tp, "fade": 1.0, "lines": 0.0, "ground": 1.0, "feet": Level3D.px_to_m(pos).y})
		var pair: Array = _enemies.get(id, [])
		if bk == "priest" and pair.size() > 1 and is_instance_valid(pair[1]) and (pair[1] as Node3D).visible:
			_priest_fx.priest(im, pair[1], info, _heal_aim, Level3D.px_to_m(pos).y, now, calm)
	_priest_fx.shards(im, dt, _priest_resets, calm)
	_priest_fx.end(im)
	_fx_sweep(_alarmfx, seen_alarm)
	_fx_sweep(_telefx, seen_tele)
	# tarcza, która właśnie opadła: pęka — rośnie i gaśnie w SHIELD_OUT s, także nad zabitym w polu. Stwór zniknął albo restart misji
	# (`resets`, w dowolnej chwili krzyku i pękania) — od razu precz
	for id in _shieldfx.keys():
		if seen_shield.has(id):
			continue
		var sh: Array = _shieldfx[id]
		var src = instance_from_id(id) if is_instance_id_valid(id) else null
		if not is_instance_valid(sh[0]) or src == null or not (src as Node2D).is_inside_tree() \
				or (not (src as Node2D).is_visible_in_tree() and bool(src.get("alive"))) \
				or int((src.call("view_info") as Dictionary).get("resets", 0)) != int(sh[7]):
			if is_instance_valid(sh[0]):
				(sh[0] as Node).queue_free()
			_shieldfx.erase(id)
			continue
		sh[2] = maxf(float(sh[2]), 0.0) + dt
		var u := float(sh[2]) / SHIELD_OUT
		if u >= 1.0 or float(sh[1]) <= 0.0:
			(sh[0] as Node).queue_free()
			_shieldfx.erase(id)
			continue
		var dfn2 = src.get("_def")
		var size2: Vector2 = (dfn2 as Dictionary)["size"] if dfn2 is Dictionary else Vector2(12, 24)
		_place_shield(sh[0], src as Node2D, size2, 1.0 + 0.22 * u, float(sh[6]) * (1.0 - u), maxf(u, 0.01))      # od jasności, w której pole puściło — bez błysku
		sh[1] = 1.0                                               # po pęknięciu nie „rośnie” od nowa, gdy krzyk wróci za chwilę

## Środek ciała leczonego Trzoska w świecie: z modelu (pas głębi, skok), a bez niego z symulacji; null, gdy go nie ma.
func _heal_aim(id: int) -> Variant:
	var n = instance_from_id(id) if is_instance_id_valid(id) else null
	if not (n is Node2D):
		return null
	var half := ((n.get("_def") as Dictionary)["size"] as Vector2).y * 0.5
	var pair: Array = _enemies.get(id, [])
	if pair.size() > 1 and is_instance_valid(pair[1]) and (pair[1] as Node3D).visible:
		return (pair[1] as Node3D).global_position + Vector3(0.0, half * PX, 0.0)
	return Level3D.px_to_m((n as Node2D).global_position + Vector2(0.0, -half))

func _priest_resets(id: int) -> int:
	var n = instance_from_id(id) if is_instance_id_valid(id) else null
	return int((n.get("_beh") as Object).get("resets")) if n is Node2D and (n as Node2D).is_inside_tree() else -1

const ALARM_T := 0.7                     ## czas fali alarmu [s] = `enemy.gd: _scream_fx` `_ring` na starcie
const ALARM_TINT := Color(1.0, 0.42, 0.28)   ## fala alarmu wroga (gracz: ciepła żółć)
const TELE_TINT := Color(1.0, 0.72, 0.3, 0.85)   ## zapowiedź fali Kapłana
const TELE_PULL := 1.8                   ## fal zapowiedzi na sekundę (ściąganych do Kapłana)
const SHIELD_TINT := Color(0.55, 0.82, 1.0)
const SHIELD_IN := 0.16                  ## rozrost bańki po krzyku [s]
const SHIELD_OUT := 0.22                 ## odłamki bańki po opadnięciu pola [s]
const SHIELD_WARN := 0.35                ## rzednięcie pola przed końcem ochrony [s]
const SHIELD_HIT := 0.32                 ## krąg po trafieniu w pole [s]
const ALARM_GAP := 0.3                   ## odstęp fali alarmu od brzegu bańki na starcie [m]
const SHIELD_R := 0.62                   ## promień bańki × wysokość modelu 3D: mieści całą postać w każdej klatce animacji krzyku
const SHIELD_Z_M := 1.0                  ## półoś bańki w głąb [m]: pełna kula wystawałaby przed przekrój skały (z = 1,1 m)

## Bańka pola ochronnego wokół całego stwora: kula o stałej wielkości — środek w połowie wysokości modelu 3D, promień SHIELD_R tej
## wysokości (do 1.7.567 promień z wysokości strefy trafień, niższej niż model: głowa i uszy w animacji krzyku wystawały górą).
## Wysokość modelu (siatka spoczynkowa, z uszami) liczona raz, przy pierwszym ustawieniu bańki — rozmiar nie zmienia się w trakcie
## animacji. Bez modelu — strefa trafień × 1,2. `s` skala (rozrost / pęknięcie), `fade` jasność.
## `burst` > 0 — pęknięcie (odłamki).
func _place_shield(mi: MeshInstance3D, src: Node2D, size: Vector2, s: float, fade: float, burst := 0.0) -> void:
	var h := _shield_height(src, size)
	var r := h * SHIELD_R
	mi.position = Level3D.px_to_m(src.global_position) + Vector3(0.0, h * 0.5, 0.0)
	mi.scale = Vector3(r, r, minf(r, SHIELD_Z_M)) * s
	var m := mi.material_override as ShaderMaterial
	m.set_shader_parameter("tint", SHIELD_TINT)
	m.set_shader_parameter("fade", fade)
	m.set_shader_parameter("burst", burst)
	m.set_shader_parameter("pulse", 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012))
	mi.visible = true

## Trafienie, które stłumiło pole (`hit_seq` i bit HIT_FIELD z kontraktu widoku): krąg od miejsca kuli. `sh` jak w `_shieldfx`, `h` — wysokość stwora [m].
func _shield_hit(sh: Array, info: Dictionary, dt: float, h: float) -> void:
	var m := (sh[0] as MeshInstance3D).material_override as ShaderMaterial
	var seq := int(info.get("hit_seq", 0))
	sh[4] = maxf(0.0, float(sh[4]) - dt)
	if seq > int(sh[3]) and int(info.get("hit_zone", 0)) & Enemy3D.HIT_FIELD != 0:
		var at: Vector2 = info.get("hit_at", Vector2.ZERO)
		var up := clampf((-at.y * PX - h * 0.5) / (h * SHIELD_R), -0.8, 0.8)
		var side := float(info.get("hit_from", 0))
		if float(sh[4]) < SHIELD_HIT * 0.5:                    # ogień ciągły (co 0,1 s): krąg najpierw się rozchodzi, zamiast stać jako plama
			m.set_shader_parameter("hit_dir", Vector3(side * sqrt(1.0 - up * up), up, 0.45).normalized())
			sh[4] = SHIELD_HIT
	sh[3] = seq
	m.set_shader_parameter("hit", float(sh[4]) / SHIELD_HIT)
	m.set_shader_parameter("hit_amp", 0.5 if Settings.reduce_fx else 1.0)

## Wysokość modelu 3D stwora [m], liczona raz (siatka spoczynkowa z uszami); bez modelu — strefa trafień × 1,2, do ponownego sprawdzenia.
func _shield_height(src: Node2D, size: Vector2) -> float:
	if src.has_meta("shield_h"):
		return float(src.get_meta("shield_h"))
	var hgt := size.y * PX * 1.2
	var pr: Array = _enemies.get(src.get_instance_id(), [])
	if pr.size() < 2 or pr[1] == null or not is_instance_valid(pr[1]):
		return hgt
	var box := AABB()
	var any := false
	for m3 in (pr[1] as Node3D).find_children("*", "MeshInstance3D", true, false):
		var g := m3 as MeshInstance3D
		if g.mesh == null:
			continue
		var wb := g.global_transform * g.get_aabb()
		box = wb if not any else box.merge(wb)
		any = true
	if any:
		hgt = maxf(hgt, box.size.y)
		src.set_meta("shield_h", hgt)
	return hgt

## Kula z puli efektów (id źródła → MeshInstance3D); brak albo zwolniona — tworzy nową przez `make`.
func _fx_pool(pool: Dictionary, id: int, make: Callable) -> MeshInstance3D:
	var mi = pool.get(id)
	if mi == null or not is_instance_valid(mi):
		mi = make.call()
		_world.add_child(mi)
		pool[id] = mi
	return mi

## Chowa kule źródeł, które w tej klatce nic nie pokazały; źródło zniknęło — zwalnia kulę.
func _fx_sweep(pool: Dictionary, seen: Dictionary) -> void:
	for id in pool.keys():
		if seen.has(id):
			continue
		var mi = pool[id]
		if mi == null or not is_instance_valid(mi):
			pool.erase(id)
		elif not is_instance_id_valid(id):
			(mi as Node).queue_free()
			pool.erase(id)
		else:
			(mi as Node3D).visible = false

# ---------------------------------------------------------------- fale: krzyk i skaner „Sowa” (pulse3d.gd)

const SCREAM_R_M := 6.0                  ## zasięg widocznej fali krzyku [m] (do 1.7.565 okrąg 2D do 58 px ≈ 4,7 m)
const SCREAM_T := 0.6                    ## czas fali [s] = `player.gd: _scream_ring` na starcie
const SCREAM_UP_PX := 18.0               ## źródło krzyku nad stopami [px] (usta)
const SCAN_HOT := Color(1.0, 0.35, 0.3)  ## wróg-zagrożenie na skanerze
const SCAN_CALM := Color(0.95, 0.9, 0.55)    ## reszta (gniazda, uśpieni)
const SCAN_FIND := Color(0.45, 0.95, 1.0)    ## zakopana drobnica (metal w ziemi)
const SCAN_FIND_RARE := Color(1.0, 0.72, 0.3)  ## zakopana cenna znajdźka (K2: ciepły romb i głębokość)

## Krzyk gracza (`player.gd: _scream_fx`, widzą go wszyscy): kula od ust — czoło fali przesuwa się po ścianach i podłodze, brzeg kuli
## w powietrzu lekko załamuje obraz. Szybki start i wyhamowanie (dźwięk traci energię), całość gaśnie w 0,6 s.
func _sync_screams() -> void:
	var seen := {}
	for p in get_tree().get_nodes_in_group("players"):
		if not (p is Node2D) or not is_instance_valid(p):
			continue
		var ring := float(p.get("_scream_ring")) if p.get("_scream_ring") != null else 0.0
		if ring <= 0.0 or not (p as Node2D).is_visible_in_tree():
			continue
		var id := p.get_instance_id()
		seen[id] = true
		var mi := _fx_pool(_screamfx, id, func() -> MeshInstance3D: return Pulse3D.make_wave(true, LAYER_WORLD))
		var k := clampf(1.0 - ring / SCREAM_T, 0.0, 1.0)
		var r := SCREAM_R_M * (1.0 - pow(1.0 - k, 2.6))
		var c := Level3D.px_to_m(_vis_pos(p as Node2D) + Vector2(0.0, -SCREAM_UP_PX))
		Pulse3D.place(mi, c, r, r + 0.8, {"fade": pow(1.0 - k, 1.3), "width": 0.25 + 0.35 * k,
			"distort": 0.0 if Settings.reduce_fx else 1.0})
	_fx_sweep(_screamfx, seen)

## Skaner „Sowa” lokalnego gracza (scanner_view.gd mówi, co widać): fala sonaru po powierzchniach do brzegu zasięgu z jego stałym śladem,
## modele wrogów prześwietlone przez ściany (czerwone — zagrożenie, żółte — reszta; błysk, gdy mija je fala), zakopane znajdźki jako
## obracające się romby 3D w skale. Wróg bez modelu albo ukryty (uśpiony Stalker przy perku „Scout”) dostaje pudło na miarę strefy trafień.
func _sync_scanner() -> void:
	var sv: Node = null
	for p in get_tree().get_nodes_in_group("players"):
		if is_instance_valid(p) and p.get("is_bot") == false and (p as Node).is_multiplayer_authority():
			var v = p.get("_scan_view")
			if v != null and is_instance_valid(v) and bool(v.call("active")):
				sv = v
			break
	if _scan_marks == null:
		_scan_marks = _imm(_world, Pulse3D.make_marks())
		_scan_marks.name = "ScanMarks"
		_xray_mat = [Pulse3D.make_xray(SCAN_CALM), Pulse3D.make_xray(SCAN_HOT)]
	var want := {}
	if sv == null:
		if _sonar != null:
			_sonar.visible = false
		_scan_mk.flush(_scan_marks.mesh as ImmediateMesh)
		for l in _scan_labels:
			(l as Label3D).visible = false
		_xray_apply(want)
		return
	if _sonar == null:
		_sonar = Pulse3D.make_wave(false, LAYER_WORLD)
		_world.add_child(_sonar)
	var c := Level3D.px_to_m(sv.call("center"))
	var reach := float(sv.call("range_px")) * PX
	var pulse := float(sv.call("pulse"))
	var fade := float(sv.call("fade"))
	var front := reach * pulse
	Pulse3D.place(_sonar, c, front, reach, {"max_r": reach, "fade": fade, "tint": Color(SCAN_CALM, 0.6), "width": 0.22, "edge": 0.16})
	for m in _xray_mat:
		m.set_shader_parameter("center", c)
		m.set_shader_parameter("pulse", front)
		m.set_shader_parameter("fade", fade)
	var spin := Time.get_ticks_msec() * 0.0012
	for t in sv.call("enemies"):
		var n: Node2D = t["node"]
		var hot: bool = t["hot"]
		var pair = _enemies.get(n.get_instance_id())
		var model: Node3D = pair[1] if pair != null and pair[1] != null and is_instance_valid(pair[1]) else null
		if model != null and model.is_visible_in_tree() and not bool(t["scouted"]):
			want[n.get_instance_id()] = [model, _xray_mat[1 if hot else 0]]
			continue
		var sz: Vector2 = t["size"]
		var col := SCAN_HOT if hot else SCAN_CALM
		var foot := Level3D.px_to_m(n.global_position)
		var ping := _scan_ping(foot + Vector3(0.0, sz.y * PX * 0.5, 0.0), c, front)
		Pulse3D.add_box(_scan_mk, foot, Vector3(sz.x * PX, sz.y * PX, 0.5),
			Color(col, (0.12 + 0.25 * ping) * fade), Color(col, (0.55 + 0.4 * ping) * fade))
	var nl := 0
	for f in sv.call("finds"):
		var small: bool = f["small"]
		var fp := Level3D.px_to_m(f["pos"])
		var ping := _scan_ping(fp, c, front)
		var a := (0.55 + 0.45 * ping) * fade * (0.5 if small else 1.0)
		var col := SCAN_FIND if small else SCAN_FIND_RARE              # K2: cenna — ciepły romb, drobnica — blady
		Pulse3D.add_octa(_scan_mk, fp, (2.5 if small else 4.0) * PX * 1.6, spin + fp.x, Color(col, a * 0.3), Color(col, a))
		var depth := float(f.get("depth", -1.0))
		if depth > 0.0 and not small:
			_scan_depth_label(nl, fp, depth, Color(col, (0.7 + 0.3 * ping) * fade))
			nl += 1
	for i in range(nl, _scan_labels.size()):
		(_scan_labels[i] as Label3D).visible = false
	_scan_mk.flush(_scan_marks.mesh as ImmediateMesh)
	_xray_apply(want)

## K2: napis głębokości „2 m” przy rombie cennej znajdźki (`i` — kolejny z puli `_scan_labels`). Bez cieniowania, przez ściany jak romb.
func _scan_depth_label(i: int, at: Vector3, depth: float, col: Color) -> void:
	while _scan_labels.size() <= i:
		var l := Label3D.new()
		l.font_size = 40
		l.pixel_size = 0.006
		l.shaded = false
		l.no_depth_test = true
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.outline_size = 6
		l.outline_modulate = Color(0.0, 0.0, 0.0, 0.8)
		l.layers = LAYER_WORLD
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var font := UiTheme.heading_font()
		if font != null:
			l.font = font
		_world.add_child(l)
		_scan_labels.append(l)
	var lb := _scan_labels[i] as Label3D
	lb.visible = true
	lb.text = UiTheme.num_text("%s m" % String.num(depth, 1).trim_suffix(".0"))
	lb.position = at + Vector3(0.0, 4.0 * PX * 1.6 + 0.18, 0.0)
	lb.modulate = col
	lb.outline_modulate = Color(0.0, 0.0, 0.0, 0.8 * col.a)

## Jasność błysku, gdy czoło fali mija punkt (0..1).
static func _scan_ping(p: Vector3, c: Vector3, front: float) -> float:
	return 1.0 - clampf(absf(p.distance_to(c) - front) / 2.0, 0.0, 1.0)

## Nakładki prześwietlenia: `want` = id wroga → [model, materiał]. Nakładka zdejmowana tylko wtedy, gdy wciąż jest nasza.
func _xray_apply(want: Dictionary) -> void:
	for id in _xray.keys():
		var cur: Array = _xray[id]
		if want.has(id) and want[id][0] == cur[0] and want[id][1] == cur[2]:
			continue
		for mi in cur[1]:
			if is_instance_valid(mi) and (mi as GeometryInstance3D).material_overlay == cur[2]:
				(mi as GeometryInstance3D).material_overlay = null
		_xray.erase(id)
	for id in want.keys():
		if _xray.has(id):
			continue
		var model: Node3D = want[id][0]
		var mat: ShaderMaterial = want[id][1]
		var used: Array = []
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			if (mi as GeometryInstance3D).material_overlay == null:
				(mi as GeometryInstance3D).material_overlay = mat
				used.append(mi)
		_xray[id] = [model, used, mat]

# ---------------------------------------------------------------- pył finału kopalni

const WS_LAMP_PX := 56.0                 ## wysokość lampy warsztatu nad podłogą [px świata]
const WS_LAMP_Z := -0.85                 ## głębia lampy warsztatu: nad ławą pod ścianą z narzędziami
## Pył kopalni w finale (`_sync_mine_dust`): widać go tylko w świetle. Bez własnej poświaty (ciemny chodnik zostaje czarny), albedo przygaszone,
## a światło każdej lampy przechodzi przez miękkie kolano (`knee`): przy lampie pył jaśnieje do barwy światła, ale nie przepala się do bieli,
## nawet gdy kilkanaście warstw nakłada się w jednym miejscu. Rozpraszanie w przód (`fwd`): pod światło (lampa za pyłem) drobiny świecą mocniej
## niż oświetlone od strony kamery — tak jak kurz w snopie. Kształt cząsteczki liczony w shaderze (Gauss bez twardego środka). Wariant smugi
## (//STREAK) stoi pionowo i obraca się tylko wokół osi Y do kamery: długi, wąski quad rozmyty na końcach — strużka sypiącego się urobku jako
## ciągła, rzednąca w dół zasłona zamiast sznura kul.
const MINE_DUST_SHADER := """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled;
//STREAK
uniform float albedo_k = 1.0;
uniform float knee = 1.8;
uniform float fwd = 1.2;
void vertex() {
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
#ifdef STREAK
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz;
	vec3 side = normalize(cross(up, to_cam));
	mat4 w = mat4(vec4(side, 0.0), vec4(up, 0.0), vec4(cross(side, up), 0.0), MODEL_MATRIX[3]);
#else
	mat4 w = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
#endif
	MODELVIEW_MATRIX = VIEW_MATRIX * w * mat4(vec4(sc.x, 0.0, 0.0, 0.0), vec4(0.0, sc.y, 0.0, 0.0), vec4(0.0, 0.0, sc.z, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment() {
	vec2 d = UV * 2.0 - 1.0;
#ifdef STREAK
	float a = exp(-d.x * d.x * 2.6) * (1.0 - smoothstep(0.2, 1.0, abs(d.y)));
#else
	float a = exp(-dot(d, d) * 4.0);
#endif
	ALBEDO = COLOR.rgb * albedo_k;
	ALPHA = COLOR.a * a;
}
void light() {
	vec3 l = ATTENUATION * LIGHT_COLOR;
	float f = max(dot(LIGHT, -VIEW), 0.0);
	l *= 0.6 + fwd * f * f;
	DIFFUSE_LIGHT += l / (1.0 + max(l.r, max(l.g, l.b)) / knee);
}
"""
const DUST_COLS := 13                    ## pół szerokości pasa stropu wokół kamery, z którego sypie się pył [kafle]
const DUST_ROWS := 8                     ## pół wysokości tego pasa [kafle]

## Finał kopalni (`mission.finale`: trzeci nieśmiertelnik, zawał rampy, wyjście szybem): pył sypie się ze stropów wokół kamery.
## Źródłem jest spód litych kafli nad wolną przestrzenią (z mapy), więc pył leci tylko pod ziemią — na powierzchni, pod gołym niebem, go nie ma.
## Dwie warstwy: drobny pył z całego stropu i gęstsze strużki z kilku pęknięć (stałych dla miejsca). Cząsteczki są oświetlane — widać je w latarce i flarach.
func _sync_mine_dust() -> void:
	var m := get_tree().get_first_node_in_group("mission")
	var can: bool = Settings.quality_idx >= 1 and Settings.fx_mult() > 0.0 and not _rows.is_empty()
	var on: bool = m != null and m.get("finale") == true and can
	if _mine_dust.is_empty():
		# mapa z finałem: pył budowany od razu (wyłączony) — budowa w chwili zawału to ok. 65 ms przestoju razem z wypuszczeniem grup
		var fs = _level.get("finale_spawns")
		if not (on or (can and fs is Array and not (fs as Array).is_empty())):
			return
		for i in 2:
			var sh := Shader.new()
			sh.code = MINE_DUST_SHADER.replace("//STREAK", "#define STREAK" if i == 1 else "")
			var mat := ShaderMaterial.new()
			mat.shader = sh
			var p := CPUParticles3D.new()
			p.name = "MineDust" if i == 0 else "MineDustStreams"
			p.emitting = false
			p.local_coords = false
			# drobny pył: dużo drobin różnej wielkości (quad 2–16 cm, widoczna plamka ok. połowy) i jasności, opada wolno i rozwiewa się; smugi: wąskie, długie quady gęsto jeden
			# za drugim, więc strużka jest ciągła i rzednie w dół (rośnie wszerz i gaśnie) zamiast kul sznurem
			p.amount = 520 if i == 0 else 900
			p.lifetime = 1.9 if i == 0 else 1.3                 # krótko: pył rozwiewa się w połowie wysokości chodnika, nie przelatuje przez podłogi
			var q := QuadMesh.new()
			q.size = Vector2(0.06, 0.06) if i == 0 else Vector2(0.4, 0.8)
			q.material = mat
			p.mesh = q
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
			p.direction = Vector3.DOWN
			p.spread = 25.0 if i == 0 else 7.0
			p.initial_velocity_min = 0.1 if i == 0 else 0.9
			p.initial_velocity_max = 0.6 if i == 0 else 1.5
			p.gravity = Vector3(0.0, -1.0 if i == 0 else -2.2, 0.0)
			p.damping_min = 0.2 if i == 0 else 0.0
			p.damping_max = 0.6 if i == 0 else 0.3
			p.scale_amount_min = 0.4 if i == 0 else 0.7
			p.scale_amount_max = 2.6 if i == 0 else 1.2
			if i == 1:
				var sc := Curve.new()
				sc.add_point(Vector2(0.0, 0.45))
				sc.add_point(Vector2(1.0, 1.0))
				p.scale_amount_curve = sc
			var gi := Gradient.new()                            # jasność i krycie drobiny losowane na starcie (nie wszystkie jednakowe)
			gi.set_color(0, Color(0.5, 0.48, 0.43, 0.3))
			gi.set_color(1, Color(1.0, 0.97, 0.9, 1.0))
			p.color_initial_ramp = gi
			var gr := Gradient.new()
			gr.set_color(0, Color(0.72, 0.7, 0.62, 0.0))
			gr.add_point(0.12, Color(0.72, 0.7, 0.62, 0.85 if i == 0 else 0.05))
			if i == 1:
				gr.add_point(0.55, Color(0.68, 0.66, 0.58, 0.035))
			gr.set_color(gr.get_point_count() - 1, Color(0.6, 0.58, 0.52, 0.0))
			p.color_ramp = gr
			p.layers = LAYER_WORLD
			p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_world.add_child(p)
			_mine_dust.append(p)
	var cam := _cam_a.global_position
	var key := Vector2i(int(floor(cam.x / Level3D.T / 4.0)), int(floor(-cam.y / Level3D.T / 4.0)))
	if on and key != _mine_dust_key:
		_mine_dust_key = key
		var cc := int(floor(cam.x / Level3D.T))
		var cr := int(floor(-(cam.y - _eye_up) / Level3D.T))
		var fine := PackedVector3Array()
		var streams := PackedVector3Array()
		for r in range(maxi(1, cr - DUST_ROWS), mini(_rows.size(), cr + DUST_ROWS)):
			for c in range(cc - DUST_COLS, cc + DUST_COLS):
				if c < 0 or c >= (_rows[r] as String).length():
					continue
				if Level3D.is_solid_ch(Level3D._ch(_rows, c, r)) or not Level3D.is_solid_ch(Level3D._ch(_rows, c, r - 1)):
					continue
				var h := hash(Vector2i(c, r))                   # stałe dla kafla: pęknięcia nie skaczą, gdy kamera się przesuwa
				var x := (float(c) + 0.5) * Level3D.T
				var y := -float(r) * Level3D.T - 0.02
				for j in 2:
					fine.append(Vector3(x + (float((h >> (j * 5)) & 31) / 31.0 - 0.5) * Level3D.T, y, -1.5 + 1.9 * float((h >> (10 + j * 6)) & 63) / 63.0))
				if h % 5 == 0:
					streams.append(Vector3(x, y, -1.2 + 1.4 * float((h >> 8) & 63) / 63.0))
		(_mine_dust[0] as CPUParticles3D).emission_points = fine
		(_mine_dust[1] as CPUParticles3D).emission_points = streams
	for i in _mine_dust.size():
		var dp := _mine_dust[i] as CPUParticles3D
		dp.emitting = on and dp.emission_points.size() > 0

# ---------------------------------------------------------------- pogoda

## Deszcz oświetlany (WEATHER_PLAN.md W5): smuga dodawana do obrazu (`blend_add`) jako światło rozproszone na kropli — bez własnej barwy, więc
## w ciemności jej prawie nie ma, a w snopie latarki, przy lampach, flarach i w błysku świeci (GDD §8.3). `light()` liczy rozproszenie niezależnie
## od normalnej (kropla świeci pod każdym kątem) z tłumieniem i cieniem światła (za ścianą snop nie oświetla kropel). Bez mgły głębi (mgła dodana
## do smugi w `blend_add` rozjaśniłaby czerń) — daleki plan gaśnie sam z głębią (`far_fade`). Przycinanie do dachów: każda kolumna mapy ma wysokość
## pierwszej litej bryły od góry (`roof`, tekstura 1×kolumny, metry); kropla poniżej jest odrzucana — pod stropem, w budynku i w jaskini nie pada,
## na otwartym terenie krople kończą się na gruncie. Za bryłą poziomu (las w głębi, `z_back`) dachów nie ma: tam krople lecą do `floor_y`.
## //BILLBOARD → wariant dla plusku (środek cząsteczki, wzdłuż lotu).
const RAIN_SHADER := "shader_type spatial;
render_mode blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, specular_disabled;
uniform sampler2D roof : filter_nearest, repeat_disable;
uniform float cols = 1.0;
uniform float tile = 1.0;
uniform float z_back = -2.7;
uniform float floor_y = -1000.0;
uniform float splash_band = 0.0;
uniform float gain = 1.0;
uniform float flash = 0.0;
uniform float far_fade = 0.0;
uniform float soft = 0.0;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	//BILLBOARD
}
void fragment() {
	float c = wp.x / tile;
	float lim = floor_y;
	if (wp.z > z_back && c >= 0.0 && c < cols) {
		lim = texture(roof, vec2((floor(c) + 0.5) / cols, 0.5)).r;
		if (splash_band > 0.0 && wp.y > lim + splash_band) {
			discard;
		}
	}
	if (wp.y < lim) {
		discard;
	}
	float across = max(1.0 - abs(UV.x * 2.0 - 1.0), 0.0);      // przy MSAA UV brzegu wychodzi poza 0–1: ujemna jasność rysowała czarne piksele
	float along = smoothstep(0.0, 0.3, UV.y) * smoothstep(1.0, 0.55, UV.y);
	float k = gain * COLOR.a * mix(1.0, across, soft) * along * exp(-far_fade * max(-wp.z, 0.0));
	ALBEDO = vec3(0.62, 0.68, 0.78) * k;
	EMISSION = vec3(0.50, 0.57, 0.80) * k * flash * 0.3;
}
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.35;
}
"
const RAIN_BILLBOARD := "wp = MODEL_MATRIX[3].xyz;
	vec3 fly = normalize(vec3(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y + 0.0001, 0.0));      // smużka leży wzdłuż lotu odprysku (`SPLASH_PROCESS`)
	vec3 side = normalize(cross(fly, normalize(INV_VIEW_MATRIX[2].xyz)));
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side * s, 0.0), vec4(fly * s, 0.0), vec4(cross(side, fly) * s, 0.0), MODEL_MATRIX[3]);"

## Plusk kropel (W5) na każdej poziomej powierzchni pod niebem w kadrze: cząsteczka rodzi się w losowej kolumnie pasa kamery na wierzchu pierwszej
## litej bryły od góry (ta sama tekstura `roof` co przycinanie deszczu) — pluska na gruncie, deskach, dachach i parapetach, a pod stropem nie.
## Kolumny poza kadrem w pionie (`extent.y`) i bez bryły nie dostają plusku (cząsteczka nieaktywna).
## Jedno uderzenie kropli to trzy odpryski z tego samego miejsca, rozchodzące się w koronę: cienkie smużki wzdłuż lotu, które gasną w locie.
## Do 1.7.940 każdy odprysk był osobnym kwadratem 4 cm bez gaśnięcia i w świetle czytał się jak konfetti.
const SPLASH_PROCESS := "shader_type particles;
uniform sampler2D roof : filter_nearest, repeat_disable;
uniform float cols = 1.0;
uniform float tile = 1.0;
uniform vec3 center = vec3(0.0);
uniform vec3 extent = vec3(10.0, 10.0, 1.4);
uniform float up_v = 1.2;
uniform float side_v = 0.0;
float rnd(uint n) {
	n = (n << 13u) ^ n;
	n = n * (n * n * 15731u + 789221u) + 1376312589u;
	return float(n & 0x7fffffffu) / 2147483647.0;
}
void start() {
	if (RESTART_POSITION) {
		uint s = (NUMBER / 3u) * 747796405u + RANDOM_SEED;
		uint q = NUMBER * 277803737u + RANDOM_SEED;
		float x = center.x + (rnd(s) * 2.0 - 1.0) * extent.x;
		float z = center.z + (rnd(s + 17u) * 2.0 - 1.0) * extent.z;
		float c = x / tile;
		float y = -100000.0;
		if (c >= 0.0 && c < cols) {
			y = texture(roof, vec2((floor(c) + 0.5) / cols, 0.5)).r;
		}
		ACTIVE = abs(y - center.y) < extent.y;
		TRANSFORM = mat4(1.0);
		TRANSFORM[0].x = 0.6 + 0.6 * rnd(q + 11u);
		TRANSFORM[3].xyz = vec3(x, y + 0.02, z);
		float a = (float(NUMBER % 3u) - 1.0) * 0.8 + (rnd(q + 31u) - 0.5) * 0.6;
		float v = up_v * (0.5 + rnd(q + 53u));
		VELOCITY = vec3(sin(a) * v * 0.7 + side_v, cos(a) * v, 0.0);
		CUSTOM = vec4(VELOCITY.xy, 0.0, 0.6 + 0.4 * rnd(q + 71u));
		COLOR = vec4(1.0, 1.0, 1.0, CUSTOM.w);
	}
}
void process() {
	VELOCITY.y -= 9.0 * DELTA;
	CUSTOM.xy = VELOCITY.xy;
	CUSTOM.z += DELTA / LIFETIME;
	COLOR.a = CUSTOM.w * (1.0 - smoothstep(0.35, 1.0, CUSTOM.z));
}
"

## Liście i igliwie w powietrzu (W3): cząsteczki niesione wiatrem z zegara pogody (`wind`, `gust`, `direction`), obrót w płaszczyźnie ekranu
## z cząsteczki (`INSTANCE_CUSTOM.x`) i koziołkowanie (ściśnięcie w poprzek). Oświetlane — w ciemności ich nie widać, w snopie latarki i przy
## lampach migają. Pod dachem (ta sama tekstura `roof` co deszcz) odrzucane.
const LEAF_SHADER := "shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, shadows_disabled, specular_disabled;
uniform sampler2D roof : filter_nearest, repeat_disable;
uniform float cols = 1.0;
uniform float tile = 1.0;
uniform float z_back = -2.7;
varying vec3 wp;
varying float v_hue;
void vertex() {
	wp = MODEL_MATRIX[3].xyz;
	float a = INSTANCE_CUSTOM.x;
	float ph = INSTANCE_CUSTOM.y * 37.0 + float(INSTANCE_ID) * 1.7;
	v_hue = fract(float(INSTANCE_ID) * 0.618);
	vec2 v = VERTEX.xy * vec2(0.25 + 0.75 * abs(sin(ph)), 1.0);
	v = vec2(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a));
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 world = wp + (normalize(INV_VIEW_MATRIX[0].xyz) * v.x + normalize(INV_VIEW_MATRIX[1].xyz) * v.y) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}
void fragment() {
	float c = wp.x / tile;
	if (wp.z > z_back && c >= 0.0 && c < cols) {
		if (wp.y < texture(roof, vec2((floor(c) + 0.5) / cols, 0.5)).r) {
			discard;
		}
	}
	vec2 p = UV * 2.0 - 1.0;
	float w = 0.42 * (1.0 - p.y * p.y);
	if (abs(p.x) > w) {
		discard;
	}
	ALBEDO = mix(vec3(0.20, 0.13, 0.06), vec3(0.17, 0.16, 0.07), v_hue) * (0.8 + 0.3 * (1.0 - abs(p.x) / max(w, 0.01)));
	ROUGHNESS = 0.8;
	BACKLIGHT = vec3(0.25, 0.18, 0.08);
}
"

## Wysokość dachu / gruntu dla każdej kolumny mapy [m] jako tekstura dla `RAIN_SHADER` (i globalnie `weather_roof` — mokry świat, kręgi
## na wodzie, mgła przy gruncie).
func _roof_texture() -> ImageTexture:
	var cols := 1
	for r in _rows:
		cols = maxi(cols, (r as String).length())
	var img := Image.create(cols, 1, false, Image.FORMAT_RF)
	for c in cols:
		var y := -10000.0
		for r in _rows.size():
			if Level3D.is_solid_ch(Level3D._ch(_rows, c, r)):
				y = -float(r) * Level3D.T
				break
		img.set_pixel(c, 0, Color(y, 0.0, 0.0))
	return ImageTexture.create_from_image(img)

## Plany deszczu (W5): [nazwa, z od, z do, rozmiar smugi (szer., dł.) [m], liczba kropel w pełnej burzy, rozmycie brzegów, gaśnięcie z głębią
## [1/m], jasność]. Bliski plan przed graczami rzadki i grubszy (poza ostrością), środek w pasie gry, daleki gęsta zasłona w lesie, gasnąca
## z odległością. Liczba cząsteczek stała (zmiana `amount` restartuje emiter) — siłę pogody i frontu niesie `amount_ratio`.
const RAIN_PLANES := [
	["near", 1.2, 5.0, Vector2(0.026, 1.0), 260, 1.0, 0.0, 0.6],
	["mid", -2.7, 1.2, Vector2(0.015, 0.6), 1600, 0.35, 0.0, 1.0],
	["far", -26.0, -2.7, Vector2(0.034, 1.15), 3000, 0.0, 0.06, 1.5],
]
const RAIN_3D := {"rain": [12.0, 0.5, 10.5], "storm": [26.0, 1.0, 13.0]}      # kąt od pionu [°], udział kropel planów, prędkość [m/s]
const SPLASH_MAX := 900                     ## plusk: cząsteczek przy pełnej burzy (na każdej poziomej powierzchni pod niebem w kadrze)
const SPLASH_SIZE := Vector2(0.018, 0.06)   ## m: smużka odprysku (szerokość, długość wzdłuż lotu)
const SPLASH_GAIN := 1.4                    ## jasność odprysku względem kropel środkowego planu
const LEAF_MAX := 160                       ## liście w powietrzu przy silnym wietrze (W3)
const WET_RISE_S := 90.0                    ## mokry świat (W6): narastanie od początku deszczu [s]
const CHAR_WET_RISE_S := 25.0               ## strój pod niebem moknie w tyle [s] …
const CHAR_WET_DRY_S := 150.0               ## … i schnie pod dachem
const HAZE_K := {"clear": 0.12, "rain": 0.8, "storm": 0.8, "fog": 1.0}          # zamglenie powietrza wg pogody (mnożnik gęstości bazowej)
const GROUND_FOG_K := {"clear": 0.0, "rain": 0.5, "storm": 0.4, "fog": 1.6}    # wstęgi mgły przy ziemi wg pogody
const MOON_K := {"clear": 1.35, "rain": 0.75, "storm": 0.55, "fog": 1.0}       # jasność księżyca wg pogody
# niebo (`Atmos3D.SKY_SHADER`) wg pogody; przy słabej pogodzie (k → 0) wartości idą do domyślnych z shadera
const SKY_COVER := {"clear": 0.22, "rain": 0.85, "storm": 0.95, "fog": 0.7}      # zachmurzenie 0..1
const SKY_WIND := {"clear": 0.006, "rain": 0.02, "storm": 0.05, "fog": 0.003}    # dryf chmur [jedn. szumu/s]
const SKY_STARS := {"clear": 1.0, "rain": 0.0, "storm": 0.0, "fog": 0.1}         # gwiazdy w prześwitach
const SKY_MOON := {"clear": 1.0, "rain": 0.08, "storm": 0.0, "fog": 0.22}         # tarcza księżyca (za chmurami deszczu i w mgle blednie)
const BACKDROP_VIS := {"clear": 1.0, "rain": 0.55, "storm": 0.45, "fog": 0.25}     # lampki masztu i okno wieży (`backdrop3d.gd`) za deszczem i mgłą
## Błysk burzy: jaka część błysku pada na plan gry (księżyc i światło otoczenia — oświetlają też postacie). Niebo, chmury, mgła głębi
## i las (`StormFlash`, warstwa lasu) rozbłyskują w pełni, a plan gry tylko lekko jaśnieje: błyskawica nie odsłania na chwilę całej
## ciemności, w której stoją postacie i wrogowie (GDD §8.3). Pomiar (1.1, start, burza): plan gry ×2,5 przy pełnym błysku i ×1,4 przy
## REDUCED (wcześniej ×20,5 i ×4,3); niebo ×29, korony ×37, dno lasu ×67 jak dotąd w tym rzędzie wielkości.
const FLASH_PLANE := 0.12
const FLASH_FOREST := 1.3                       ## energia `StormFlash` na lesie przy pełnym błysku (zastępuje dawny pełny błysk księżyca i otoczenia)
const FLASH_SHADE := 0.85                       ## D1 a: o ile błysk przyciemnia pas tła za płaszczyzną gry na wysokości postaci (`Atmos3D.FLASH_SHADE_SHADER`)
const CANOPY_HAZE_K := {"clear": 1.15, "rain": 0.7, "storm": 0.6, "fog": 0.35}   # zamglenie koron (`Atmos3D.build_canopy_haze`); w mgle warstwy daje mgła głębi
## Mgła (W7): ławice i przyrost przy gruncie bryły mgły (`Atmos3D.FOG_VOLUME_SHADER`) wg pogody; w MGLE pełne, w deszczu słabe.
const FOG_BANKS := {"clear": 0.0, "rain": 0.25, "storm": 0.3, "fog": 1.0}
const FOG_GROUND := {"clear": 0.3, "rain": 0.6, "storm": 0.6, "fog": 1.4}
## Gęstość bryły mgły pod gołym niebem względem tej pod dachem i w tunelach (`open` w `Atmos3D.FOG_VOLUME_SHADER`). W ulewie powietrze ma trzy
## gęstości bazowe, a za postacią w lesie jest 11 m mgły, więc snop latarki zalewał tło za wrogiem. Pomiar w deszczu (Trzosek i Ślepiec 5 i 8 m
## przed graczem, pięć miejsc w 1.1–1.3): widoczny obrys 79% jak przed 1.7.908, różnica jasności na obrysie 17,1 L* (było 16,7), tło 17,1 (było 18,6).
const FOG_OPEN := {"clear": 1.0, "rain": 0.5, "storm": 0.5, "fog": 1.0}
## Mgła na LOW (bez mgły wolumetrycznej, W7 — parytet z HIGH, zasada 3): mgła głębi podchodzi bliżej i wstęgi przy ziemi są gęstsze.
const FOG_LOW_BEGIN := 1.0
const FOG_LOW_GROUND := 1.6

## Pogoda w scenie 3D (stan z `weather_fx.gd`: narastanie `_k`, siła frontu `_i`, wiatr `_wind` z podmuchem `_gust` i kierunkiem `_wdir`,
## otwartość nieba `_sky`, rodzaj `_id`, błysk `_flash` z ostatnią błyskawicą `_bolt`; dźwięk zostaje tam; zegar pogody — `weather_clock.gd`,
## WEATHER_PLAN.md W1, obraz W3–W7):
##  - deszcz: trzy plany oświetlanych smug (`RAIN_PLANES`), plusk na wierzchach pod niebem, kręgi na wodzie (`weather_rain`), mokry świat
##    (`weather_wet`, `Level3D.WET_SHADER`) i przemoczone stroje graczy pod niebem;
##  - mgła: bryła mgły z ławicami dryfującymi z wiatrem, bez własnej poświaty (widać ją w świetle latarki, lamp i flar), bliższa mgła głębi;
##  - burza: błyskawica od strony z zegara rozświetla niebo, chmury i las, a plan gry tylko w małej części (FLASH_PLANE); pas tła za postaciami
##    zostaje ciemny (D1 a), bliska ma kanał pioruna na niebie (tylko FULL);
##  - wiatr: rośliny, liście w powietrzu, dym flar i chmur dymu, dryf mgły i chmur.
## Księżyc gaśnie z głębią podziemi jak światło otoczenia (`depth_mult`, dread.gd: 1 na powierzchni, DEEP_DARK od wiersza podziemi,
## wygładzone). Nie rzuca cienia (`Atmos3D.build_environment`: koszt kaskad w 4K), więc do 1.7.838 świecił przez skałę: podłogi i czoła
## skały w sztolniach, tunelach i hali 1.2 miały niebieską poświatę, a postacie niebieski połysk (przegląd podziemi 2026-12-11, zrzuty
## A/B bez księżyca). Pod ziemią widać to, co oświetli gracz, lampy i flary (GDD §8.3). Energię wg pogody i błysku liczy `_sync_weather`
## (meta „wx_e”); bez pogody — energia z budowy.
func _sync_moon_depth() -> void:
	var moon := _geo.get_node_or_null("Moon") as DirectionalLight3D if _geo != null else null
	if moon == null:
		return
	if not moon.has_meta("base_e"):
		moon.set_meta("base_e", moon.light_energy)
	moon.light_energy = float(moon.get_meta("wx_e", moon.get_meta("base_e"))) * moon_depth_k()

## Mnożnik księżyca od głębi: 1 na powierzchni, 0 w podziemiach (`depth_mult` od 1 do Dread.DEEP_DARK) i na mapie bez księżyca (`MOONLIGHT`).
func moon_depth_k() -> float:
	if _level != null and _level.get("moonlight") == false:
		return 0.0
	var deep = _level.get("depth_mult") if _level != null else null
	if deep == null:
		return 1.0
	return clampf((float(deep) - Dread.DEEP_DARK) / (1.0 - Dread.DEEP_DARK), 0.0, 1.0)

## Węzeł z main.gd po nazwie (Dread, WeatherFx), zapamiętany. `find_child` od korzenia idzie w głąb przez cały poziom
## (ok. 6400 węzłów na 1.2) i był wołany w każdej klatce (U2). Brak węzła — kolejna próba po NAMED_RETRY_FRAMES klatkach.
func _named_node(nm: String) -> Node:
	var e: Array = _named.get(nm, [null, -NAMED_RETRY_FRAMES])
	var n: Node = e[0] if is_instance_valid(e[0]) else null
	if n != null and n.is_inside_tree():
		return n
	var frame := Engine.get_process_frames()
	if frame - int(e[1]) < NAMED_RETRY_FRAMES and e[0] == null:
		return null
	n = get_tree().root.find_child(nm, true, false)
	_named[nm] = [n, frame]
	return n

func _sync_weather(delta: float) -> void:
	var wx := _named_node("WeatherFx")
	if wx == null:
		return
	var id := String(wx.get("_id"))
	var k := float(wx.get("_k"))
	var sky := float(wx.get("_sky"))
	var wi := float(wx.get("_i"))                                   # siła frontu 0..1 (ulewa / przejaśnienie)
	var wind := float(wx.get("_wind"))
	var gust := float(wx.get("_gust"))
	var wdir := float(wx.get("_wdir"))                              # +1: wiatr z prawej (krople i chmury płyną w lewo)
	var clock := float(wx.get("_clock"))
	var ki := k * (0.55 + 0.45 * wi)                                # siła pogody dla nieba i światła: w przejaśnieniu bliżej nocy bez pogody
	var mode: int = Settings.weather_fx_effective()
	if _rain.is_empty():
		_make_rain()
	var flash := float(wx.call("_flash", mode)) * k if id == "storm" else 0.0
	var raining := RAIN_3D.has(id)
	if _roof_key != _geo_key and not _rows.is_empty():
		_roof_key = _geo_key
		_roof_tex = _roof_texture()
		var info := Vector4(float(_roof_tex.get_width()), Level3D.T, -(Level3D.DEPTH_BACK + 0.3), -float(_level.get("underground_y")) * PX)
		for pm in _rain_mats():
			(pm as ShaderMaterial).set_shader_parameter("roof", _roof_tex)
			(pm as ShaderMaterial).set_shader_parameter("cols", info.x)
			(pm as ShaderMaterial).set_shader_parameter("tile", info.y)
			(pm as ShaderMaterial).set_shader_parameter("z_back", info.z)
			(pm as ShaderMaterial).set_shader_parameter("floor_y", info.w)
		RenderingServer.global_shader_parameter_set("weather_roof", _roof_tex)
		RenderingServer.global_shader_parameter_set("weather_roof_info", info)
	_sync_rain(wx, id, k, wi, gust, wdir, flash, mode)
	_sync_wet(id, k, clock, delta)
	_sync_leaves(id, k, wind, gust, wdir, mode)
	_wind_push = Vector3(-wdir * 0.32 * maxf(wind - 0.25, 0.0) * k, 0.0, 0.0)
	# mgła i księżyc
	var fogk := k * (0.55 + 0.45 * wi) * (0.45 + 0.55 * sky) if id == "fog" else (k * 0.25 * sky * wi if raining else 0.0)      # mgła falami siły frontu
	_fog_wx = k if id == "fog" else 0.0
	var lowq := Settings.quality_idx == 0
	var fv := _world_node("FogVolume") as FogVolume
	if fv != null and fv.material is ShaderMaterial:
		var fm := fv.material as ShaderMaterial
		# zamglenie bazowe (snopy świateł w powietrzu) zależy od pogody: w noc pogodną powietrze jest czyste, w deszczu lekko zamglone
		var haze := lerpf(1.0, float(HAZE_K.get(id, 1.0)), k)
		_fog_dens = haze + 9.0 * fogk
		fm.set_shader_parameter("density", float(fv.get_meta("base_density", 0.035)) * _fog_dens)
		fm.set_shader_parameter("banks", float(FOG_BANKS.get(id, 0.0)) * k * (0.6 + 0.4 * wi))
		fm.set_shader_parameter("ground", float(FOG_GROUND.get(id, 0.3)) * k)
		fm.set_shader_parameter("open", lerpf(1.0, float(FOG_OPEN.get(id, 1.0)), k))
		_fog_drift += Vector3(-wdir * (0.006 + 0.03 * wind), 0.0, 0.004) * delta * k      # ławice płyną z wiatrem (wdir +1: w lewo)
		fm.set_shader_parameter("drift", _fog_drift)
	for gf in _world_nodes("GroundFog"):                           # wstęgi mgły przy ziemi (`Atmos3D.build_ground_fog`)
		if gf is MeshInstance3D:
			var gm := (gf as MeshInstance3D).material_override as ShaderMaterial
			if gm != null:
				if not gf.has_meta("base_density"):
					gf.set_meta("base_density", gm.get_shader_parameter("density"))
					gf.set_meta("base_speed", gm.get_shader_parameter("speed"))
				var gk := float(GROUND_FOG_K.get(id, 1.0)) * (FOG_LOW_GROUND if lowq and id == "fog" else 1.0)
				gm.set_shader_parameter("density", float(gf.get_meta("base_density")) * lerpf(1.0, gk, k))
				# wstęgi płyną z wiatrem pogody (kierunek misji, siła bazowa); bez podmuchów — faza to TIME × speed, zmiana co klatkę szarpałaby wzór
				var wsp := float(gf.get_meta("base_speed")) * (clampf(float(WeatherClock.WIND_BASE.get(id, 0.5)) / 0.5, 0.3, 3.0) * wdir if id != "" else 1.0)
				if absf(float(gm.get_shader_parameter("speed")) - wsp) > 0.0001:
					gm.set_shader_parameter("speed", wsp)
	Backdrop3D.set_fog(id == "fog" and k > 0.5)                      # punkty orientacyjne tła toną w mgle głębi tylko w mgle
	var env := _cam_a.environment
	if env != null:
		if not env.has_meta("base_amb"):
			env.set_meta("base_amb", env.ambient_light_energy)
			env.set_meta("base_fog", env.fog_light_color)
		var deep = _level.get("depth_mult")                          # głębiej = ciemniej (dread.gd): pod ziemią światło otoczenia słabnie
		env.ambient_light_energy = float(env.get_meta("base_amb")) * (float(deep) if deep != null else 1.0) + 0.3 * flash * FLASH_PLANE
		env.fog_light_color = (env.get_meta("base_fog") as Color) * (1.0 + 1.6 * fogk + 3.0 * flash)       # w błysku las zostaje sylwetką na jasnym niebie (nie tonie w bieli)
		if id == "fog":
			env.fog_depth_begin -= (1.5 + (FOG_LOW_BEGIN if lowq else 0.0)) * k      # mgła głębi podchodzi pod sam plan gry (początek ustawia co klatkę _sync_camera)
		# w mgle bryła mgły zasłania też niebo widoczne między pniami poniżej linii lasu (bór jest prześwitujący), inaczej zostaje tam czarne
		env.volumetric_fog_sky_affect = k if id == "fog" else 0.0
		if env.sky != null and env.sky.sky_material is ShaderMaterial:
			var skm := env.sky.sky_material as ShaderMaterial
			skm.set_shader_parameter("glow", Vector3(0.016, 0.024, 0.044) * (1.0 + 14.0 * flash) * lerpf(1.0, float(MOON_K.get(id, 1.0)), ki))
			var wrel := clampf(wind / float(WeatherClock.WIND_BASE.get(id, 0.5)), 0.4, 2.0) if id != "" else 1.0
			_sky_drift.x -= lerpf(0.008, float(SKY_WIND.get(id, 0.008)), k) * wrel * wdir * delta      # chmury płyną z wiatrem (wdir +1: w lewo)
			skm.set_shader_parameter("drift", _sky_drift)
			skm.set_shader_parameter("cover", lerpf(0.6, float(SKY_COVER.get(id, 0.6)), ki))
			skm.set_shader_parameter("stars", lerpf(0.3, float(SKY_STARS.get(id, 0.3)), ki))
			skm.set_shader_parameter("moon_vis", lerpf(0.85, float(SKY_MOON.get(id, 0.85)), ki))
			skm.set_shader_parameter("flash", flash)
			_sync_bolt(wx, skm, flash, mode, clock)
	var haze_k := lerpf(1.0, float(CANOPY_HAZE_K.get(id, 1.0)), k)
	for ch in _world_nodes("CanopyHaze"):                          # zamglenie koron (`Atmos3D.build_canopy_haze`)
		if ch is MeshInstance3D:
			((ch as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("strength", haze_k)
	# wiatr z zegara pogody: te same podmuchy co pochylenie deszczu i dźwięk; pochylenie roślin rośnie z siłą wiatru ponad bryzę, w stronę wiatru
	var lean := (0.35 + 0.45 * gust) * clampf((wind - 0.5) / 1.4, 0.0, 1.0) * k * wdir
	Forest3D.set_wind(lerpf(0.5, wind, k), lean)
	var bvis := lerpf(1.0, float(BACKDROP_VIS.get(id, 1.0)), k)
	for ch in _world_nodes("BackdropLamp"):                        # lampki punktów orientacyjnych tła (`backdrop3d.gd`)
		if ch is MeshInstance3D:
			((ch as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("vis", bvis)
	var rim := _geo.get_node_or_null("MoonRim") as DirectionalLight3D
	if rim != null:
		rim.light_energy = Level3D.MOON_RIM * lerpf(1.0, float(MOON_K.get(id, 1.0)), ki) + 1.2 * flash
		Front3D.set_moon(rim.light_energy / Level3D.MOON_RIM)      # kontra księżyca na pierwszym planie lasu (front3d.gd) idzie za pogodą i błyskiem
	var moon := _geo.get_node_or_null("Moon") as DirectionalLight3D
	if moon != null:
		if not moon.has_meta("base_e"):
			moon.set_meta("base_e", moon.light_energy)
		# energia wg pogody i błysku (na planie gry tylko mały udział błysku); głębię podziemi dokłada `_sync_moon_depth`
		moon.set_meta("wx_e", float(moon.get_meta("base_e")) * lerpf(1.0, float(MOON_K.get(id, 1.0)), ki) + 0.7 * flash * FLASH_PLANE)
		moon.light_color = Color(0.62, 0.72, 0.95).lerp(Color(0.9, 0.93, 1.0), clampf(flash, 0.0, 1.0))
	var bolt := _geo.get_node_or_null("StormFlash") as DirectionalLight3D
	if bolt != null:
		bolt.visible = flash > 0.001
		bolt.light_energy = FLASH_FOREST * flash
		var az := float((wx.get("_bolt") as Dictionary).get("az", 0.3)) if wx.get("_bolt") is Dictionary else 0.3
		# światło z kierunku błyskawicy (W4): azymut −1..1 (lewo..prawo) obraca źródło wokół pionu, zawsze z głębi lasu ku kamerze
		bolt.basis = Basis.looking_at(Vector3(-0.75 * az, -0.35, -0.82), Vector3.UP)
	var shade := _world_node("FlashShade") as MeshInstance3D
	if shade != null:
		shade.visible = flash > 0.001
		if shade.visible:
			(shade.material_override as ShaderMaterial).set_shader_parameter("k", clampf(flash * 2.0, 0.0, 1.0) * FLASH_SHADE)

## Kanał pioruna i strona błysku na niebie (W4): azymut błyskawicy (`_bolt.az`) przesuwa rozświetlenie chmur; bliska (< 2,5 km — ostry błysk
## w `weather_fx._flash`) przy pełnych efektach rysuje kanał przez ok. 4 klatki (pierwszy impuls 0,07 s i drugi 0,22–0,28 s).
func _sync_bolt(wx: Node, skm: ShaderMaterial, flash: float, mode: int, clock: float) -> void:
	var b = wx.get("_bolt")
	var az := 0.3
	var dist := 4.0
	var ch := 0.0
	var sd := 0.0
	if b is Dictionary and not (b as Dictionary).is_empty():
		az = float(b["az"])
		dist = float(b["dist"])
		sd = float(int(b["i"]) % 97) * 1.37 + float(Weather.seed % 101) * 0.11
		var dt := clock - float(b["t"])
		if mode == Settings.WEATHER_FX_FULL and dist < 2.5 and ((dt >= 0.0 and dt < 0.07) or (dt >= 0.22 and dt < 0.28)):
			ch = clampf(1.25 - dist / 2.5, 0.4, 1.0)
	if dev_bolt and flash > 0.5:
		ch = 1.0
		az = 0.8
		dist = 0.8
		sd = 3.3
	skm.set_shader_parameter("flash_x", az * 0.45)
	skm.set_shader_parameter("flash_near", clampf(1.0 - (dist - 0.4) / 3.0, 0.0, 1.0))
	skm.set_shader_parameter("bolt", ch)
	skm.set_shader_parameter("bolt_seed", sd)

## Materiały deszczu i plusku (tekstura dachów i stałe mapy wspólne).
func _rain_mats() -> Array:
	var out: Array = []
	for p in _rain:
		out.append(((p as GPUParticles3D).draw_pass_1 as QuadMesh).material)
	out.append((_rain_splash.draw_pass_1 as QuadMesh).material)
	out.append(_rain_splash.process_material)
	out.append((_leaves.draw_pass_1 as QuadMesh).material)
	return out

func _make_rain() -> void:
	var big := AABB(Vector3(-120.0, -90.0, -40.0), Vector3(240.0, 180.0, 80.0))
	var rsh := Shader.new()
	rsh.code = RAIN_SHADER
	for spec in RAIN_PLANES:
		var p := GPUParticles3D.new()
		p.name = "Rain_%s" % String(spec[0])
		p.local_coords = false
		p.emitting = false
		p.amount = int(spec[4])
		p.amount_ratio = 0.0
		p.lifetime = 2.0
		p.visibility_aabb = big
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.spread = 2.5
		pm.gravity = Vector3.ZERO
		pm.particle_flag_align_y = true                      # smuga wzdłuż toru lotu
		pm.color = Color(1.0, 1.0, 1.0, 1.0)
		var cr := Gradient.new()                              # kropla od kropli różna jasność (bez równej siatki smug)
		cr.set_color(0, Color(1.0, 1.0, 1.0, 0.45))
		cr.set_color(1, Color(1.0, 1.0, 1.0, 1.0))
		var crt := GradientTexture1D.new()
		crt.gradient = cr
		pm.color_initial_ramp = crt
		p.process_material = pm
		var q := QuadMesh.new()
		q.size = spec[3]
		var m := ShaderMaterial.new()
		m.shader = rsh
		m.set_shader_parameter("soft", float(spec[5]))
		m.set_shader_parameter("far_fade", float(spec[6]))
		q.material = m
		p.draw_pass_1 = q
		p.layers = LAYER_WORLD
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(p)
		_rain.append(p)
	_rain_splash = GPUParticles3D.new()
	_rain_splash.name = "RainSplash"
	_rain_splash.local_coords = false
	_rain_splash.emitting = false
	_rain_splash.amount = SPLASH_MAX
	_rain_splash.amount_ratio = 0.0
	_rain_splash.lifetime = 0.3
	_rain_splash.visibility_aabb = big
	var psh := Shader.new()
	psh.code = SPLASH_PROCESS
	var ppm := ShaderMaterial.new()
	ppm.shader = psh
	_rain_splash.process_material = ppm
	var sq := QuadMesh.new()
	sq.size = SPLASH_SIZE
	var ssh := Shader.new()
	ssh.code = RAIN_SHADER.replace("//BILLBOARD", RAIN_BILLBOARD)
	var smt := ShaderMaterial.new()
	smt.shader = ssh
	smt.set_shader_parameter("splash_band", 0.5)          # plusk tylko tuż nad gruntem swojej kolumny
	smt.set_shader_parameter("soft", 1.0)
	sq.material = smt
	_rain_splash.draw_pass_1 = sq
	_rain_splash.layers = LAYER_WORLD
	_rain_splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(_rain_splash)
	_leaves = GPUParticles3D.new()
	_leaves.name = "WindLeaves"
	_leaves.local_coords = false
	_leaves.emitting = false
	_leaves.amount = LEAF_MAX
	_leaves.amount_ratio = 0.0
	_leaves.lifetime = 8.0
	_leaves.visibility_aabb = big
	var lpm := ParticleProcessMaterial.new()
	lpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	lpm.spread = 12.0
	lpm.gravity = Vector3(0.0, -0.45, 0.0)
	lpm.angle_min = -180.0
	lpm.angle_max = 180.0
	lpm.angular_velocity_min = -220.0
	lpm.angular_velocity_max = 220.0
	lpm.scale_min = 0.6
	lpm.scale_max = 1.3
	lpm.turbulence_enabled = true
	lpm.turbulence_noise_strength = 1.4
	lpm.turbulence_noise_scale = 4.0
	lpm.turbulence_influence_min = 0.04
	lpm.turbulence_influence_max = 0.14
	_leaves.process_material = lpm
	var lq := QuadMesh.new()
	lq.size = Vector2(0.06, 0.09)
	var lsh := Shader.new()
	lsh.code = LEAF_SHADER
	var lm := ShaderMaterial.new()
	lm.shader = lsh
	lq.material = lm
	_leaves.draw_pass_1 = lq
	_leaves.layers = LAYER_WORLD
	_leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(_leaves)

## Wysokość połówki kadru [m] na głębokości `depth` od kamery i proporcje kadru.
func _frame_half(depth: float) -> Vector2:
	var hh := tan(deg_to_rad(FOV * 0.5)) * maxf(depth, 0.5)
	var vs := Vector2(get_viewport().get_visible_rect().size)
	return Vector2(hh * vs.x / maxf(vs.y, 1.0), hh)

## Deszcz w trzech planach i plusk (W5). Gęstość: `amount_ratio` z siły pogody i frontu (zmiana `amount` restartowałaby emiter), kąt z frontu
## i podmuchu. LOW: jeden plan (środkowy, mniej kropel) i plusk tylko przy graczu; REDUCED: 60% kropel; OFF: nic (mgła i niebo zostają, D3).
func _sync_rain(wx: Node, id: String, k: float, wi: float, gust: float, wdir: float, flash: float, mode: int) -> void:
	var raining := RAIN_3D.has(id)
	# obraz deszczu nie zależy od tego, czy sam gracz stoi pod dachem (to steruje tylko dźwiękiem): pada wszędzie pod gołym niebem, dachy przycina
	# shader; pod ziemią (poniżej poziomu podziemi) emitery stoją
	var lp0 = wx.call("_local_player")
	var above: bool = lp0 != null and (lp0 as Node2D).global_position.y < float(_level.get("underground_y"))
	_rain_open = move_toward(_rain_open, 1.0 if above else 0.0, get_process_delta_time() * 1.5)
	var strength := k * _rain_open if raining and mode != Settings.WEATHER_FX_OFF else 0.0
	var lowq := Settings.quality_idx == 0
	var cfg: Array = RAIN_3D.get(id, [12.0, 0.0, 10.5])
	var base := strength * (0.35 + 0.65 * wi) * float(cfg[1]) * (0.6 if mode == Settings.WEATHER_FX_REDUCED else 1.0)
	var rg := clampf(strength * (0.35 + 0.65 * wi), 0.0, 1.0) if raining and mode != Settings.WEATHER_FX_OFF else 0.0
	if absf(rg - _rain_g) > 0.01 or (rg == 0.0 and _rain_g != 0.0):
		_rain_g = rg
		RenderingServer.global_shader_parameter_set("weather_rain", rg)      # kręgi kropel na wodzie (`Liquid3D.RAIN_RIPPLE`)
	var cam := _cam_a.global_position
	var dist := maxf(cam.z, 1.0)                               # płaszczyzna gry w z = 0
	var a := deg_to_rad(float(cfg[0]) * (0.75 + 0.25 * wi + 0.5 * gust))    # podmuch i ulewa pochylają deszcz
	var dir := Vector3(-sin(a) * wdir, -cos(a), 0.0)          # wiatr z prawej (wdir +1): krople lecą w lewo w dół
	var speed := float(cfg[2])
	var gain := clampf(strength, 0.0, 1.0) * (0.55 + 0.45 * wi)
	for i in _rain.size():
		var p := _rain[i] as GPUParticles3D
		var spec: Array = RAIN_PLANES[i]
		var ratio := base
		if lowq:
			ratio = base * 0.5 if spec[0] == "mid" else 0.0
		p.emitting = ratio > 0.004
		if not p.emitting:
			continue
		p.amount_ratio = clampf(ratio, 0.0, 1.0)
		var z0 := float(spec[1])
		var z1 := float(spec[2])
		var d_far := dist - z0
		var fh := _frame_half(d_far)
		var cy := cam.y - _eye_up * ((dist - (z0 + z1) * 0.5) / dist)    # środek kadru na tej głębi (oko nad środkiem płaszczyzny gry)
		var life := (fh.y * 2.0 + _eye_up * (z1 - z0) / dist + 2.0) / speed
		if absf(p.lifetime - life) > life * 0.3:
			p.lifetime = life
		var pm := p.process_material as ParticleProcessMaterial
		pm.direction = dir
		pm.initial_velocity_min = speed * 0.85
		pm.initial_velocity_max = speed * 1.15
		pm.emission_box_extents = Vector3(fh.x * 1.1 + fh.y * tan(a), 0.4, (z1 - z0) * 0.5)
		p.position = Vector3(cam.x + fh.y * tan(a) * wdir, cy + fh.y + 1.0, (z0 + z1) * 0.5)
		var m := (p.draw_pass_1 as QuadMesh).material as ShaderMaterial
		m.set_shader_parameter("gain", gain * float(spec[7]))
		m.set_shader_parameter("flash", flash)
	var sratio := base / maxf(float(cfg[1]), 0.01) * (0.5 if id == "rain" else 1.0)
	_rain_splash.emitting = sratio > 0.004
	if _rain_splash.emitting:
		_rain_splash.amount_ratio = clampf(sratio, 0.0, 1.0)
		var fh0 := _frame_half(dist)
		var ctr := Vector3(cam.x, cam.y - _eye_up, -1.15)
		var ext := Vector3(fh0.x * 1.05, fh0.y * 1.1, 1.3)
		if lowq:                                                # LOW: plusk tylko przy graczu
			if lp0 != null:
				ctr.x = Level3D.px_to_m((lp0 as Node2D).global_position).x
			ext.x = 4.0
			_rain_splash.amount_ratio = clampf(sratio * 0.2, 0.0, 1.0)
		var spm := _rain_splash.process_material as ShaderMaterial
		spm.set_shader_parameter("center", ctr)
		spm.set_shader_parameter("extent", ext)
		spm.set_shader_parameter("side_v", -sin(a) * wdir * 0.6)
		var sm := (_rain_splash.draw_pass_1 as QuadMesh).material as ShaderMaterial
		sm.set_shader_parameter("gain", gain * SPLASH_GAIN)
		sm.set_shader_parameter("flash", flash)

## Liście i igliwie w powietrzu (W3): ilość z siły wiatru ponad bryzę i podmuchu, lot z wiatrem (kierunek misji), pas za płaszczyzną gry i tuż przed nią.
func _sync_leaves(id: String, k: float, wind: float, gust: float, wdir: float, mode: int) -> void:
	var r := clampf((wind - 0.35) / 1.6, 0.0, 1.0) * (0.35 + 0.65 * gust) * k if id != "" and mode != Settings.WEATHER_FX_OFF else 0.0
	if Settings.quality_idx == 0:
		r *= 0.5
	_leaves.emitting = r > 0.01
	if not _leaves.emitting:
		return
	_leaves.amount_ratio = clampf(r, 0.0, 1.0)
	var cam := _cam_a.global_position
	var dist := maxf(cam.z, 1.0)
	var fh := _frame_half(dist + 6.0)
	var v := 1.2 + 2.4 * wind * (0.7 + 0.6 * gust)
	var pm := _leaves.process_material as ParticleProcessMaterial
	pm.direction = Vector3(-wdir, -0.15, 0.0)
	pm.initial_velocity_min = v * 0.7
	pm.initial_velocity_max = v * 1.2
	pm.emission_box_extents = Vector3(fh.x * 0.6, fh.y, 4.5)
	var life := clampf(fh.x * 2.0 / v, 3.0, 12.0)
	if absf(_leaves.lifetime - life) > life * 0.3:
		_leaves.lifetime = life
	_leaves.position = Vector3(cam.x + wdir * fh.x * 0.6, cam.y - _eye_up + fh.y * 0.3, -3.5)

## Boczne przyspieszenie dymu od wiatru pogody (W3) w punkcie mapy: pod gołym niebem `_wind_push`, pod dachem i pod ziemią zero.
func _wind_at(pos: Vector2) -> Vector3:
	if _wind_push == Vector3.ZERO or _level == null or not _level.has_method("sky_open_at") or not bool(_level.sky_open_at(pos)):
		return Vector3.ZERO
	return _wind_push

## Mokry świat (W6): `weather_wet` z zegara pogody — u wszystkich graczy to samo bez RPC (dołączający też): od 30% na starcie misji w deszczu do
## pełna w ok. `WET_RISE_S` s, w przejaśnieniu (siła frontu ok. 20 s wcześniej) wysycha do ok. 55%. Stroje graczy mokną pod niebem i schną pod dachem
## (lokalnie, jak urobek na stroju; char3d.gd `set_rain_wet`).
func _sync_wet(id: String, k: float, clock: float, delta: float) -> void:
	var w := 0.0
	if RAIN_3D.has(id):
		w = clampf(0.3 + clock / WET_RISE_S, 0.0, 1.0) * lerpf(0.55, 1.0, WeatherClock.intensity(id, Weather.seed, maxf(clock - 20.0, 0.0))) * k
	if absf(w - _wet) > 0.005 or (w == 0.0 and _wet != 0.0):
		_wet = w
		if (w > 0.0) != Level3D.wet_on:
			Level3D.set_wet_props(get_tree(), w > 0.0)
		RenderingServer.global_shader_parameter_set("weather_wet", w)
	var raining := RAIN_3D.has(id) and k > 0.3
	for p in get_tree().get_nodes_in_group("players") + _decoys.values():
		var c3d = p.get("c3d")
		if c3d == null or not (c3d as Object).has_method("set_rain_wet"):
			continue
		var pid := (p as Node).get_instance_id()
		var cur := float(_char_wet.get(pid, 0.0))
		var open := raining and _level.has_method("sky_open_at") and bool(_level.sky_open_at((p as Node2D).global_position))
		var nw := move_toward(cur, 1.0, delta / CHAR_WET_RISE_S) if open else move_toward(cur, 0.0, delta / CHAR_WET_DRY_S)
		if absf(nw - cur) > 0.0 or not _char_wet.has(pid):
			_char_wet[pid] = nw
			if absf(nw - float((p as Node).get_meta("_rain_wet_sent", -1.0))) > 0.02 or (nw == 0.0 and cur > 0.0):
				(p as Node).set_meta("_rain_wet_sent", nw)
				c3d.set_rain_wet(nw)

# ---------------------------------------------------------------- krew

const BLOOD_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx, diffuse_burley;
uniform float seed = 0.0;
uniform float wet = 1.0;             // 1 = świeża (lśni), 0 = zaschnięta (matowa, ciemniejsza)
uniform float fade = 1.0;
uniform float acid = 0.0;            // kałuża kwasu (wybuch gniazda): świeżość 0..1 — świeci i bąbluje
uniform bool is_acid = false;
//COMMON
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	// nieregularny brzeg z językami: kałuża rozlewa się nierówno
	float edge = 0.70 + 0.26 * (fbm(vec2(ang * 1.6 + seed * 3.0, seed)) - 0.5) * 2.0 + 0.12 * (vn(vec2(cos(ang), sin(ang)) * 5.0 + seed) - 0.5);
	float a = 1.0 - smoothstep(edge - 0.10, edge, r);
	if (a < 0.02) { discard; }
	float thick = smoothstep(edge, edge * 0.35, r);                 // środek głębszy i ciemniejszy
	ALBEDO = mix(vec3(0.11, 0.006, 0.008), vec3(0.035, 0.002, 0.004), thick) * mix(0.55, 1.0, wet);
	ROUGHNESS = mix(0.8, 0.16, wet);
	SPECULAR = mix(0.2, 0.6, wet);
	ALPHA = a * mix(0.90, 0.98, thick) * fade;
	if (is_acid) {
		float bub = smoothstep(0.62, 0.9, vn(p * 9.0 + vec2(seed, TIME * 0.7))) * smoothstep(0.35, 0.8, vn(p * 4.0 - vec2(TIME * 0.4, seed)));
		ALBEDO = mix(vec3(0.16, 0.30, 0.04), vec3(0.08, 0.16, 0.02), thick);
		ROUGHNESS = 0.12;
		SPECULAR = 0.6;
		EMISSION = vec3(0.30, 1.0, 0.07) * acid * (0.11 + 0.21 * thick + 1.1 * bub);     // ekspozycja mroku mocno to podbija: jaśniejsza kałuża była białą plamą
		ALPHA = a * mix(0.75, 0.92, thick) * fade;
	}
}
"""
const BLOOD_MAX := 110                      ## limit kałuż i smug ciągnięcia (najstarsze znikają)
const BLOOD_MERGE_M := 0.45                 ## bliższe plamy zlewają się w jedną, większą kałużę
const BLOOD_MAX_R := 0.75                   ## największy promień kałuży [m]
const ACID_GLOW_S := 7.0                    ## s: kałuża kwasu świeci i bąbluje coraz słabiej
const ACID_LIFE_S := 16.0                   ## s: po tylu wyparowuje

## Zwłoki w świecie (MIMIC_PLAN.md M3–M4): model Corpse3D (strój i ułożenie z węzła corpse.gd, poza wypiekana raz) i zaschnięta plama
## pod tułowiem. Budowa jak modele wrogów: przy budowie mapy wszystkie, potem ENEMY_MODELS_PER_FRAME na klatkę. Ciało stoi, więc co klatkę
## tylko widoczność wg odległości od kamery i stan „przeszukane” (ręka odsunięta).
const CORPSE_Z := -0.3                      ## m: za płaszczyzną gry — gracz, który przeszukuje, stoi przed ciałem
const CORPSE_CULL_M := 40.0                 ## m od kamery w poziomie: dalej model ukryty
const CORPSE_STAIN_R := 0.42                ## m: promień zaschniętej plamy

func _sync_corpses() -> void:
	var budget := 1000 if _life < _spawn_burst_until else ENEMY_MODELS_PER_FRAME
	if Engine.get_process_frames() % ENEMY_RESCAN_EVERY == 0 or _life < _spawn_burst_until:
		for n in get_tree().get_nodes_in_group("corpses"):
			if n.is_queued_for_deletion() or _corpses.has(n.get_instance_id()) or budget <= 0:
				continue
			budget -= 1
			var c := Corpse3D.new()
			var fl := -1.0 if bool(n.flip) else 1.0
			var fake: bool = n.get("mimic") != null
			if not c.build(String(n.outfit), String(n.pose), hash(String(n.name)) & 0x7fffffff, fl, fake):
				c.free()
				_corpses[n.get_instance_id()] = [n, null, null]
				continue
			var at := Level3D.px_to_m(n.global_position)
			c.position = Vector3(at.x, at.y, CORPSE_Z)
			c.set_searched(bool(n.searched))
			_set_layer(c, LAYER_WORLD)
			c.eye_light_layers(LAYER_WORLD, LAYER_ACTORS)
			_world.add_child(c)
			_corpses[n.get_instance_id()] = [n, c, null if fake else _corpse_stain(at, fl, bool(n.get("fed")))]       # Mimik-zwłoki bez plamy krwi (M5, sygnał 1)
	var cam_x := _cam_a.global_position.x
	for id in _corpses.keys():
		var pr: Array = _corpses[id]
		if not is_instance_valid(pr[0]) or (pr[0] as Node).is_queued_for_deletion():
			for k in [1, 2]:
				if pr[k] != null and is_instance_valid(pr[k]):
					(pr[k] as Node).queue_free()
			_corpses.erase(id)
			continue
		if pr[1] == null or not is_instance_valid(pr[1]):
			continue
		var c: Node3D = pr[1]
		var mm = pr[0].get("mimic")
		var vi: Dictionary = mm.view_info() if mm != null and is_instance_valid(mm) else {}
		if bool(c.get("fallen")):
			if not vi.is_empty() and not bool(vi["alive"]):
				c.call("track_rise", vi)
				c.visible = bool(c.call("lie_dead", get_process_delta_time())) and absf(c.position.x - cam_x) < CORPSE_CULL_M
				continue
			c.call("end_rise")                                                  # restart misji
			var home := Level3D.px_to_m(pr[0].global_position)
			c.position = Vector3(home.x, home.y, CORPSE_Z)
		var rise := float(vi.get("rise", -1.0)) if not bool(vi.get("rise_down", false)) else -1.0      # powalony kolega wstaje w `_sync_downed`; ciało `Y` obok zostaje ukryte
		c.visible = absf(c.position.x - cam_x) < CORPSE_CULL_M and (bool(pr[0].present()) or rise >= 0.0)
		if c.visible and bool(pr[0].searched) != bool(c.searched):
			c.set_searched(bool(pr[0].searched))
		if not vi.is_empty():
			c.set("mimic_lit", float(vi.get("lit", 0.0)) if c.visible else 0.0)      # snop na Mimiku-zwłokach: połysk oczu i oddech
			c.set("mimic_echo", float(vi.get("echo", 0.0)) if c.visible else 0.0)    # echo krzyku (M8): ciało drga
			if rise >= 0.0 and c.visible:
				c.call("rise", rise, float(vi.get("since_reveal", 0.0)))           # wstaje „wstecz” (M7), potem widać model wroga
				var to := Level3D.px_to_m((mm as Node2D).global_position)      # odrzut w trakcie wstawania przesuwa ciało razem ze strefą trafień
				c.position = Vector3(to.x, to.y, lerpf(CORPSE_Z, 0.0, smoothstep(0.0, 1.0, rise)))
			elif rise < 0.0 and float(c.get("rise_u")) >= 0.0:
				c.call("end_rise")
				var home := Level3D.px_to_m(pr[0].global_position)
				c.position = Vector3(home.x, home.y, CORPSE_Z)
			c.call("track_rise", vi, rise >= 0.0)

## Mimik jako powalony kolega (MIMIC_PLAN.md M9): leży w modelu postaci kolegi (corpse3d.gd poza „downed”, świeży strój, bez plamy krwi),
## z sygnałami Mimika-zwłok (oczy i oddech w snopie, drgnięcie przy echu) i wstaje „wstecz”; potem widać model wroga w tym samym stroju.
func _sync_downed() -> void:
	for n in get_tree().get_nodes_in_group("mimic_downs"):
		var nid: int = n.get_instance_id()
		if not _downed.has(nid) and not n.is_queued_for_deletion():
			_downed[nid] = [n, null, ""]
	var cam_x := _cam_a.global_position.x
	for id in _downed.keys():
		var pr: Array = _downed[id]
		var n = pr[0]
		if not is_instance_valid(n) or (n as Node).is_queued_for_deletion():
			if pr[1] != null and is_instance_valid(pr[1]):
				(pr[1] as Node).queue_free()
			_downed.erase(id)
			continue
		var vi: Dictionary = n.view_info()
		var rise := float(vi.get("rise", -1.0)) if bool(vi.get("rise_down", false)) else -1.0      # zwłoki wstają w `_sync_corpses`
		var lying := bool(vi.get("as_downed", false))
		var model := String(vi.get("outfit_model", ""))
		if not bool(vi["alive"]) and pr[1] != null and is_instance_valid(pr[1]) and bool(pr[1].get("fallen")):
			pr[1].call("track_rise", vi)
			pr[1].visible = bool(pr[1].call("lie_dead", get_process_delta_time())) and absf(pr[1].position.x - cam_x) < CORPSE_CULL_M
			continue
		if not lying and rise < 0.0:
			if pr[1] != null and is_instance_valid(pr[1]):
				(pr[1] as Node).queue_free()
			_downed.erase(id)                                   # wstał albo wrócił do przebrania stojącego (koniec co-op)
			continue
		var c: Node3D = pr[1] if pr[1] != null and is_instance_valid(pr[1]) else null
		if c != null and lying and (bool(c.get("liked")) or bool(c.get("fallen"))):
			c.queue_free()                                      # restart misji: ciało po wstaniu jest już bez sprzętu
			c = null
		if (c == null or lying and model != String(pr[2])) and String(pr[2]) != "!" + model:      # także w połowie wstawania: dołączający nie widział go leżącego
			if c != null:
				c.queue_free()
			c = Corpse3D.new()
			var fl := -1.0 if float(n.get("_facing")) < 0.0 else 1.0         # serwer po demaskacji obraca go w tę stronę (enemy_mimic.gd `_down_flip`)
			if not c.call("build", model, "downed", hash(String(n.name)) & 0x7fffffff, fl, true, false):
				c.free()
				pr[1] = null
				pr[2] = "!" + model                               # bez pliku modelu nie budujemy co klatkę
				continue
			var at := Level3D.px_to_m(n.global_position)
			c.position = Vector3(at.x, at.y, CORPSE_Z)
			_set_layer(c, LAYER_WORLD)
			c.eye_light_layers(LAYER_WORLD, LAYER_ACTORS)
			_world.add_child(c)
			_wear_mate(c, vi)
			pr[1] = c
			pr[2] = model
		if c == null:
			continue
		if rise >= 0.0 and _decoy_shown(id):
			var d: Node = _decoys[id]
			c.position = Level3D.px_to_m(n.global_position)
			c.call("lie_like", _free_gear(d))                   # wstaje z pozy, w której leżał udawany kolega, w jego stroju
			_drop_decoy(id)
		c.visible = absf(c.position.x - cam_x) < CORPSE_CULL_M and not _decoy_shown(id)
		c.set("mimic_lit", float(vi.get("lit", 0.0)) if c.visible else 0.0)
		c.set("mimic_echo", float(vi.get("echo", 0.0)) if c.visible else 0.0)
		if rise >= 0.0 and c.visible:
			c.call("rise", rise, float(vi.get("since_reveal", 0.0)))
			var to := Level3D.px_to_m(n.global_position)        # odrzut w trakcie wstawania przesuwa ciało razem ze strefą trafień
			c.position = Vector3(to.x, to.y, 0.0 if bool(c.get("liked")) else lerpf(CORPSE_Z, 0.0, smoothstep(0.0, 1.0, rise)))
		elif rise < 0.0 and float(c.get("rise_u")) >= 0.0:
			c.call("end_rise")                                  # restart misji w połowie wstawania: znów leży, bez pozy i światła przemiany
		if rise < 0.0:
			var home := Level3D.px_to_m(n.global_position)      # co klatkę: klient po restarcie wraca do domu płynnie, nie w jednej klatce
			c.position = Vector3(home.x, home.y, CORPSE_Z)
		c.call("track_rise", vi, rise >= 0.0)

## Zaschnięta krew pod tułowiem (shader kałuży, `wet` = 0: matowa i ciemna). W geometrii mapy, jak kałuże — znika z mapą.
## `fed` (TRZOSEK_REST_PLAN.md T2): ciało je Trzosek — kałuża świeża (lśni), większa, pod brzuchem i bliżej płaszczyzny gry, w której stoi jedzący.
func _corpse_stain(at: Vector3, flip: float, fed := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	mi.mesh = pm
	if _blood_shader == null:
		_blood_shader = Shader.new()
		_blood_shader.code = BLOOD_SHADER.replace("//COMMON", Wetland3D.PROP_COMMON)
	var sm := ShaderMaterial.new()
	sm.shader = _blood_shader
	sm.set_shader_parameter("seed", fmod(at.x * 7.31, 40.0))
	sm.set_shader_parameter("wet", 0.8 if fed else 0.0)
	sm.set_shader_parameter("fade", 0.8)
	mi.material_override = sm
	mi.layers = LAYER_WORLD
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(at.x - (0.72 if fed else 0.25) * flip, at.y + 0.008, CORPSE_Z + (0.2 if fed else 0.1))      # pod udami, u jedzonego pod brzuchem (głowa w stronę −x · flip)
	mi.rotation.y = fmod(at.x, TAU)
	mi.scale = Vector3(CORPSE_STAIN_R * 1.4, 1.0, CORPSE_STAIN_R) * (1.35 if fed else 1.0)
	_geo.add_child(mi)
	return mi

## Wołane z `Vfx.splat` (szczątki, śmierć wroga) i `BloodDecals.add` (kapanie rannych): krew zbiera się w lśniące kałuże na gruncie.
## Plama blisko istniejącej ją powiększa (kałuża rośnie), nowa rozlewa się przez ok. 1,5 s; z czasem krew zasycha (matowieje) i znika.
## `acid`: kałuża kwasu (Vfx.acid_pool, wybuch gniazda) — nie zlewa się z krwią, świeci przez ACID_GLOW_S i paruje po ACID_LIFE_S.
func mirror_blood(pos: Vector2, radius: float, acid := false) -> void:
	if not _blood_supported(pos):
		return                                                 # trafienie w ścianę wykopu albo w powietrze strefy: kałuża nie ma na czym leżeć
	var lw := _leech_water_at(pos)
	if lw != null:
		if not acid:
			lw.blood(pos.x, randf_range(-0.35, 0.55), clampf(radius * PX * 1.7, 0.25, BLOOD_MAX_R))      # w basenie krew rozchodzi się w wodzie, nie leży na tafli
		return
	var at := Level3D.px_to_m(pos)
	var want := clampf(radius * PX * 1.7, 0.10, BLOOD_MAX_R)
	for b in _blood:
		var mi_v = b[0]
		if is_instance_valid(mi_v) and bool((mi_v as Node).get_meta("acid", false)) == acid and absf((mi_v as Node3D).position.x - at.x) < BLOOD_MERGE_M and absf((mi_v as Node3D).position.y - at.y) < 0.25:
			b[1] = minf(sqrt(float(b[1]) * float(b[1]) + want * want * 0.6), BLOOD_MAX_R)      # sumowanie powierzchni
			b[3] = 0.0                                                                         # znów świeża
			return
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	mi.mesh = pm
	var sm := ShaderMaterial.new()
	if _blood_shader == null:
		_blood_shader = Shader.new()
		_blood_shader.code = BLOOD_SHADER.replace("//COMMON", Wetland3D.PROP_COMMON)
	sm.shader = _blood_shader
	sm.set_shader_parameter("seed", randf() * 40.0)
	sm.set_shader_parameter("is_acid", acid)
	sm.set_shader_parameter("acid", 1.0 if acid else 0.0)
	mi.set_meta("acid", acid)
	mi.material_override = sm
	mi.layers = LAYER_WORLD
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(at.x, at.y + 0.015 + 0.0004 * float(_blood.size()), randf_range(-0.35, 0.55))
	mi.rotation.y = randf() * TAU
	mi.scale = Vector3(0.03, 1.0, 0.03)
	mi.set_meta("px", pos)
	_geo.add_child(mi)                                         # znika z geometrią mapy
	_blood.append([mi, want, 0.03, 0.0])
	if _blood.size() > BLOOD_MAX:
		var old: Array = _blood.pop_front()
		if is_instance_valid(old[0]):
			(old[0] as Node).queue_free()

## Smuga krwi za porwanym graczem (Żerca, ENEMY_PLAN.md F4d, wariant C): co `DRAG_STEP` px drogi ciągniętego ciała rozciągnięta plama wzdłuż
## przesunięcia — ślad prowadzi do legowiska. Czyta replikowane `taken`, więc smugę widzi każdy peer; zasycha i znika jak zwykła krew.
const DRAG_STEP := 16.0                     ## px świata między smugami (ok. 1 m)
var _drag_last := {}                        ## id gracza → pozycja ostatniej smugi

func _sync_drag_trails() -> void:
	for p in get_tree().get_nodes_in_group("players"):
		var id := p.get_instance_id()
		if not bool(p.get("taken")) or p.has_method("drag_carrier") and p.call("drag_carrier") == null:      # Żerca już schowany: smuga nie prowadzi do ukrytego
			_drag_last.erase(id)
			continue
		var pos: Vector2 = _vis_pos(p as Node2D)                # pod ciałem, które Żerca wlecze za sobą (player.gd `view_pos`), nie pod nim
		if not _drag_last.has(id):
			_drag_last[id] = pos
			continue
		var last: Vector2 = _drag_last[id]
		if pos.distance_to(last) >= DRAG_STEP:
			_drag_smear(last, pos)
			_drag_last[id] = pos

## Rozciągnięta plama między `a` i `b` (px świata) — ten sam shader co kałuże, wydłużona w osi ciągnięcia.
func _drag_smear(a: Vector2, b: Vector2) -> void:
	var at := Level3D.px_to_m((a + b) * 0.5)
	var length := a.distance_to(b) * PX * 1.7                    # brzeg plamy jest postrzępiony (shader) — zakładka, żeby ślad był ciągły
	var r := 0.12
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	mi.mesh = pm
	var sm := ShaderMaterial.new()
	if _blood_shader == null:
		_blood_shader = Shader.new()
		_blood_shader.code = BLOOD_SHADER.replace("//COMMON", Wetland3D.PROP_COMMON)
	sm.shader = _blood_shader
	sm.set_shader_parameter("seed", randf() * 40.0)
	mi.material_override = sm
	mi.layers = LAYER_WORLD
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(at.x, at.y + 0.015 + 0.0004 * float(_blood.size()), randf_range(0.05, 0.2))
	mi.rotation.z = atan2(b.y - a.y, b.x - a.x) * -1.0 if absf(b.x - a.x) > 0.001 else 0.0     # zbocze: smuga leży wzdłuż drogi
	mi.scale = Vector3(length * 0.5, 1.0, 0.30)                    # od razu pełna: ciało przesuwa się, krew się nie rozlewa
	_geo.add_child(mi)
	_blood.append([mi, r, r, 0.0, Vector2(length * 0.5 / r, 0.30 / (r * 0.8))])     # ok. 0,6 m w głąb: kamera patrzy prawie z boku, wąska smuga byłaby kreską
	if _blood.size() > BLOOD_MAX:
		var old: Array = _blood.pop_front()
		if is_instance_valid(old[0]):
			(old[0] as Node).queue_free()

## Kałuża w strefie wydobycia leży na skale strefy: punkt tuż pod nią musi być lity (`DigZone.solid_at_px`). Poza strefami — zawsze
## (kafle mapy pod kałużą się nie zmieniają). Uwaga z gry 2026-11-22: po odkopaniu gruntu plamy krwi wisiały w powietrzu wykopu.
func _blood_supported(pos: Vector2) -> bool:
	for z in get_tree().get_nodes_in_group("dig_zones"):
		if not is_instance_valid(z) or not (z as Node).has_method("solid_at_px"):
			continue
		var below := pos + Vector2(0.0, 2.0)                    # punkt pod kałużą; pod dnem strefy leży już kafel mapy (lity)
		if (z.rect_px() as Rect2).has_point(below):
			return bool(z.solid_at_px(below)) or bool(z.solid_at_px(below + Vector2(0.0, 1.5)))
	return true

var _blood_check_t := 0.0

func _sync_blood(delta: float) -> void:
	_blood_check_t -= delta
	var check := _blood_check_t <= 0.0
	if check:
		_blood_check_t = 0.4
	var i := 0
	while i < _blood.size():
		var b: Array = _blood[i]
		if not is_instance_valid(b[0]):
			_blood.remove_at(i)
			continue
		var mi := b[0] as MeshInstance3D
		b[2] = move_toward(float(b[2]), float(b[1]), delta * maxf(0.06, (float(b[1]) - float(b[2])) * 1.4))      # rozlewanie: szybko, potem coraz wolniej
		b[3] = float(b[3]) + delta
		var st: Vector2 = b[4] if b.size() > 4 else Vector2.ONE           # smuga ciągnięcia: rozciągnięta w osi x
		mi.scale = Vector3(float(b[2]) * st.x, 1.0, float(b[2]) * 0.8 * st.y)
		var sm := mi.material_override as ShaderMaterial
		sm.set_shader_parameter("wet", (1.0 - smoothstep(25.0, 70.0, float(b[3]))) * (0.3 if b.size() > 4 else 1.0))   # smuga: rozmazana, mniej lśni
		if check and mi.has_meta("px") and not _blood_supported(mi.get_meta("px")):
			mi.queue_free()                                    # grunt pod kałużą odkopany
			_blood.remove_at(i)
			continue
		var acid := bool(mi.get_meta("acid", false))
		if acid:
			sm.set_shader_parameter("acid", 1.0 - smoothstep(1.0, ACID_GLOW_S, float(b[3])))
		var fade := 1.0 - (smoothstep(ACID_LIFE_S - 4.0, ACID_LIFE_S, float(b[3])) if acid else smoothstep(110.0, 130.0, float(b[3])))
		sm.set_shader_parameter("fade", fade)
		if fade <= 0.0:
			mi.queue_free()
			_blood.remove_at(i)
			continue
		i += 1

# ---------------------------------------------------------------- tor drezyny

const RAIL_H := 0.5 * PX                    ## wysokość szyny [m] — bieżnia koła drezyny (oś handcar.gd WHEEL_R + 0,5 px nad torem) stoi na jej główce
const RAIL_Z := [0.98, 0.32]                ## szyna bliższa kamerze i dalsza (koła drezyny na obu: handcar.gd meta `rail`) — obie w korycie przed peronem (TRENCH_Z0 0,22)
const TRACK_ZC := 0.65                      ## oś toru (w pół drogi między RAIL_Z): tu stoi korpus drezyny i pasażerowie

const PUMP_BAR_LEN := 0.76                  ## m: poprzeczny drążek rączki dźwigni na całą szerokość pokładu (±0,41 m) — dwie osoby obok siebie
const PUMP_BAR_R := 0.035                   ## m: promień drążka (chwyt dłonią)

## Poprzeczne drążki na obu końcach dźwigni drezyny (HANDCAR_RIDE_PLAN.md D3): model ma przy końcach belki tylko krótkie słupki, a pompujący
## trzymają drążek oburącz. Dzieci przegubu dźwigni (jednostka = px świata, skala przegubu przelicza na metry), więc kiwają się z belką;
## środek drążka = handcar.gd `GRIP` (oś y w 3D w górę).
func _add_pump_bars(pivot: Node3D, car: Node) -> void:
	var grip: Vector2 = car.get("GRIP") if car != null and car.get("GRIP") != null else Vector2(15.0, -3.7)
	var cm := CylinderMesh.new()
	cm.top_radius = PUMP_BAR_R / PX
	cm.bottom_radius = PUMP_BAR_R / PX
	cm.height = PUMP_BAR_LEN / PX
	cm.radial_segments = 12
	cm.rings = 1
	var steel := Level3D.make_pbr("metal", 0.6, Color(0.36, 0.35, 0.33), 0.45, 1.0, 1.0)
	for side in [-1.0, 1.0]:
		var bar := MeshInstance3D.new()
		bar.name = "PumpBar"
		bar.mesh = cm
		bar.material_override = steel
		bar.position = Vector3(side * grip.x, -grip.y, 0.0)
		bar.rotation = Vector3(PI * 0.5, 0.0, 0.0)          # oś walca (Y) w poprzek toru (Z)
		bar.layers = LAYER_WORLD
		pivot.add_child(bar)

## Trasa drezyny [x0, x1, y] w pikselach świata (od stacji do końca toru przy wyjściu, w dowolnym kierunku) albo pusta tablica.
## Liczona raz na mapę — potem drezyna jeździ, a tor i koryto zostają.
func _rail_span() -> Array:
	var mid := String(_level.get("map_id"))
	if _span_map == mid:
		return _span
	var hc := get_tree().get_first_node_in_group("handcar") as Node2D
	if hc == null:
		return []
	var exits = _level.get("exits")
	var xa := hc.global_position.x
	var xb := xa
	if exits != null and not (exits as Array).is_empty():
		xb = ((exits as Array)[0] as Vector2).x + 70.0
	_span = [minf(xa, xb) - 60.0, maxf(xa, xb) + 60.0, hc.global_position.y]
	_span_map = mid
	return _span

## Tor pod drezyną od stacji startowej do końca trasy (wyjście poziomu), w korycie z `_build_steps`. Budowany raz na geometrię mapy.
func _build_rails() -> void:
	if _rail_span().is_empty() or _geo.has_node("Rails"):
		return
	var root := Node3D.new()
	root.name = "Rails"
	_geo.add_child(root)
	Track3D.build(root, Shell3D.rail_trench)
	for n in root.get_children():
		(n as MeshInstance3D).layers = LAYER_WORLD

# ---------------------------------------------------------------- przedmioty HD (meble, skrytki, pickupy, generator, drezyna)

const ITEM_TONE := 0.7                      ## przyciemnienie albedo kart: przedmiot z własnym światłem (skrytka, pickup) stoi tuż przy nim
const ITEM3D_DIR := "res://art/items3d/"
## Skala modeli przedmiotów względem wymiarów z potoku sprite'ów (1 jednostka = 1 px świata): meble i sprzęt kryjówki stały w skali
## „komiksowej" (stół 1,55 m, szafka 2,54 m, radiostacja jak lodówka), a znajdźki były 2–8 razy większe od prawdziwych (granat 0,6 m) —
## przy postaci 1,8 m i broni w naturalnej skali. Meble → wymiary naturalne, znajdźki → ok. 1,5–2× naturalnych (zostają czytelne: poświata,
## znacznik rodzaju). Tylko obraz: przedmioty stoją za płaszczyzną gry albo nie mają kolizji. Skrzynie i beczki (prop.gd) mają ciała 2D, na
## których się staje — ich skala zostaje. Sprawdza tools/test_proportions.gd.
const ITEM_SCALE := {
	"table": 0.78, "chair": 0.73, "stool": 0.76, "cot": 0.76, "workshop": 0.9, "locker": 0.73, "shelf": 0.8, "radio_set": 0.5, "lamp": 0.5,
	"frag": 0.37, "smoke": 0.5, "phos": 0.35, "flare": 0.6, "mine": 0.6, "ammo": 0.7, "medkit": 0.6, "dressing": 0.42, "charge": 0.65, "defib": 0.6,
	"scanner": 0.45, "tag": 0.6, "padlock": 0.4, "battery": 0.28, "tape": 0.4, "charger": 1.0,
}
const ITEM_BACK := ["shelf", "table", "chair", "locker", "cot", "stool", "board", "results_board", "workshop", "tools_wall", "rack"]
## Głębia (z, m) przedmiotów stojących między płaszczyzną gry a meblami: sejf (skrzynia patrolu) stoi tuż za graczem, poza ślizgowym
## światłem latarki przy samej płaszczyźnie, a niski nie ginie w głębi jak meble z ITEM_BACK.
## Generator (bryła 1,8 m w głąb) przodem ramy na −0,38 m: gracz staje przed nim, a nie w środku.
const ITEM_Z := {"strongbox": -0.85, "strongbox_open": -0.85, "charger": -0.85, "generator": -1.1}      # ładowarka (BATTERY_PLAN.md B3) też za graczem, który przy niej stoi

## Każdy sprite z `ItemsHd.make` (grupa „items_hd”) dostaje w scenie 3D kartę z tym samym albedo i mapą normalnych: oświetlają ją światła 3D,
## rzuca cień na ścianę za sobą, łapie SSAO i mgłę — zamiast płaskiego rysunku 2D z osobnym oświetleniem nałożonego na obraz 3D.
## Meble stoją w głębi (przy ścianie tła), reszta tuż za płaszczyzną gry. Sprite 2D zostaje (logika, światła 2D), tylko jest przezroczysty.
func _sync_items() -> void:
	for n in get_tree().get_nodes_in_group("items_hd"):
		var sp := n as ItemsHd.ItemMark
		if sp == null or sp.is_queued_for_deletion() or _items.has(sp.get_instance_id()):
			continue
		var par := sp.get_parent()
		if par != null and par.is_in_group("props"):
			continue                                  # skrzynie i beczki mają własne bryły (_sync_props)
		var nm := String(sp.get_meta("hd_name", ""))
		if not _item_ready("ammo" if nm == "cache" else nm):
			continue                                  # model w drodze (wątek wczytywania) — postawimy go w jednej z następnych klatek
		_make_item(sp)
	for id in _items.keys():
		var it: Array = _items[id]
		var src_v = it[0]
		var mi: Node3D = it[1]
		if not is_instance_valid(src_v) or (src_v as Node).is_queued_for_deletion():
			if is_instance_valid(mi):
				mi.queue_free()
			_items.erase(id)
			_cache_piles.erase(id)
			continue
		var sp := src_v as ItemsHd.ItemMark
		mi.visible = sp.is_visible_in_tree()
		if not mi.visible:
			continue
		if _cache_piles.has(id):                               # sterta skrzyni z mapy idzie za bronią drużyny (zmiana broni, śmierć, dołączenie)
			var keys := _team_primaries()
			if keys != _cache_piles[id]:
				_cache_piles[id] = keys
				_build_cache_pile(mi, keys, float(sp.get_meta("hd_dark", 0.0)) * 0.35)
		var xf := sp.global_transform
		var sc := xf.get_scale()
		if bool(it[5]):                                        # model 3D: początek w stopach sprite'a, jednostka modelu = piksel świata
			var k := absf(sc.x) * ItemsHd.ppw(String(sp.get_meta("hd_name", ""))) * PX * float(ITEM_SCALE.get(String(sp.get_meta("hd_name", "")), 1.0))
			var fl := -1.0 if (sp.flip_h != (xf.determinant() < 0.0)) else 1.0
			# stopy modelu = dolna krawędź bryły w ramce sprite'a (dla sprite'ów obracanych wokół środka — koła, dźwignia — to nie jest początek węzła)
			var nm3 := String(sp.get_meta("hd_name", ""))
			var feet := xf.origin if (it.size() > 6 and bool(it[6])) else xf * (sp.offset + Vector2(0.0, ItemsHd.frame_px(nm3).y * 0.5 - ItemsHd.PAD))
			(it[1] as Node3D).position = Level3D.px_to_m(feet) + Vector3(0.0, 0.0, float(it[3]))
			if nm3.begins_with("handcar"):                         # drezyna stoi w korycie: pokład równo z peronem
				(it[1] as Node3D).position.y -= Level3D.TRENCH_D
			(it[1] as Node3D).rotation = Vector3(0.0, 0.0, -xf.get_rotation())
			(it[1] as Node3D).scale = Vector3(k * fl, k, k)
			continue
		var ts := ItemsHd.frame_px(String(sp.hd_name))
		var centre := xf * sp.offset
		mi.position = Level3D.px_to_m(centre) + Vector3(0.0, 0.0, float(it[3]))
		mi.rotation = Vector3(0.0, 0.0, -xf.get_rotation())
		var flip := -1.0 if (sp.flip_h != (xf.determinant() < 0.0)) else 1.0
		mi.scale = Vector3(ts.x * absf(sc.x) * PX * flip, ts.y * absf(sc.y) * PX, 1.0)
		var m := it[2] as StandardMaterial3D
		var md := sp.modulate
		var up := sp.get_parent()
		while up is CanvasItem and up != _level:               # mnożniki koloru rodziców (błysk trafienia, zanikanie)
			md *= (up as CanvasItem).modulate
			up = up.get_parent()
		m.albedo_color = Color(md.r * ITEM_TONE, md.g * ITEM_TONE, md.b * ITEM_TONE, md.a)

## Iskra rzadkiej znajdźki (DIG_LOOT_PLAN.md K6, pickup.gd `rarity`): nad rzadkim łupem co ok. 2,4 s błyska krótka gwiazdka w kolorze jego
## poświaty (addytywny quad przed przedmiotem) — rzadkość widać od razu, także w świetle lamp, gdzie sama poświata ginie. Faza z id węzła,
## więc kilka rzadkich rzeczy obok siebie nie błyska naraz. Zwykłe i fabularne bez iskry (fabularna oddycha poświatą).
const LOOT_GLINT_UP := 7.0                  ## iskra tyle px nad stopami przedmiotu
const LOOT_GLINT_Z := 0.18                  ## przed przedmiotem [m]
var _loot_glints := {}                      ## id pickupu → [pickup, MeshInstance3D, faza]

## Znacznik celu interakcji lokalnego gracza (INTERACT_KEY_PLAN.md, interact_mark.gd): litera [E] w krążku (przy broni para [E] + [H], na
## padzie Classic [B] z przytrzymaniem) na wierzchu obiektu wybranego przez interact.gd, w warstwie ekranu pasków życia — nad postaciami, pod
## HUD-em. Wyłączony opcją „Interaction highlight”, w oględzinach broni (widok z oczu), na strzelnicy, pod raportem po akcji i z `--nohud`.
func _sync_interact_mark(delta: float) -> void:
	if _bars_layer == null or not is_instance_valid(_bars_layer):
		return
	if _imark == null or not is_instance_valid(_imark):
		_imark = InteractMark.new()
		_imark.name = "InteractMark"
		_bars_layer.add_child(_imark)
	var tgt := Interact.target(self)
	var show: bool = Settings.interact_mark and _fp <= 0.0 and _rp <= 0.0 and not Settings.dev_nohud and not ResultScreen.showing()
	var off: Dictionary = Interact.current(self) if tgt != null else {}
	var fit := _target_box(tgt, delta) if tgt != null and show and bool(off.get("fit", true)) else Rect2()
	var pressed := Input.is_action_just_pressed(&"interact") and tgt != null
	var pressed_alt := Input.is_action_just_pressed(&"inspect_weapon") and tgt != null
	var me := Interact.local_player(get_tree())
	var look: float = me.weapons.pad_look_progress() if me != null and me.get("weapons") != null else -1.0
	if tgt != null and Profile.target != "":
		var gs := Upgrades.goal_station(Profile.target)     # E4 (UPGRADES_CLARITY_PLAN.md P4): stanowisko, które teraz posuwa cel — złota obwódka
		if gs != "" and tgt.is_in_group(gs):
			off = off.duplicate()
			off["goal"] = true
	if not ekey_force.is_empty() and tgt != null:
		off = off.duplicate()                                  # dev (--ekeyshots, tools/shot_interact_key.gd): wymuszony stan oferty
		if ekey_force.has("prog") and not ekey_force.has("prog_state"):
			off.erase("prog_state")                            # wymuszony postęp bez stanu — jak moje przytrzymanie
		for k in ekey_force:
			if not (k in ["pressed", "pressed_alt", "look"]):
				off[k] = ekey_force[k]
		pressed = pressed or bool(ekey_force.get("pressed", false))
		pressed_alt = pressed_alt or bool(ekey_force.get("pressed_alt", false))
		look = float(ekey_force.get("look", look))
		ekey_force.erase("pressed")                            # naciśnięcie trwa jedną klatkę
		ekey_force.erase("pressed_alt")
	var tapped := false
	if me != null and me.get("weapons") != null:
		tapped = tgt != null and me.weapons.pad_tapped == tgt
		me.weapons.pad_tapped = null
	var completed := Interact.take_completion()
	if not Settings.interact_mark or Settings.dev_nohud or ResultScreen.showing():
		completed = -1
	if ekey_force.erase("complete"):
		completed = int(off.get("gesture", -1))
	if ekey_force.erase("tapped"):
		tapped = true
	_imark.tick(delta, tgt, off, show, Settings.reduce_fx, fit, pressed, pressed_alt, look, completed, tapped)

## Ramka znacznika z bryły celu: rzut jego modeli 3D z oka kamery na płaszczyznę gry (interact_mark.gd `project_box`), więc ramka obejmuje
## to, co widać na ekranie, także sejf i meble w głębi. Modele celu to przedmioty HD jego poddrzewa (`_items`: sejf, generator, tablica
## narzędzi, drezyna), wyposażenie stanowisk kryjówki (`_station_props3d`) i broń (`_guns`). Pusty prostokąt (zwłoki, pusty otwór, strefa wydobycia, powalony kolega) — znacznik bierze ręczny `box` oferty.
func _target_box(n: Node, delta: float) -> Rect2:
	if n != _imark_src:
		_imark_src = n
		_imark_meshes.clear()
		_imark_scan = 0.0
	for mi in _imark_meshes:
		if not is_instance_valid(mi):
			_imark_meshes.clear()                              # model przebudowany (sterta skrzyni, nowy egzemplarz) — zbierz od nowa
			_imark_scan = 0.0
			break
	if _imark_meshes.is_empty():
		_imark_scan -= delta
		if _imark_scan > 0.0:
			return Rect2()
		_imark_scan = 0.5
		_imark_meshes = _target_meshes(n)
	var boxes := []
	for mi in _imark_meshes:
		var m := mi as MeshInstance3D
		if m.mesh != null and m.is_visible_in_tree():
			boxes.append(m.global_transform * m.get_aabb())
	return InteractMark.project_box(boxes, _cam_a.global_position)

func _target_meshes(n: Node) -> Array:
	var roots: Array = []
	var g = _guns.get(n.get_instance_id())
	if g != null and is_instance_valid(g[5]):
		roots.append(g[5])                                     # sam model broni, bez kłódki i tabliczki stojaka
	var st = _station_props3d.get(n.get_instance_id())
	if st != null and is_instance_valid(st):
		roots.append(st)                                       # wyposażenie stanowiska kryjówki (ława, szafki, tokarka…)
	for id in _items:
		var it: Array = _items[id]
		if is_instance_valid(it[0]) and is_instance_valid(it[1]) and n.is_ancestor_of(it[0]):
			roots.append(it[1])
	var out: Array = []
	for r in roots:
		if r is MeshInstance3D:
			out.append(r)                                      # karta zastępcza przedmiotu bez modelu
		out.append_array((r as Node).find_children("*", "MeshInstance3D", true, false))
	return out

func _sync_loot_glints() -> void:
	var t := float(Time.get_ticks_msec()) * 0.001
	for n in get_tree().get_nodes_in_group("pickups"):
		var id := n.get_instance_id()
		if _loot_glints.has(id) or int(n.get("rarity")) != 1 or bool(n.get("static_display")):
			continue
		var col: Color = (n.call("_glow_color") as Color).lerp(Color.WHITE, 0.45)
		var root := Node3D.new()
		root.name = "LootGlint"
		_world.add_child(root)
		var mats: Array = []
		for sz in [Vector3(1.0, 1.0, 1.0), Vector3(2.2, 0.09, 1.0), Vector3(0.09, 2.2, 1.0)]:     # jądro i dwa promienie gwiazdki
			var q := _glow_quad(Color(col.r, col.g, col.b, 0.0))
			q.layers = LAYER_WORLD | LAYER_ACTORS
			q.scale = sz
			root.add_child(q)
			mats.append(q.material_override)
		_loot_glints[id] = [n, root, fposmod(float(id % 1000) * 0.37, TAU), mats]
	for id in _loot_glints.keys():
		var g: Array = _loot_glints[id]
		var q := g[1] as Node3D
		if not is_instance_valid(g[0]) or (g[0] as Node).is_queued_for_deletion():
			if is_instance_valid(q):
				q.queue_free()
			_loot_glints.erase(id)
			continue
		var pk := g[0] as Node2D
		var k := pow(maxf(0.0, sin(t * 2.6 + float(g[2]))), 8.0)                   # błysk ok. 0,4 s raz na okres (~2,4 s)
		q.visible = k > 0.01 and pk.is_visible_in_tree()
		if not q.visible:
			continue
		q.position = Level3D.px_to_m(pk.global_position + Vector2(0.0, -LOOT_GLINT_UP)) + Vector3(0.0, 0.0, LOOT_GLINT_Z)
		q.rotation.z = t * 0.8
		q.scale = Vector3.ONE * (0.08 + 0.28 * k)
		for m in g[3]:
			(m as StandardMaterial3D).albedo_color.a = 0.95 * k

## Model 3D przedmiotu (art/items3d/<nazwa>.glb z `tools/prep_items3d.py`) albo null, gdy go nie ma; sceny są trzymane w pamięci podręcznej.
func _item_scene(name: String) -> PackedScene:
	if not _item_scenes.has(name):
		var path := ITEM3D_DIR + name + ".glb"
		var ps: PackedScene = null
		if _item_pending.has(name):
			_item_pending.erase(name)
			ps = ResourceLoader.load_threaded_get(path) as PackedScene       # czeka na wątek, jeśli jeszcze wczytuje
		if ps == null and ResourceLoader.exists(path) and not "--noitems3d" in OS.get_cmdline_user_args():
			ps = load(path) as PackedScene
		_item_scenes[name] = ps
	return _item_scenes[name]

## Czy model przedmiotu `name` można już postawić. W trakcie gry nowy model (pierwsza apteczka, zaopatrzenie z wroga, kołki wyjścia
## po zaliczeniu celu) wczytuje się w tle, a przedmiot pojawia się w 3D kilka klatek później — `load` w wątku gry zacinał klatkę
## na 40–160 ms (--hitchtest, i9 + RTX 3080, 2026-10-31). Pod planszą wczytywania i bez niej (zrzuty, pomiary) — od razu.
func _item_ready(name: String) -> bool:
	if _item_scenes.has(name) or _load_now():
		return true
	var path := ITEM3D_DIR + name + ".glb"
	if not _item_pending.has(name):
		if not ResourceLoader.exists(path) or "--noitems3d" in OS.get_cmdline_user_args() or ResourceLoader.load_threaded_request(path) != OK:
			return true                                        # bez modelu albo bez wątku: `_item_scene` rozstrzygnie od razu
		_item_pending[name] = path
	return ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS

## Modele wczytywać od razu (w tej klatce): pod planszą wczytywania albo tam, gdzie planszy nie ma (zrzuty, pomiary, nagrania).
## W oknie pomiaru --perf (`perf_live`) jak w grze — w tle: łup z wybuchu w tłumie (--perfkill) wczytywany w wątku gry dokładał
## do klatki wybuchu 4–40 ms, których w grze nie ma.
func _load_now() -> bool:
	return curtain_up() or (not curtain_enabled and not perf_live)

static var perf_live := false              ## dev (dev/dev_perf.gd `_perf_run`): trwa okno pomiaru — nowe modele przedmiotów wczytują się w tle

## Egzemplarz modelu przedmiotu na warstwie świata; `glow` > 0 dodaje słabą emisję z koloru (przedmioty widoczne w ciemności).
func _item_model(name: String, glow := 0.0) -> Node3D:
	var ps := _item_scene(name)
	if ps == null:
		return null
	var root := ps.instantiate() as Node3D
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.layers = LAYER_WORLD
		if mi.mesh != null and not _item_tuned.has(name):         # jednorazowo na model: słabszy połysk — w bliskim świetle latarki mapa chropowatości
			for s in mi.mesh.get_surface_count():                  # z generatora dawała „pogniecione” odbłyski na drewnie i płótnie
				var sm := mi.mesh.surface_get_material(s) as BaseMaterial3D
				if sm != null:
					sm.metallic_specular = 0.12
					sm.metallic = minf(sm.metallic, 0.6)
		if glow > 0.0 and mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var bm := mi.mesh.surface_get_material(s) as BaseMaterial3D
				if bm == null or bm.emission_enabled:
					continue
				var dm := bm.duplicate() as BaseMaterial3D
				dm.emission_enabled = true
				dm.emission_texture = dm.albedo_texture
				dm.emission_energy_multiplier = glow
				mi.set_surface_override_material(s, dm)
	_item_tuned[name] = true
	return root

## Wygląd naboi broni: [rodzaj, liczba sztuk rozsypanych przy skrzynce]. Rodzaje rysuje `_ammo_round`.
const AMMO_LOOK := {
	"m83": ["rifle", 3], "p64": ["pistol", 3], "spread12": ["shell", 3], "srut8": ["shell_g", 3], "lr7": ["cell", 2], "hkm9": ["fuel", 1],
	"gniew4": ["grenade40", 2], "sokol6": ["rocket", 2], "widmo1": ["slug", 2], "ciegno6": ["bolt", 2],
}
## Promień leżącego naboju (jednostki modelu): oś na tej wysokości nad ziemią.
const AMMO_LIE_R := {"rifle": 0.45, "pistol": 0.45, "shell": 0.72, "shell_g": 0.72, "cell": 1.04, "grenade40": 1.1, "rocket": 0.8, "slug": 0.36}
const AMMO_LOOSE_K := 1.35                  ## skala rozsypanych naboi względem skrzynki (większe niż w naturze — czytelne w kamerze gry)

## Skrzynka amunicji bez tabliczki: przed nią leży kilka naboi broni, do której jest (łuski karabinowe, śrut, ogniwa lasera, kanister,
## granaty 40 mm, rakietki, pręty railguna, bełty) — rodzaj amunicji widać po nich, jak na stercie skrzyni z mapy.
func _add_kind_tag(sp: ItemsHd.ItemMark, model: Node3D) -> void:
	var owner_n := sp.get_parent().get_parent() if sp.get_parent() != null else null
	if owner_n == null or owner_n.get("kind") == null or String(owner_n.get("kind")) != "ammo":
		return
	var front := -INF
	var span := Vector2(INF, -INF)                             # zakres x bryły: środek modelu z generatora nie zawsze leży w x = 0
	for mn in model.find_children("*", "MeshInstance3D", true, false):
		var ab: AABB = _local_xf(mn as MeshInstance3D, model) * (mn as MeshInstance3D).get_aabb()
		front = maxf(front, ab.end.z)
		span = Vector2(minf(span.x, ab.position.x), maxf(span.y, ab.end.x))
	if front == -INF:
		return
	_loose_rounds(model, String(Weapons.def(int(owner_n.get("arg"))).key), Vector3((span.x + span.y) * 0.5, 0.0, front + 1.4),
			span.y - span.x, int(owner_n.get_instance_id()))

## Naboje broni `key` rozsypane na ziemi wokół `at` (w poprzek ok. `width`): leżą osią w bok, każdy pod innym kątem; kanister stoi.
## `k` — jednostka modelu ammo.glb w jednostkach rodzica (na stercie skrzyni z mapy rodzic ma inną skalę niż skrzynka).
func _loose_rounds(parent: Node3D, key: String, at: Vector3, width: float, seed_v: int, k := 1.0) -> void:
	var sk := AMMO_LOOSE_K * k
	var look: Array = AMMO_LOOK.get(key, ["rifle", 3])
	var kind := String(look[0])
	var n := int(look[1])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	for i in n:
		var r := Node3D.new()
		r.name = "LooseRound"
		parent.add_child(r)
		_ammo_round(r, kind)
		var x := at.x + (float(i) - float(n - 1) * 0.5) * width * 0.32 + rng.randf_range(-0.8, 0.8) * k
		var z := at.z + rng.randf_range(-0.6, 0.6) * k
		r.scale = Vector3.ONE * sk
		if kind == "fuel":                                     # kanister stoi obok skrzynki
			r.position = Vector3(x, 0.0, z)
			r.rotation.y = rng.randf_range(-0.5, 0.5)
		elif kind == "bolt":                                   # bełt leży już poziomo (oś x)
			r.position = Vector3(x, 0.45 * sk, z)
			r.rotation.y = rng.randf_range(-0.6, 0.6)
		else:                                                  # nabój stoi w osi y: obrót o 90° wokół z kładzie go na boku
			r.position = Vector3(x, float(AMMO_LIE_R.get(kind, 0.5)) * sk, z)
			r.rotation = Vector3(0.0, rng.randf_range(-1.2, 1.2), -PI * 0.5)

# ---------------------------------------------------------------- skrzynia z mapy jako sterta zawartości

const CACHE_PILE_MAX := 3                   ## najwięcej skrzynek amunicji na stercie (po jednej na broń)

## Bronie główne, które skrzynia z mapy uzupełni (jak `pickup._try_cache`: żywi gracze ludzie), klucze posortowane, najwyżej CACHE_PILE_MAX.
func _team_primaries() -> Array:
	var keys: Array = []
	for p in get_tree().get_nodes_in_group("players"):
		if bool(p.get("is_bot")) or bool(p.get("dead")) or not p.has_method("kit_primaries"):
			continue
		for w in p.kit_primaries():
			if int(w) >= 0:
				var k := String(Weapons.def(int(w)).key)
				if not keys.has(k):
					keys.append(k)
	keys.sort()
	return keys.slice(0, CACHE_PILE_MAX)

## Skrzynia z mapy (pickup „cache”) rysowana jako sterta tego, co daje: skrzynka amunicji na każdą broń główną drużyny (jedna obok drugiej),
## przed nimi rozsypane naboje tych broni, flara oparta o stos. Jednostka modelu = piksel świata w skali skrzyni z mapy.
func _build_cache_pile(root: Node3D, keys: Array, glow: float) -> void:
	for c in root.get_children():
		root.remove_child(c)
		c.queue_free()
	var kc := ItemsHd.ppw("cache") * float(ITEM_SCALE.get("cache", 1.0))
	var ka := ItemsHd.ppw("ammo") * float(ITEM_SCALE["ammo"]) / kc        # skrzynka i flara w tej samej skali co na ziemi osobno
	var kf := ItemsHd.ppw("flare") * float(ITEM_SCALE["flare"]) / kc
	var crates: Array = keys.duplicate() if not keys.is_empty() else [""]
	var size := Vector3(10.4, 8.6, 9.0)                        # bryła ammo.glb (tools/prep_items3d.py: szerokość 10,4 × wysokość 8,6)
	var w := size.x * ka
	# wszystkie na ziemi obok siebie: druga stała na uchwycie pierwszej, a nie na wieku, i wisiała w powietrzu
	var spots := [Vector3(-w * 0.28, 0.0, 0.0), Vector3(w * 0.78, 0.0, -1.2), Vector3(w * 1.80, 0.0, 0.3)]
	var tilt := [0.06, -0.2, 0.14]
	var right := -INF
	for i in crates.size():
		var m := _item_model("ammo", glow)
		if m == null:
			continue
		m.name = "PileCrate%d" % i
		m.scale = Vector3.ONE * ka * (0.94 if i == 1 else 1.0)
		m.position = spots[i]
		m.rotation.y = tilt[i]
		root.add_child(m)
		right = maxf(right, (spots[i] as Vector3).x + w * 0.5)
	var left := (spots[0] as Vector3).x - w * 0.5
	var lane := (right - left) / float(crates.size())          # naboje każdej broni na osobnym odcinku przed stertą, żeby się nie mieszały
	for i in crates.size():
		if String(crates[i]) != "":
			_loose_rounds(root, String(crates[i]), Vector3(left + lane * (float(i) + 0.5), 0.0, (size.z * 0.5 + 1.8 + 0.5 * float(i)) * ka),
					lane * 0.9, i * 7919 + 13, ka)
	var fl := _item_model("flare", glow)
	if fl != null:                                              # flara oparta o stos z prawej, leży ukośnie
		fl.name = "PileFlare"
		fl.scale = Vector3.ONE * kf * 0.75                       # flara w pełnej skali przytłaczała skrzynki
		fl.position = Vector3(right + 15.8 * kf * 0.2, 0.0, 1.8)
		fl.rotation = Vector3(0.0, -0.35, 1.18)
		root.add_child(fl)

## Jeden nabój danego rodzaju, stojący pionowo (dno w y = 0); bełt leży poziomo.
func _ammo_round(r: Node3D, look: String) -> void:
	var brass := _ammo_mat(Color(0.78, 0.6, 0.3), 0.35, 0.4)
	match look:
		"rifle", "pistol":
			var h := 3.0 if look == "rifle" else 1.6
			_ammo_cyl(r, 0.45, 0.45, h, 0.0, brass)                                     # łuska
			_ammo_cyl(r, 0.42, 0.08, 1.2 if look == "rifle" else 0.7, h, _ammo_mat(Color(0.7, 0.38, 0.2), 0.35, 0.4))      # pocisk
		"shell", "shell_g":
			_ammo_cyl(r, 0.72, 0.72, 0.7, 0.0, brass)                                   # mosiężna stopka
			_ammo_cyl(r, 0.7, 0.7, 2.2, 0.7, _ammo_mat(Color(0.6, 0.1, 0.08) if look == "shell" else Color(0.18, 0.4, 0.2), 0.55))
		"cell":
			_ammo_cyl(r, 1.0, 1.0, 3.6, 0.0, _ammo_mat(Color(0.16, 0.17, 0.18), 0.5, 0.3))
			_ammo_cyl(r, 0.5, 0.5, 0.35, 3.6, _ammo_mat(Color(0.6, 0.62, 0.65), 0.4, 0.4))      # styk
			var gm := _ammo_mat(Color(0.4, 0.85, 1.0), 0.4)
			gm.emission_enabled = true
			gm.emission = Color(0.4, 0.85, 1.0)
			gm.emission_energy_multiplier = 1.2
			_ammo_cyl(r, 1.04, 1.04, 0.5, 2.4, gm)                                       # świecący pasek naładowania
		"fuel":
			var red := _ammo_mat(Color(0.55, 0.1, 0.07), 0.5)
			_ammo_box(r, Vector3(3.4, 4.2, 1.4), Vector3(0.0, 2.1, 0.0), red)            # kanister
			_ammo_box(r, Vector3(1.6, 0.5, 0.6), Vector3(-0.6, 4.45, 0.0), red)          # rączka
			_ammo_cyl(r, 0.35, 0.35, 0.6, 4.2, _ammo_mat(Color(0.2, 0.2, 0.2), 0.5)).position.x = 1.1      # korek
		"grenade40":
			_ammo_cyl(r, 1.1, 1.1, 1.3, 0.0, brass)                                       # krótka łuska
			_ammo_cyl(r, 1.05, 0.55, 1.5, 1.3, _ammo_mat(Color(0.33, 0.36, 0.2), 0.6))   # oliwkowa głowica
			_ammo_cyl(r, 1.06, 1.06, 0.2, 1.6, _ammo_mat(Color(0.75, 0.62, 0.15), 0.5))  # żółty pasek (odłamkowy)
		"rocket":
			var ol := _ammo_mat(Color(0.3, 0.33, 0.2), 0.6)
			_ammo_cyl(r, 0.5, 0.5, 3.4, 0.6, ol)                                         # korpus
			_ammo_cyl(r, 0.5, 0.05, 1.1, 4.0, _ammo_mat(Color(0.6, 0.12, 0.08), 0.5))   # czerwony czubek
			_ammo_box(r, Vector3(1.6, 0.9, 0.12), Vector3(0.0, 0.45, 0.0), ol)           # stateczniki
		"slug":
			_ammo_cyl(r, 0.32, 0.32, 4.6, 0.0, _ammo_mat(Color(0.58, 0.6, 0.64), 0.35, 0.4))
			var sm := _ammo_mat(Color(0.55, 0.85, 1.0), 0.4)
			sm.emission_enabled = true
			sm.emission = Color(0.55, 0.85, 1.0)
			sm.emission_energy_multiplier = 1.0
			_ammo_cyl(r, 0.36, 0.36, 0.3, 3.4, sm)
			_ammo_cyl(r, 0.36, 0.36, 0.3, 1.0, sm)
		"bolt":                                                                          # bełt harpunu: leży poziomo, grot w prawo
			r.position = Vector3(0.0, float(r.get_index()) * 0.9, 0.0)        # bełty jeden nad drugim
			var shaft := _ammo_cyl(r, 0.16, 0.16, 6.4, -3.2, _ammo_mat(Color(0.22, 0.2, 0.18), 0.6))
			shaft.rotation.z = -PI * 0.5
			shaft.position = Vector3.ZERO
			var tip := _ammo_cyl(r, 0.42, 0.02, 1.2, 0.0, _ammo_mat(Color(0.62, 0.64, 0.66), 0.35, 0.4))
			tip.rotation.z = -PI * 0.5
			tip.position = Vector3(3.8, 0.0, 0.0)
			_ammo_box(r, Vector3(1.2, 0.8, 0.08), Vector3(-2.7, 0.0, 0.0), _ammo_mat(Color(0.6, 0.15, 0.1), 0.7))    # lotka

func _ammo_mat(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal                                         # bez pełnego metalu: w ciemności bez odbić byłby czarny
	return m

## Walec (albo stożek ścięty) o dnie w y = `y0`.
func _ammo_cyl(parent: Node3D, r_bot: float, r_top: float, h: float, y0: float, m: Material) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.bottom_radius = r_bot
	cm.top_radius = r_top
	cm.height = h
	cm.radial_segments = 16
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = m
	mi.position = Vector3(0.0, y0 + h * 0.5, 0.0)
	mi.layers = LAYER_WORLD
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _ammo_box(parent: Node3D, size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.layers = LAYER_WORLD
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _make_item(sp: ItemsHd.ItemMark) -> void:
	var name := String(sp.get_meta("hd_name", ""))
	var alb: Texture2D = ItemsHd.albedo(name) if _item_scene(name) == null else null      # karta zastępcza tylko dla przedmiotu bez modelu
	var model: Node3D = null
	if name == "cache" and _item_scene("ammo") != null:        # skrzynia z mapy: sterta jej zawartości (amunicja broni drużyny + flara)
		model = Node3D.new()
		model.name = "CachePile"
		var keys := _team_primaries()
		_build_cache_pile(model, keys, float(sp.get_meta("hd_dark", 0.0)) * 0.35)
		_cache_piles[sp.get_instance_id()] = keys
	else:
		model = _item_model(name, float(sp.get_meta("hd_dark", 0.0)) * 0.35)
	if model != null:                                          # prawdziwa bryła zamiast karty
		_world.add_child(model)
		_add_kind_tag(sp, model)
		if name == "stake":                                    # kołek strefy wyjścia: świecąca głowica w kolorze flary (zamiast nakładki 2D)
			var tip := MeshInstance3D.new()
			var ts := SphereMesh.new()
			ts.radius = 0.55
			ts.height = 1.1
			tip.mesh = ts
			var tm := StandardMaterial3D.new()
			tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			var fc := Color(0.55, 0.92, 1.0) if Settings.colorblind_idx != 0 else Color(0.4, 1.0, 0.5)
			tm.albedo_color = Color(fc.r * 1.8, fc.g * 1.8, fc.b * 1.8)
			tip.material_override = tm
			tip.position = Vector3(0.0, 8.4, 0.0)
			tip.layers = LAYER_WORLD
			tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			model.add_child(tip)
		var hid: Array = [sp]
		sp.self_modulate = Color(1, 1, 1, 0)
		var emits := false
		for n in model.find_children("*", "MeshInstance3D", true, false):
			var mm := (n as MeshInstance3D).mesh
			if mm != null and mm.get_surface_count() > 0 and mm.surface_get_material(0) is BaseMaterial3D and (mm.surface_get_material(0) as BaseMaterial3D).emission_enabled:
				emits = true
		for c in sp.get_children():
			# kopia „widoczna w ciemności” oraz nakładka diod / ekranu ze sprite'a: model ma własną emisję w swoich miejscach
			if c is Sprite2D:                                  # żadnych nakładek 2D na modelu (świecenie daje emisja modelu)
				(c as Sprite2D).visible = false
				hid.append(c)
		if name == "handcar":                                  # belka podwozia rysowana w 2D przed graczami zasłaniałaby koła 3D
			var apron := sp.get_parent().get_node_or_null("Apron") as CanvasItem
			if apron != null:
				apron.visible = false
				hid.append(apron)
		var zoff := -1.45 if ITEM_BACK.has(name) else (TRACK_ZC if name.begins_with("handcar") else float(ITEM_Z.get(name, -0.2)))
		if name == "lamp":                                     # klosz i oprawa tuż nad żarówką: z cieniem własnego światła kładłyby wielką czarną plamę na ścianę
			for n in model.find_children("*", "MeshInstance3D", true, false):
				(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if sp.offset == Vector2.ZERO:
			# sprite obracany wokół środka (koło, dźwignia drezyny): model wisi na przegubie, żeby obrót szedł wokół osi. Koło i dźwignia z
			# tools/handcar3d.py mają początek w osi obrotu i skalę gry; inny model obracany wisi w środku swojej bryły.
			var centre := Vector3.ZERO
			if not name.begins_with("handcar"):
				var box := AABB()
				var first := true
				for n in model.find_children("*", "MeshInstance3D", true, false):
					var bb := _local_xf(n as Node3D, model) * (n as MeshInstance3D).get_aabb()
					box = bb if first else box.merge(bb)
					first = false
				centre = box.get_center()
			_world.remove_child(model)
			var pivot := Node3D.new()
			_world.add_child(pivot)
			pivot.add_child(model)
			model.position = Vector3(-centre.x, -centre.y, 0.0)
			var rail := int(sp.get_meta("rail", 0))
			if name == "handcar_wheel" and rail == 1:              # koło dalszej szyny: obrzeże do środka toru, czyli ku kamerze
				model.rotation.y = PI
			if name == "handcar_lever":
				_add_pump_bars(pivot, sp.get_parent())
			_items[sp.get_instance_id()] = [sp, pivot, null, RAIL_Z[rail] if name == "handcar_wheel" else zoff, hid, true, true]
			return
		_items[sp.get_instance_id()] = [sp, model, null, zoff, hid, true, false]
		return
	var m := StandardMaterial3D.new()
	m.albedo_texture = alb
	var ct := ItemsHd.texture(name)
	if ct != null and ct.normal_texture != null:
		m.normal_enabled = true
		m.normal_texture = ct.normal_texture
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.82
	m.metallic_specular = 0.3
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var dark := float(sp.get_meta("hd_dark", 0.0))
	if dark > 0.0:                                             # przedmioty, które w 2D prześwitują w ciemności (granat, mina, flara) — słaba emisja
		m.emission_enabled = true
		m.emission_texture = alb
		m.emission_energy_multiplier = dark * 0.35
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.layers = LAYER_WORLD
	_world.add_child(mi)
	var hidden: Array = [sp]
	sp.self_modulate = Color(1, 1, 1, 0)
	for c in sp.get_children():
		if c is Sprite2D and (c as Sprite2D).texture == alb:      # kopia „widoczna w ciemności” (dark_vis) — zastępuje ją emisja karty
			(c as Sprite2D).visible = false
			hidden.append(c)
	_items[sp.get_instance_id()] = [sp, mi, m, -1.25 if ITEM_BACK.has(name) else -0.12, hidden, false]

# ---------------------------------------------------------------- strefy wydobycia (dig_zone.gd, DESTRUCTION_PLAN.md D5)

var _dig3d := {}                          ## id strefy → {"zone", "mis": [MeshInstance3D na fragment], "ver": PackedInt32Array}
var _dig_mat: Material                     ## ściany i przód stref (dig_ground.gd; bez tekstur — StandardMaterial3D jak grunt mapy)
var _dig_spoil_mat: Material
const DIG_MESH_PER_FRAME := 2             ## siatek fragmentów strefy na klatkę (1,8–3 ms każda od P1: plastry, szum, wagi); wybuch i reset kończą się w następnych klatkach
const DIG_SIGN_PICK := "res://art/char3d/gun_kilof.glb"   ## znak strefy: kilof wbity w skałę przy wejściu (model broni, długość 0,72 m)
const DIG_SIGN_PICK_K := 1.25            ## skala kilofa w znaku: 0,9 m jak prawdziwy (model broni jest mniejszy, bo siedzi w dłoni postaci)

## Skała stref wydobycia: siatka z konturu strefy (przód + ściany wykopu do tyłu bryły), przebudowywana tylko dla fragmentów, których wersja
## się zmieniła (najwyżej DIG_MESH_PER_FRAME na klatkę); za strefą tylna ściana wykopu. Materiał jak grunt mapy (`#`, triplanarny w metrach
## świata — bez szwów z sąsiednimi kaflami), z kolorem wierzchołków: odcień materiału komórki, ściany wykopu ciemnieją w głąb.
func _sync_dig_zones() -> void:
	if _geo_key == "":
		return
	var budget := DIG_MESH_PER_FRAME
	for z in get_tree().get_nodes_in_group("dig_zones"):
		var id: int = z.get_instance_id()
		var st: Dictionary = _dig3d.get(id, {})
		if st.is_empty() or (st["mis"] as Array).is_empty() or not is_instance_valid((st["mis"] as Array)[0]):
			if _dig_mat == null:
				_dig_mat = DigGround.material(false)
				_dig_spoil_mat = DigGround.material(true)
				if _dig_mat == null:
					var sm := (Level3D.make_pbr("terrain", 0.30, Color(0.20, 0.17, 0.14), 0.97, 1.0, 1.0, false, "organic")).duplicate() as StandardMaterial3D
					sm.vertex_color_use_as_albedo = true
					_dig_mat = sm
					_dig_spoil_mat = sm
			var rc: Rect2 = z.rect_px()
			var buried := Wetland3D._roofed(_rows, int(rc.get_center().x / 16.0), int(rc.position.y / 16.0), {})
			var mis: Array = []
			for ci in int(z.chunk_count()):
				var mi := MeshInstance3D.new()
				mi.name = "DigChunk%d" % ci          # czytelna nazwa każdego fragmentu (bez niej Godot nadaje drugiemu i dalszym @MeshInstance3D@…)
				mi.material_override = _dig_mat
				if buried:
					mi.set_instance_shader_parameter("dry", 1.0)
				mi.layers = LAYER_WORLD
				_geo.add_child(mi)
				mis.append(mi)
			if not Rockskin3D.behind_zone(Rect2i(rc.position / 16.0, rc.size / 16.0)):   # przy skale z modeli biegnie ona też za strefą
				var back := MeshInstance3D.new()
				back.name = "DigBack"
				var bm := BoxMesh.new()
				bm.size = Vector3(rc.size.x * PX, rc.size.y * PX, 0.3)
				back.mesh = bm
				# tło wykopu: skała jak ściana tła podziemi (`Shell3D.back_rock`), nie mur — za ogniskiem w kieszeni strefy 1.1 i za czołem
				# strefy przy tunelu była cegła (zrzuty 2026-11-22)
				back.material_override = RockMat3D.rock_back_material()
				back.layers = LAYER_WORLD
				back.position = Level3D.px_to_m(rc.get_center()) + Vector3(0.0, 0.0, -Level3D.DEPTH_BACK + 0.15)
				_geo.add_child(back)
			# strefa przy przekroju (koniec sali podziemi 1.3) sięga przodu przekroju — w jednym planie z podłogą i stropem. Do 1.7.616 cała
			# bryła stała w warstwie świata aż do SHELL_Z: nieodkopana skała 4,5 m przed graczem zasłaniała tunel czarnym prostokątem (latarka
			# świeci zza jej czoła), a ściany przekroju obok wygaszały się przy postaci (uwaga z gry 2026-11-19). Teraz w świecie jak każda
			# strefa (do DEPTH_FRONT), a przedłużenie do przekroju to ta sama siatka w warstwie ścian przekroju (`Front3D.wall_material`:
			# tekstura skały przekroju, wygaszanie na sylwetkach) z osobną bryłą cienia
			var c0 := int(rc.position.x / 16.0)
			var r0 := int(rc.position.y / 16.0)
			var zs := Shell3D.zone_front_z(c0, r0, int(rc.end.x / 16.0) - 1, int(rc.end.y / 16.0) - 1)
			var zf := Level3D.DEPTH_FRONT
			var shell: Array = []
			if zs > zf:
				var occ := Shell3D.zone_shell_occ(c0, r0, int(rc.end.x / 16.0) - 1, int(rc.end.y / 16.0) - 1)
				for ci in mis.size():
					var smi := MeshInstance3D.new()
					smi.name = "DigShell%d" % ci
					smi.material_override = Front3D.wall_material("#")
					smi.layers = Front3D.LAYER_WALL
					smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					smi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
					smi.set_instance_shader_parameter("occ", occ)
					_geo.add_child(smi)
					var ssh := MeshInstance3D.new()
					ssh.name = "DigShellShadow%d" % ci
					ssh.layers = LAYER_WORLD
					ssh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
					ssh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
					_geo.add_child(ssh)
					shell.append([smi, ssh])
			_build_dig_sign(z, zf)
			var ver := PackedInt32Array()
			ver.resize(mis.size())
			ver.fill(-1)
			st = {"zone": z, "mis": mis, "ver": ver, "zf": zf, "shell": shell, "zs": zs}
			_dig3d[id] = st
		var vers: PackedInt32Array = st["ver"]
		if st.has("spoil") and vers != z.chunk_ver:
			_settle_spoil(st, z)
		if st.get("spoil_dirty", false):
			_draw_spoil(st)
		var rebuilt := false
		for ci in vers.size():
			if budget > 0 and vers[ci] != int(z.chunk_ver[ci]):
				budget -= 1
				rebuilt = true
				vers[ci] = int(z.chunk_ver[ci])
				((st["mis"] as Array)[ci] as MeshInstance3D).mesh = z.chunk_mesh(ci, Level3D.PX, float(st.get("zf", Level3D.DEPTH_FRONT)), -Level3D.DEPTH_BACK)
				var sh: Array = st.get("shell", [])
				if ci < sh.size():
					var sm: ArrayMesh = z.chunk_mesh(ci, Level3D.PX, float(st["zs"]), float(st["zf"]))
					((sh[ci] as Array)[0] as MeshInstance3D).mesh = sm
					((sh[ci] as Array)[1] as MeshInstance3D).mesh = sm
		st["ver"] = vers
		if rebuilt:
			_prune_dug_marks(z)                              # ślady na wykopanej skale znikają razem z nią (IMPACT_MARKS_PLAN.md E0)
		_sync_dig_glints(st, z)
		_sync_dig_props(st, z)
	for id in _dig3d.keys():
		var z = (_dig3d[id] as Dictionary)["zone"]
		if not is_instance_valid(z) or (z as Node).is_queued_for_deletion():
			_dig3d.erase(id)

## Stemple w wykopie (kopanie P2d, dig_zone.gd `props`): słup od spągu do stropu za płaszczyzną gry (postać przechodzi przed nim) i kapa
## w głąb tunelu nad głową, jak odrzwia w sztolni — tylko obraz, u każdego peera; zmiana listy (`props_ver`) przebudowuje modele strefy.
const DIG_PROP_Z := -0.9                  ## m: oś słupa w głąb (za postacią, w zasięgu snopu latarki)
const DIG_PROP_CAP := Vector2(-1.8, 0.5)  ## m: kapa od—do w głąb
const DIG_PROP_CAP_H := 0.16              ## m: grubość kapy

func _sync_dig_props(st: Dictionary, z: Node2D) -> void:
	var ver := int(z.props_ver)
	if int(st.get("props_ver", 0)) == ver:
		return
	st["props_ver"] = ver
	for n in st.get("props", []):
		if is_instance_valid(n):
			(n as Node).queue_free()
	var nodes: Array = []
	var wood := _timber_mat(Color(0.62, 0.5, 0.36))
	var wedge_wood := _prop_mat("plank", 0.9, Color(0.62, 0.5, 0.36))
	for pr: Vector3 in z.props:
		var top := Level3D.px_to_m(Vector2(pr.x, pr.y))
		var bot := Level3D.px_to_m(Vector2(pr.x, pr.z))
		var h := maxf(top.y - bot.y - DIG_PROP_CAP_H, 0.3)
		var root := Node3D.new()
		root.name = "DigProp"
		root.position = Vector3(bot.x, bot.y, 0.0)
		var post := MeshInstance3D.new()
		post.mesh = Timber3D.timber_box(Vector3(SUPPORT_W, h, SUPPORT_W))
		post.material_override = wood
		post.position = Vector3(0.0, h * 0.5, DIG_PROP_Z)
		post.rotation = Vector3(0.0, 0.3, 0.02)
		post.layers = LAYER_WORLD
		root.add_child(post)
		var cap := MeshInstance3D.new()
		cap.mesh = Timber3D.timber_box(Vector3(0.3, DIG_PROP_CAP_H, DIG_PROP_CAP.y - DIG_PROP_CAP.x))
		cap.material_override = wood
		cap.position = Vector3(0.0, h + DIG_PROP_CAP_H * 0.5, (DIG_PROP_CAP.x + DIG_PROP_CAP.y) * 0.5)
		cap.layers = LAYER_WORLD
		root.add_child(cap)
		var wedge := MeshInstance3D.new()                            # klin między słupem a kapą — po nim widać, że stempel jest wbity
		var wm := PrismMesh.new()
		wm.size = Vector3(0.24, 0.1, 0.16)
		wedge.mesh = wm
		wedge.material_override = wedge_wood
		wedge.position = Vector3(0.0, h - 0.05, DIG_PROP_Z + 0.16)
		wedge.rotation = Vector3(PI, 0.0, 0.0)
		wedge.layers = LAYER_WORLD
		root.add_child(wedge)
		_geo.add_child(root)
		nodes.append(root)
	st["props"] = nodes

## Urobek (kopanie P1): bryłki wykopanego materiału na dnie wykopu — tylko obraz, u każdego peera z widokiem 3D (bez kolizji i sieci;
## dołączający widzi wykop bez starego urobku). Woła je dig_zone.gd `_hit_rpc`. Zmiana strefy (cios, osypisko, wybuch, wipe) przesuwa
## bryłki na nowe dno albo zabiera zasypane (`_settle_spoil`); najstarsze znikają ponad DIG_SPOIL_MAX.
const DIG_SPOIL_MAX := 160                ## bryłek na strefę
const DIG_SPOIL_SIZE := Vector2(0.28, 0.6)   ## skala bryły z `fracture_rock` (kamień zawału, ok. 0,4 m) — grudy i okruchy 12–25 cm
const DIG_SPOIL_DARK := 0.25             ## urobek ciemniejszy od przodu skały (luźny, w cieniu dna)
const DIG_SPOIL_FALL := 200.0             ## px: najdalej w dół od miejsca ciosu do dna

func dig_spoil(z: Node2D, at: Vector2, out: Vector2, mat: int, n: int) -> void:
	var st: Dictionary = _dig3d.get(z.get_instance_id(), {})
	if st.is_empty():
		return
	var sp: Array = st.get("spoil", [])
	var zf: float = st.get("zf", Level3D.DEPTH_FRONT)
	for k in n:
		var f: Variant = _spoil_floor(z, at + out * randf_range(2.5, 6.0) + Vector2(randf_range(-3.0, 3.0), 0.0))
		if f == null:
			continue
		sp.append({"p": f, "z": zf - 0.1 - pow(randf(), 1.6) * 1.6, "b": Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU)),
			"s": randf_range(DIG_SPOIL_SIZE.x, DIG_SPOIL_SIZE.y), "v": randi() % 3, "c": DigZone.Mats.tint(mat),
			"w": Color(1.0 if mat == DigZone.Mats.code("gravel") else 0.0, 1.0 if mat >= DigZone.Mats.code("rock") else 0.0, 0.0, 0.0)})
	while sp.size() > DIG_SPOIL_MAX:
		sp.pop_front()
	st["spoil"] = sp
	st["spoil_dirty"] = true

## Dno pod punktem `p` (px świata): pierwszy piksel nad skałą strefy; null — punkt w skale albo spadłby poza strefę.
func _spoil_floor(z: Node2D, p: Vector2) -> Variant:
	if z.solid_at_px(p):
		return null
	var rc: Rect2 = z.rect_px().grow(4.0)
	var q := p
	for _i in int(DIG_SPOIL_FALL):
		if z.solid_at_px(q + Vector2(0.0, 1.0)):
			return q
		q.y += 1.0
		if not rc.has_point(q):
			return null
	return null

## Po zmianie strefy: bryłka w skale (zasypana, wipe) znika, bez podparcia spada na nowe dno.
func _settle_spoil(st: Dictionary, z: Node2D) -> void:
	var sp: Array = st["spoil"]
	var keep: Array = []
	for piece in sp:
		var f: Variant = _spoil_floor(z, (piece["p"] as Vector2) - Vector2(0.0, 1.0))
		if f != null:
			piece["p"] = f
			keep.append(piece)
	st["spoil"] = keep
	st["spoil_dirty"] = true

func _draw_spoil(st: Dictionary) -> void:
	st["spoil_dirty"] = false
	var rocks := _fracture_meshes("rubble")
	if rocks.is_empty():
		return
	var mmis: Array = st.get("spoil_mm", [])
	if mmis.is_empty():
		for k in 3:
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "DigSpoil%d" % k
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = rocks[k % rocks.size()]
			mmi.multimesh = mm
			mmi.material_override = _dig_spoil_mat             # te same skany co ściany wykopu (materiał z danych instancji, odcień z koloru)
			mmi.layers = LAYER_WORLD
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_geo.add_child(mmi)
			mmis.append(mmi)
		st["spoil_mm"] = mmis
	var by_v: Array = [[], [], []]
	for piece in st["spoil"]:
		(by_v[int(piece["v"])] as Array).append(piece)
	for k in 3:
		var mm := (mmis[k] as MultiMeshInstance3D).multimesh
		var list: Array = by_v[k]
		mm.instance_count = list.size()
		for i in list.size():
			var piece: Dictionary = list[i]
			var sc: float = piece["s"]
			var pos := Level3D.px_to_m(piece["p"] as Vector2)
			pos.z = piece["z"]
			pos.y += sc * 0.35                                   # bryła leży na dnie, nie w nim
			mm.set_instance_transform(i, Transform3D((piece["b"] as Basis).scaled(Vector3.ONE * sc), pos))
			mm.set_instance_color(i, (piece["c"] as Color).darkened(DIG_SPOIL_DARK))
			mm.set_instance_custom_data(i, piece["w"])

## Pył w powietrzu wykopu (kopanie P2a): bryła mgły wolumetrycznej (`FogVolume`, jak dym — działa przy jakości MEDIUM i HIGH, na LOW
## zostają cząsteczki z `_hit_rpc`) w miejscu ciosu, przez całą głębokość wykopu — tam, gdzie przed nią jest skała, mgły nie widać, więc
## bryła nie wychodzi przed przód strefy. Kolejne ciosy w pobliżu zagęszczają tę samą bryłę (seria = gęstniejąca chmura), a pył opada:
## gęstość maleje wykładniczo (po 20 s zostaje kilka procent), bryła lekko osiada. Najjaśniej w snopie latarki — mgła łapie jej światło.
## Tylko obraz u każdego peera z widokiem 3D (bez sieci, bez wpływu na widoczność AI).
## Kamera świata ma przesunięty frustum, a mgła wolumetryczna Godota liczy się jak dla symetrycznego (bryła symetryczna `fog_sym` tylko
## w pogodzie MGŁA, +1,6 ms): mała bryła pokazywała się metr niżej, a światło latarki liczyło się w złym miejscu (zrzuty 2026-11-14,
## shots_digp2). Dlatego bryła stoi przesunięta o błąd mapowania (`_fog_skew`) — widać ją w miejscu ciosu — i nie rozprasza światła
## (albedo czarne), tylko świeci emisją ze stożków latarek graczy liczonych w shaderze (`DIG_DUST_SHADER`) — widać snop w pyle.
const DIG_DUST_MAX := 4                   ## brył naraz (wszystkie strefy); nowa ponad limit zastępuje najrzadszą
const DIG_DUST_JOIN := 1.6                ## m: cios bliżej środka bryły zagęszcza ją zamiast tworzyć nową
const DIG_DUST_HIT := 0.14                ## gęstość z jednego ciosu kilofem (broń biała × 0,5; materiał × udział pyłu z dig_materials.gd)
const DIG_DUST_CAP := 0.6               ## jak pogoda MGŁA (0,35) i ponad: przy większej pył tylko pochłania latarkę zamiast świecić w snopie
const DIG_DUST_LIGHT := 0.45             ## rozjaśnienie koloru pyłu z dig_materials.gd (tam ciemny pod cząsteczki) — jasny pył rozprasza światło
const DIG_DUST_TAU := 7.0                 ## s: stała zaniku (e^(−20/7) ≈ 6% po 20 s)
const DIG_DUST_SINK := 0.025              ## m/s: osiadanie środka bryły
const DIG_DUST_SIZE := Vector2(3.0, 2.6)  ## m: bryła przy pierwszym ciosie (rośnie do ×1,4 z gęstością)
const DIG_DUST_RISE := 0.5               ## m: środek bryły nad miejscem ciosu
const DIG_DUST_GLOW := 1.2                ## jasność pyłu w snopie latarki (emisja × kolor; mgła sama nie bierze światła — patrz niżej)
const DIG_DUST_CONE := Vector2(0.80, 0.96)   ## cos kąta od osi snopu: od tej wartości pył zaczyna świecić, od tej — w pełni
const DIG_DUST_RANGE := 7.0               ## m: zasięg snopu w pyle
const DIG_DUST_TORCH := Color(1.0, 0.8, 0.55)   ## barwa żarówki latarki (4,5 V, ciepła) — pył w snopie jest ciepły, nie szary
var _dig_dust: Array = []                 ## {"fv": FogVolume, "d": gęstość, "p": Vector3 środek, "z": głębokość}

func dig_dust(z: Node2D, at: Vector2, mat: int, k: float) -> void:
	var st: Dictionary = _dig3d.get(z.get_instance_id(), {})
	if st.is_empty() or _geo == null:
		return
	var key := DigZone.Mats.key_of(mat)
	var dc: Color = DigZone.Mats.MATS[key]["dust"]
	var add := DIG_DUST_HIT * k * clampf(dc.a / 0.16, 0.6, 1.4)
	var zf: float = st.get("zf", Level3D.DEPTH_FRONT)
	var pos := Level3D.px_to_m(at) + Vector3(0.0, DIG_DUST_RISE, 0.0)   # pył wznosi się z czoła na wysokość głowy, tam, gdzie świeci latarka
	pos.z = (zf - Level3D.DEPTH_BACK) * 0.5
	var best := -1
	var best_d := DIG_DUST_JOIN
	for i in _dig_dust.size():
		var d := ((_dig_dust[i]["p"] as Vector3) - pos).length()
		if d < best_d:
			best_d = d
			best = i
	if best < 0:
		if _dig_dust.size() >= DIG_DUST_MAX:
			var thin := 0
			for i in _dig_dust.size():
				if float(_dig_dust[i]["d"]) < float(_dig_dust[thin]["d"]):
					thin = i
			if is_instance_valid(_dig_dust[thin]["fv"]):
				(_dig_dust[thin]["fv"] as Node).queue_free()
			_dig_dust.remove_at(thin)
		var fv := FogVolume.new()
		fv.name = "DigDust"
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		if _dust_shader == null:
			_dust_shader = Shader.new()
			_dust_shader.code = DIG_DUST_SHADER
		var fm := ShaderMaterial.new()
		fm.shader = _dust_shader
		fm.set_shader_parameter("glow", DIG_DUST_GLOW)
		fm.set_shader_parameter("cone", DIG_DUST_CONE)
		fm.set_shader_parameter("range", DIG_DUST_RANGE)
		fv.material = fm
		_geo.add_child(fv)
		_dig_dust.append({"fv": fv, "d": 0.0, "p": pos, "z": zf + Level3D.DEPTH_BACK, "c": Color(dc.r, dc.g, dc.b).lightened(DIG_DUST_LIGHT)})
		best = _dig_dust.size() - 1
	var e: Dictionary = _dig_dust[best]
	var d0 := float(e["d"])
	e["p"] = ((e["p"] as Vector3) * d0 + pos * add) / maxf(d0 + add, 0.001)   # środek idzie w stronę nowych ciosów
	e["d"] = minf(d0 + add, DIG_DUST_CAP)
	e["c"] = (e["c"] as Color).lerp(Color(dc.r, dc.g, dc.b).lightened(DIG_DUST_LIGHT), add / maxf(d0 + add, 0.001))

## Shader pyłu: gęstość z kształtu bryły (SDF, miękka krawędź), światło tylko z emisji — stożki snopów latarek graczy (do 4) liczone
## w punkcie, który ten woksel naprawdę pokazuje (pozycja mgły − skew · głębokość, patrz `_fog_skew`). Albedo czarne: oświetlenie mgły
## przez Godota liczyłoby się w złym miejscu.
const DIG_DUST_SHADER := """
shader_type fog;
uniform vec3 col = vec3(0.6);
uniform float dens = 0.0;
uniform float glow = 1.0;
uniform float skew = 0.0;
uniform float cam_z = 0.0;
uniform vec2 cone = vec2(0.8, 0.96);
uniform float range = 7.0;
uniform int tn = 0;
uniform vec4 tpos[4];
uniform vec4 tdir[4];

void fog() {
	vec3 p = WORLD_POSITION;
	p.y -= skew * (cam_z - p.z);
	float edge = clamp(-SDF / 0.45, 0.0, 1.0);
	DENSITY = dens * edge * edge;
	float lit = 0.0;
	for (int i = 0; i < tn; i++) {
		vec3 to = p - tpos[i].xyz;
		float d = length(to);
		float c = smoothstep(cone.x, cone.y, dot(to / max(d, 0.001), tdir[i].xyz));
		float near_k = 1.0 - smoothstep(0.15, 0.6, d);            // tuż przy szkle latarki pył świeci w każdą stronę
		float fall = clamp(1.0 - d / range, 0.0, 1.0);
		lit += tpos[i].w * max(c, near_k * 0.5) * fall * fall;
	}
	ALBEDO = vec3(0.0);
	EMISSION = col * glow * min(lit, 1.5);
}
"""
static var _dust_shader: Shader

## Latarki graczy na tę klatkę: [pozycje (xyz, w = siła × bateria), kierunki], najwyżej 4.
func _dust_torches() -> Array:
	var pos: Array = []
	var dir: Array = []
	for pl in get_tree().get_nodes_in_group("players"):
		if pos.size() >= 4 or not (pl is Node2D) or not bool(pl.get("flashlight")) or bool(pl.get("dead")):
			continue
		var o := Level3D.px_to_m((pl as Node2D).global_position + Vector2(0.0, -14.0))
		var aim: Vector2 = pl.get("aim_dir")
		pos.append(Vector4(o.x, o.y, 0.0, float(pl.get("beam_mult"))))   # słabnąca bateria — słabszy snop
		var ax := Vector3(aim.x, -aim.y, 0.0).normalized()
		dir.append(Vector4(ax.x, ax.y, ax.z, 0.0))
	while pos.size() < 4:
		pos.append(Vector4.ZERO)
		dir.append(Vector4.ZERO)
	return [pos, dir]

func _tick_dig_dust(delta: float) -> void:
	if _dig_dust.is_empty():
		return
	var fall := exp(-delta / DIG_DUST_TAU)
	var tor := _dust_torches()
	var tn := 0
	for v in tor[0]:
		if (v as Vector4).w > 0.0:
			tn += 1
	for i in range(_dig_dust.size() - 1, -1, -1):
		var e: Dictionary = _dig_dust[i]
		# bryła mgły bywa zwolniona razem z mapą (zmiana mapy, wipe) — sprawdzić przed rzutowaniem, bo `as` na zwolnionym obiekcie to błąd co klatkę
		if not is_instance_valid(e["fv"]):
			_dig_dust.remove_at(i)
			continue
		var fv := e["fv"] as FogVolume
		var d := float(e["d"]) * fall
		if d < 0.02:
			fv.queue_free()
			_dig_dust.remove_at(i)
			continue
		e["d"] = d
		e["p"] = (e["p"] as Vector3) + Vector3(0.0, -DIG_DUST_SINK * delta, 0.0)
		var g := 1.0 + 0.4 * d / DIG_DUST_CAP
		var p: Vector3 = e["p"]
		fv.position = p + Vector3(0.0, _fog_skew * (_fog_cam_z - p.z), 0.0)
		fv.size = Vector3(DIG_DUST_SIZE.x * g, DIG_DUST_SIZE.y * g, float(e["z"]))
		var fm := fv.material as ShaderMaterial
		var c: Color = e["c"]
		fm.set_shader_parameter("col", Vector3(c.r * DIG_DUST_TORCH.r, c.g * DIG_DUST_TORCH.g, c.b * DIG_DUST_TORCH.b))
		fm.set_shader_parameter("dens", d)
		fm.set_shader_parameter("skew", _fog_skew)
		fm.set_shader_parameter("cam_z", _fog_cam_z)
		fm.set_shader_parameter("tn", tn)
		fm.set_shader_parameter("tpos", tor[0])
		fm.set_shader_parameter("tdir", tor[1])

## Kapanie ze stropu wykopu w skale (kopanie P2c): kilka stałych miejsc przy lokalnym graczu kapie każde w swoim rytmie — jak w sztolni,
## gdzie to samo miejsce kapie co parę sekund. Kropla nabrzmiewa pod stropem, spada z przyspieszeniem i pluska o dno (`drip_1`–`3`,
## szyna tła). Sam obraz i dźwięk, u każdego peera osobno (bez sieci); miejsca wybiera dig_zone.gd `drip_spot` (strop w skale lub żyle).
## Kropla bez emisji: w ciemności jej nie widać, w snopie latarki błyszczy.
const DIG_DRIP_SPOTS := 3                 ## miejsc kapania naraz
const DIG_DRIP_NEAR := 120.0              ## px: szukamy miejsc w tym promieniu od gracza (ok. 10 m)
const DIG_DRIP_FAR := 200.0               ## px: dalsze miejsce gaśnie
const DIG_DRIP_GAP := 16.0                ## px: najmniejszy odstęp miejsc
const DIG_DRIP_PERIOD := Vector2(1.6, 4.5)   ## s: rytm miejsca (każda kropla ±20%)
const DIG_DRIP_GROW := 0.6                ## s: kropla nabrzmiewa pod stropem
const DIG_DRIP_LIFE := Vector2(25.0, 50.0)   ## s: po tym czasie miejsce wysycha, losujemy nowe
const DIG_DRIP_R := 0.016                 ## m: promień kropli (nieco większa od prawdziwej — w kadrze 1–2 px błysku w snopie)
const DIG_DRIP_G := 9.8                   ## m/s²
const DIG_DRIP_Z := Vector2(-0.45, 0.35)   ## m: głębokość miejsca kapania — blisko płaszczyzny gry, gdzie świeci snop latarki
const DIG_DRIP_DB := -8.0

var _drips: Array = []                    ## {"zone", "top": Vector2, "bot": Vector2 (px), "pos": Vector3 strop (m), "floor": float m, "per", "t", "life", "y", "v", "mi"}
var _drip_rng := RandomNumberGenerator.new()
var _drip_mesh: SphereMesh
var _drip_mat: StandardMaterial3D
var _drip_seek := 0.0
var drip_splashes := 0                    ## licznik kropli, które doleciały do dna (test `--digtest` w oknie)

func _tick_dig_drips(delta: float) -> void:
	var lp: Node2D = null
	for p in get_tree().get_nodes_in_group("players"):
		if is_instance_valid(p) and p.get("is_bot") == false and (p as Node).is_multiplayer_authority() and not bool(p.get("dead")):
			lp = p
			break
	var at := lp.global_position if lp != null else Vector2.INF
	for i in range(_drips.size() - 1, -1, -1):
		var e: Dictionary = _drips[i]
		var z = e["zone"]
		var top: Vector2 = e["top"]
		e["life"] = float(e["life"]) - delta
		# kropla zwolniona razem z siatką mapy przy żywej strefie: bez tego `_drip_step` rzutował zwolniony obiekt (log gry 2026-11-22, 52×)
		var gone: bool = lp == null or not is_instance_valid(e["mi"]) or not is_instance_valid(z) or (z as Node).is_queued_for_deletion() or top.distance_to(at) > DIG_DRIP_FAR 				or not z.solid_at_px(top - Vector2(0.0, 3.0)) or z.solid_at_px(top + Vector2(0.0, 3.0))
		if gone or (float(e["life"]) <= 0.0 and float(e["y"]) < 0.0):
			if is_instance_valid(e["mi"]):
				(e["mi"] as Node).queue_free()
			_drips.remove_at(i)
			continue
		_drip_step(e, delta)
	if lp == null or _geo == null or _drips.size() >= DIG_DRIP_SPOTS:
		return
	_drip_seek -= delta
	if _drip_seek > 0.0:
		return
	_drip_seek = 0.5
	for z in get_tree().get_nodes_in_group("dig_zones"):
		if not (z.rect_px() as Rect2).grow(DIG_DRIP_NEAR).has_point(at):
			continue
		var sp: Array = z.drip_spot(_drip_rng, at, DIG_DRIP_NEAR)
		if sp.is_empty():
			continue
		var ok := true
		for e in _drips:
			ok = ok and ((e["top"] as Vector2).distance_to(sp[0]) > DIG_DRIP_GAP)
		if ok:
			_add_drip(z, sp[0], sp[1])
			return

func _add_drip(z: Node2D, top: Vector2, bot: Vector2) -> void:
	if _drip_mesh == null:
		_drip_mesh = SphereMesh.new()
		_drip_mesh.radius = DIG_DRIP_R
		_drip_mesh.height = DIG_DRIP_R * 2.0
		_drip_mesh.radial_segments = 8
		_drip_mesh.rings = 4
		_drip_mat = StandardMaterial3D.new()
		_drip_mat.albedo_color = Color(0.32, 0.36, 0.38)
		_drip_mat.roughness = 0.04
		_drip_mat.metallic_specular = 1.0
	var mi := MeshInstance3D.new()
	mi.name = "DigDrip"
	mi.mesh = _drip_mesh
	mi.material_override = _drip_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = LAYER_WORLD
	mi.visible = false
	_geo.add_child(mi)
	var pos := Level3D.px_to_m(top)
	pos.z = _drip_rng.randf_range(DIG_DRIP_Z.x, DIG_DRIP_Z.y)
	var per := _drip_rng.randf_range(DIG_DRIP_PERIOD.x, DIG_DRIP_PERIOD.y)
	_drips.append({"zone": z, "top": top, "bot": bot, "pos": pos, "floor": Level3D.px_to_m(bot).y, "per": per,
		"t": _drip_rng.randf_range(0.2, 1.0) * per, "life": _drip_rng.randf_range(DIG_DRIP_LIFE.x, DIG_DRIP_LIFE.y), "y": -1.0, "v": 0.0, "mi": mi})

## Jedna klatka miejsca kapania: czekanie → nabrzmiewanie (kropla rośnie pod stropem) → spadek → plusk i dźwięk.
func _drip_step(e: Dictionary, delta: float) -> void:
	var mi := e["mi"] as MeshInstance3D
	var pos: Vector3 = e["pos"]
	if float(e["y"]) >= 0.0:                                   # spada: y — ile metrów już przeleciała
		e["v"] = float(e["v"]) + DIG_DRIP_G * delta
		e["y"] = float(e["y"]) + float(e["v"]) * delta
		var yy := pos.y - DIG_DRIP_R - float(e["y"])
		if yy <= float(e["floor"]) + DIG_DRIP_R:
			mi.visible = false
			e["y"] = -1.0
			e["t"] = float(e["per"]) * _drip_rng.randf_range(0.8, 1.2)
			drip_splashes += 1
			Audio.play_variant_at("drip", 3, e["bot"], Audio.BUS_AMB, DIG_DRIP_DB, 1.0, 0.08)
			return
		mi.position = Vector3(pos.x, yy, pos.z)
		mi.scale = Vector3(0.8, 1.0 + minf(float(e["v"]) * 0.25, 0.9), 0.8)   # w locie wydłużona
		return
	if float(e["life"]) <= 0.0:
		mi.visible = false                                     # miejsce wysycha: ostatnia kropla już spadła
		return
	e["t"] = float(e["t"]) - delta
	var t := float(e["t"])
	if t > DIG_DRIP_GROW:
		mi.visible = false
		return
	var g := clampf(1.0 - t / DIG_DRIP_GROW, 0.05, 1.0)
	mi.visible = true
	mi.scale = Vector3(g, g * 1.15, g)
	mi.position = Vector3(pos.x, pos.y - DIG_DRIP_R * g, pos.z)
	if t <= 0.0:
		e["y"] = 0.0
		e["v"] = 0.0

## Znak strefy wydobycia przy jej wejściu (dig_zone.gd `entrance`, po pytaniu z 2026-11-06 „czy sygnalizujemy możliwość kopania”):
## od 1.7.666 kilof jako duch narzędzia z drzwi (door_hint3d.gd „dig”: po podejściu rąbie czoło), do 1.7.665 kilof wbity obuchem w czoło na wysokości piersi przy przedniej krawędzi (łapie snop latarki; niżej i głębiej zasłania go gracz i cień;
## położenie z modelu — dig_entrance3d.gd `pick_xf`, DIG_ENTRANCE_PLAN.md E3), osypisko urobku z bryłami w materiale strefy (E2) i odrzwia
## na końcu obudowy — w świetle latarki widać, że ktoś tu kopał. Wejście od góry (bez czoła): kilof wbity w grunt i dwa odłamki.
## Bez własnego światła: strefy celowo leżą w ciemności, metal kilofa łapie snop jak każda bryła. Zawał (G5) ma znak przy każdym czole
## (dig_zone.gd `entrances`): do zasypanego chodnika podchodzi się z obu stron.
func _build_dig_sign(z: Node2D, zf: float) -> void:
	var ents: Array = z.entrances()
	for i in ents.size():
		_build_dig_sign_at(z, zf, ents[i], "DigSign" if i == 0 else "DigSign%d" % (i + 1))

func _build_dig_sign_at(z: Node2D, zf: float, e: Dictionary, root_name: String) -> void:
	var dir := int(e["dir"])
	var root := Node3D.new()
	root.name = root_name
	_geo.add_child(root)
	var at := Level3D.px_to_m(Vector2(float(e["wall_x"]), float(e["floor_y"])))
	var out := float(-dir) if dir != 0 else 1.0                 # od skały w stronę wejścia
	var bulge := func(y_up: float, zz: float) -> float:        # garb czoła strefy (DIG_ENTRANCE_PLAN.md E1) w tym miejscu: rekwizyt przy czole, nie w nim
		if dir == 0:
			return 0.0
		return float(z.face_bulge(Vector2(float(e["wall_x"]), float(e["floor_y"]) - y_up / PX), zz, PX, zf, -Level3D.DEPTH_BACK))
	var pick_ps := load(DIG_SIGN_PICK) as PackedScene if ResourceLoader.exists(DIG_SIGN_PICK) else null
	if pick_ps != null:
		var pick := pick_ps.instantiate() as Node3D
		var pp: Dictionary = DigEntrance3D.pick_parts(pick)
		if dir != 0 and not pp.is_empty():
			pick.transform = DigEntrance3D.pick_xf(z, PX, bulge, pp, DIG_SIGN_PICK_K, e)   # obuch wbity w czoło, trzonek w dół i od ściany (E3)
		elif dir != 0:
			pick.transform = Transform3D(Basis(Vector3.UP, PI if dir < 0 else 0.0) * Basis(Vector3.BACK, 0.45).scaled(Vector3.ONE * DIG_SIGN_PICK_K),
				at + Vector3(-float(dir) * (0.55 + float(bulge.call(1.0, 0.75))), 1.0, 0.75))   # model bez siatki głowicy: oparty przy czole
		else:
			pick.transform = Transform3D(Basis(Vector3.BACK, -1.15).scaled(Vector3.ONE * DIG_SIGN_PICK_K), at + Vector3(0.0, 0.42, -0.35))   # skała pod stopami: wbity w grunt
		if pp.is_empty():
			root.add_child(pick)                                  # model bez siatki głowicy: bez osi zamachu — zostaje statyczny
		else:
			# od 1.7.666 kilof znaku to duch narzędzia jak przy drzwiach (door_hint3d.gd, DESTRUCTION_CONTENT_PLAN.md W0): rąbie czoło
			# po podejściu, 3 pętle; gaśnie, gdy w strefie ktoś kopał, i wraca po resecie strefy
			var hint := Building3D.DoorHint3D.new()
			hint.name = "DigHint"
			hint.mat = "dig"
			hint.side = out
			hint.tool = pick
			hint.rest = pick.transform
			hint.tip = pick.transform * (pp["tip"] as Vector3)
			hint.hand = pick.transform * (pp["end"] as Vector3)
			# strefa po identyfikatorze, nie w przechwyceniu: przy zmianie mapy strefa znika przed znakiem, a wywołanie lambdy z przechwyconym
			# zwolnionym obiektem sypało „Lambda capture at index 0 was freed” (2 razy przy każdym wejściu do kryjówki po misji)
			var zid := z.get_instance_id()
			hint.done = func() -> bool:
				var zone := instance_from_id(zid)
				return zone != null and int(zone.get("digs")) > 0
			hint.add_child(pick)
			root.add_child(hint)
			_warm_destruction("hint")                              # wspólny shader ducha pod planszą (1.1 nie ma drzwi)
	_build_dig_entrance(root, z, zf, bulge, e)
	var parts: Array = [] if dir != 0 else [["rock_b", 0.25, 1.1, 0.25, 1.3], ["rock_c", 0.18, 0.8, -0.2, 2.4]]   # przy czole: osypisko i bryły w materiale strefy (E2, E3)
	for q in parts:
		var ps := _item_scene(String(q[0]))
		if ps == null:
			continue
		var n := ps.instantiate() as Node3D
		var k := PX * float(q[1])
		n.transform = Transform3D(Basis(Vector3.UP, float(q[4])).scaled(Vector3(k, k, k)), at + Vector3(out * (float(q[2]) + float(bulge.call(0.0, float(q[3])))), 0.0, float(q[3])))
		root.add_child(n)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = LAYER_WORLD

## Osypisko i odrzwia przy wejściu strefy (DIG_ENTRANCE_PLAN.md E2, dig_entrance3d.gd): stożek urobku u stopy czoła w materiale strefy
## (siatka jak ściany wykopu, bryłki jak urobek z kopania) i — gdzie korytarz ma obudowę (1.2) — rama stojaka ze stropnicą na jej końcu.
## Tylko obraz, bez kolizji; dzieci znaku strefy (`DigSign`).
func _build_dig_entrance(root: Node3D, z: Node2D, zf: float, bulge: Callable, e: Dictionary) -> void:
	var t: Dictionary = DigEntrance3D.talus(z, PX, zf, -Level3D.DEPTH_BACK, bulge, e)
	if not t.is_empty():
		var mi := MeshInstance3D.new()
		mi.name = "DigTalus"
		mi.mesh = t["mesh"]
		mi.material_override = _dig_mat
		root.add_child(mi)
		var rocks := _fracture_meshes("rubble")
		if not rocks.is_empty():
			var by_v: Array = [[], [], []]
			for piece in t["rocks"]:
				(by_v[int(piece["v"])] as Array).append(piece)
			for k in 3:
				var list: Array = by_v[k]
				if list.is_empty():
					continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.use_custom_data = true
				mm.mesh = rocks[k % rocks.size()]
				mm.instance_count = list.size()
				for i in list.size():
					mm.set_instance_transform(i, list[i]["t"])
					mm.set_instance_color(i, list[i]["c"])
					mm.set_instance_custom_data(i, list[i]["w"])
				var mmi := MultiMeshInstance3D.new()
				mmi.name = "DigTalusRocks%d" % k
				mmi.multimesh = mm
				mmi.material_override = _dig_spoil_mat
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mmi.layers = LAYER_WORLD
				root.add_child(mmi)
	var beams := DigEntrance3D.frame(z, PX, -Level3D.DEPTH_BACK, bulge, func(c: int, r: int) -> bool: return Shell3D.back_wall_at(_rows, c, r), e)
	if beams.is_empty():
		return
	var wood := _timber_mat(Color(0.62, 0.5, 0.36))          # to samo drewno co stemple wykopu (`_sync_dig_props`)
	var wedge_wood := _prop_mat("plank", 0.9, Color(0.62, 0.5, 0.36))
	for bi in beams.size():
		var b: Dictionary = beams[bi]
		var bm := MeshInstance3D.new()
		bm.name = "DigFrame%d" % bi
		if b.get("wedge", false):
			var pm := PrismMesh.new()
			pm.size = b["size"]
			bm.mesh = pm
			bm.material_override = wedge_wood
		else:
			bm.mesh = Timber3D.timber_box(b["size"])
			bm.material_override = wood
		bm.position = b["pos"]
		bm.rotation = b["rot"]
		root.add_child(bm)

## Znajdźka odkopana do połowy (kopanie P2b; do 1.7.561 gwiazdka z trzech świecących kwadratów): model przedmiotu tego rodzaju
## (pickup.gd `_hd_name`: złom, skrzynka amunicji, zaopatrzenie, bateria; część — zestaw do czyszczenia) wystaje ze ściany wykopu
## w stronę powietrza, przechylony z ziarna znajdźki. Bez własnego światła i emisji: w ciemności go nie widać, w snopie latarki metal
## i farba łapią światło jak każda bryła — ta sama podpowiedź co dawny błysk, tylko widać, co tam leży. Model wczytuje się w tle
## (`_item_ready`), znika, gdy znajdźka wypadnie (przedmiot ma już swój model) albo wróci w ziemię (wipe, osypisko).
const DIG_FIND_MODEL := {"scrap": "scrap_pile", "small": "scrap_pile", "ammo": "ammo", "supply": "supply", "battery": "battery", "part": "cleankit",
	"main": "cache", "geode": "rock_c", "tape": "tape"}     ## main — główna znajdźka (skrzynka), geode — bryła z żyły (DIG_LOOT_PLAN.md K1), tape — kaseta (K4)
const DIG_FIND_M := 0.36                  ## m: najdłuższy bok modelu znajdźki w ścianie
const DIG_FIND_OUT := 0.95                ## środek modelu między znajdźką (0) a ścianą wykopu (1): na ścianie — połowa wystaje do wykopu
const DIG_FIND_Z := 0.15                  ## m: głębokość modelu (płaszczyzna gry, wnętrze wykopu widać na całą głębokość)
const DIG_TRACE_IN := 0.3               ## px: ślad (K2) — środek modelu tyle od pustego narożnika w głąb skały (kontur leży przy nim), wystaje róg
const DIG_TRACE_SCALE := 1.0             ## ślad: model w pełnej skali (przy 0,8 ginął w ścianie, zrzut 2026-11-17)
const DIG_CHIP_COLOR := Color(0.78, 0.7, 0.56)   ## świeżo odłupana skała (ślad, szczelina)
## Okruchy wokół śladu: [rozmiar m, pozycja m, obrót] (x — w stronę powietrza, y — wzdłuż czoła, z — w głąb sceny).
const DIG_TRACE_CHIPS := [[Vector3(0.08, 0.09, 0.1), Vector3(0.03, 0.24, 0.05), Vector3(0.4, 0.3, 0.2)],
	[Vector3(0.07, 0.08, 0.08), Vector3(0.03, -0.23, 0.12), Vector3(-0.3, 0.2, 0.5)],
	[Vector3(0.06, 0.07, 0.07), Vector3(0.04, 0.12, 0.34), Vector3(0.2, -0.4, 0.1)],
	[Vector3(0.07, 0.06, 0.09), Vector3(0.03, -0.1, -0.2), Vector3(0.1, 0.5, -0.3)],
	[Vector3(0.05, 0.06, 0.06), Vector3(0.05, 0.2, -0.16), Vector3(-0.5, 0.1, 0.3)]]

func _sync_dig_glints(st: Dictionary, z: Node2D) -> void:
	var finds: Array = z.finds
	if not st.has("glint"):
		var gl: Array = []
		for _k in finds.size():
			gl.append([null, ""])
		st["glint"] = gl
	var gl: Array = st["glint"]
	for k in mini(gl.size(), finds.size()):
		var f: Dictionary = finds[k]
		var e: Array = gl[k]
		var show := false
		var face := Vector2.INF
		var trace := false
		if int(f["state"]) == DigZone.Find.NEAR:
			face = z.find_face(f)
			show = face != Vector2.INF
		elif int(f["state"]) == DigZone.Find.BURIED:              # K2: ślad — róg znajdźki wystaje ze ściany wykopu do 2 kafli od niej
			face = z.find_trace(f)
			show = face != Vector2.INF
			trace = show
		var nm := String(DIG_FIND_MODEL.get(String(f["kind"]), "scrap_pile"))
		if show and (e[0] == null or String(e[1]) != nm) and _item_ready(nm):
			if e[0] != null and is_instance_valid(e[0]):
				(e[0] as Node).queue_free()
			e[0] = _dig_find_model(nm, k)
			e[1] = nm
		var m = e[0]
		if m == null or not is_instance_valid(m):
			continue
		(m as Node3D).visible = show
		if show:
			var at: Vector2 = (f["pos"] as Vector2).lerp(face, DIG_FIND_OUT)
			if trace:                                                # środek tuż za ścianą: widać tylko wystający róg
				at = face + ((f["pos"] as Vector2) - face).normalized() * DIG_TRACE_IN
			(m as Node3D).position = Level3D.px_to_m(at) + Vector3(0.0, 0.0, DIG_FIND_Z)
			(m as Node3D).scale = Vector3.ONE * (DIG_TRACE_SCALE if trace else 1.0)
		# ślad: wokół rogu jasne, świeżo odłupane okruchy (jak przy szczelinie) — w snopie latarki widać, że w ścianie coś siedzi
		if e.size() < 3:
			e.append(null)
		if trace and (e[2] == null or not is_instance_valid(e[2])):
			e[2] = _make_dig_chips(DIG_TRACE_CHIPS, k)
		if e[2] != null and is_instance_valid(e[2]):
			var ch := e[2] as Node3D
			ch.visible = trace
			if trace:
				var out := (face - (f["pos"] as Vector2)).normalized()
				ch.position = Level3D.px_to_m(face) + Vector3(0.0, 0.0, DIG_FIND_Z)
				ch.rotation = Vector3(0.0, 0.0, atan2(-out.y, out.x))
	_sync_dig_crack(st, z)

## Jasne okruchy świeżo odłupanej skały na ścianie wykopu (ślad znajdźki, szczelina): `parts` — [rozmiar, pozycja, obrót] w układzie
## x — w stronę powietrza, y — wzdłuż czoła, z — w głąb sceny; `k` przechyla zestaw z ziarna. Bez emisji, bez cienia.
func _make_dig_chips(parts: Array, k: int) -> Node3D:
	var root := Node3D.new()
	root.name = "DigChips"
	var pale := StandardMaterial3D.new()
	pale.albedo_color = DIG_CHIP_COLOR
	pale.roughness = 0.8
	var rng := RandomNumberGenerator.new()
	rng.seed = 5113 + k * 17
	for pt in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = (pt[0] as Vector3) * rng.randf_range(0.8, 1.2)
		mi.mesh = bm
		mi.position = pt[1]
		mi.rotation = (pt[2] as Vector3) + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))
		mi.material_override = pale
		mi.layers = LAYER_WORLD
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	_geo.add_child(root)
	return root

## K2: szczelina na czole wykopu (dig_zone.gd `crack_px`) — ciemna szpara z jasnymi, świeżo odłupanymi okruchami po bokach, wbita w ścianę
## w stronę powietrza. Bez emisji: w ciemności jej nie widać, w snopie latarki jasne okruchy łapią światło (kopanie bez latarki jest wolniejsze).
func _sync_dig_crack(st: Dictionary, z: Node2D) -> void:
	var cp: Vector2 = z.crack_px()
	var node = st.get("crack")
	if cp == Vector2.INF:
		if node != null and is_instance_valid(node):
			(node as Node3D).visible = false
		return
	if node == null or not is_instance_valid(node):
		node = _make_dig_crack()
		st["crack"] = node
	var out: Vector2 = z.crack_out()
	var n3 := node as Node3D
	n3.visible = true
	n3.position = Level3D.px_to_m(cp + out * 2.5) + Vector3(0.0, 0.0, DIG_FIND_Z)
	n3.rotation = Vector3(0.0, 0.0, atan2(-out.y, out.x) if out != Vector2.ZERO else 0.0)

func _make_dig_crack() -> Node3D:
	var root := Node3D.new()
	root.name = "DigCrack"
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.04, 0.035)
	dark.roughness = 1.0
	var pale := StandardMaterial3D.new()
	pale.albedo_color = DIG_CHIP_COLOR
	pale.roughness = 0.8
	# lokalnie: x — w stronę powietrza, y — wzdłuż czoła, z — w głąb sceny
	var parts := [[Vector3(0.12, 0.42, 0.7), Vector3(0.0, 0.0, 0.1), Vector3(0.0, 0.0, 0.25), dark],
		[Vector3(0.12, 0.2, 0.5), Vector3(0.0, 0.2, 0.05), Vector3(0.0, 0.0, -0.6), dark],
		[Vector3(0.09, 0.09, 0.12), Vector3(0.07, 0.17, 0.32), Vector3(0.4, 0.3, 0.2), pale],
		[Vector3(0.08, 0.1, 0.09), Vector3(0.07, -0.19, 0.2), Vector3(-0.3, 0.2, 0.5), pale],
		[Vector3(0.07, 0.07, 0.08), Vector3(0.07, 0.05, 0.4), Vector3(0.2, -0.4, 0.1), pale]]
	for pt in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = pt[0]
		mi.mesh = bm
		mi.position = pt[1]
		mi.rotation = pt[2]
		mi.material_override = pt[3]
		mi.layers = LAYER_WORLD
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	_geo.add_child(root)
	return root

## Model znajdźki `nm` przeskalowany do DIG_FIND_M (najdłuższy bok) i przechylony z ziarna `k`; środek bryły w początku węzła.
func _dig_find_model(nm: String, k: int) -> Node3D:
	var root := Node3D.new()
	root.name = "DigFind"
	var m := _item_model(nm)
	if m == null:
		var mi := MeshInstance3D.new()                          # bez pliku modelu: blaszana puszka zastępcza
		var bm := BoxMesh.new()
		bm.size = Vector3(1.0, 0.6, 0.5)
		mi.mesh = bm
		mi.material_override = _hp_mat(Color(0.32, 0.3, 0.26), 0.55, 0.6)
		mi.layers = LAYER_WORLD
		m = mi
	root.add_child(m)
	var box := AABB()
	var first := true
	for n in m.find_children("*", "MeshInstance3D", true, false) + ([m] if m is MeshInstance3D else []):
		var mi2 := n as MeshInstance3D
		if mi2.mesh == null:
			continue
		var xf := _local_xf(mi2, m)                       # m ma jeszcze transformację jednostkową (skala niżej)
		var b := xf * mi2.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var longest := maxf(box.size.x, maxf(box.size.y, box.size.z))
	var sc := DIG_FIND_M / maxf(longest, 0.001)
	m.scale = Vector3.ONE * sc
	m.position = -box.get_center() * sc
	var rng := RandomNumberGenerator.new()
	rng.seed = 8711 + k * 31
	root.rotation = Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-PI, PI), rng.randf_range(-0.6, 0.6))
	if nm == "tape":                                              # K4b: kaseta płaska — etykietą do kamery (bokiem była kreską, zrzut 2026-11-18)
		root.rotation = Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.5, 0.5))
	_geo.add_child(root)
	return root

# ---------------------------------------------------------------- obiekty fizyczne (skrzynie, beczki)

## Skrzynie i beczki (`prop.gd`, grupa „props”) jako bryły 3D: rzucają cień, łapią światło flary i latarki, obracają się jak ciało 2D.
## Wersja 2D zostaje (fizyka, trafienia), tylko jest przezroczysta.
func _sync_props(delta: float) -> void:
	for n in get_tree().get_nodes_in_group("props"):
		if n is Node2D and not n.is_queued_for_deletion() and not _props.has(n.get_instance_id()):
			var kind := String(n.get("kind"))
			var px: Node3D = _item_model(kind)                 # bryła z potoku przedmiotów (ta sama co sprite 2D); bez pliku — bryła zastępcza
			if px != null:
				px.scale = Vector3(PX, PX, PX)
			else:
				px = _make_barrel() if kind == "barrel" else _make_crate()
			for part in [px] + px.find_children("*", "MeshInstance3D", true, false):      # luźna skrzynia i beczka mokną pod niebem jak reszta rekwizytów
				if part is MeshInstance3D:
					Level3D.wet_prop(part as MeshInstance3D, (part as MeshInstance3D).mesh)
			_world.add_child(px)
			(n as CanvasItem).modulate = Color(1, 1, 1, 0)
			_props[n.get_instance_id()] = [n, px, true, Vector3.ZERO, [], px.scale]
			if kind == "crate":
				_warm_destruction("planks")                     # drzazgi rozbitej skrzyni (prop.gd `shatter`) bez przycięcia
			elif kind == "barrel":
				_warm_destruction("wreck")                      # osmalenie wraku beczki bez przycięcia
	for id in _props.keys():
		var pr: Array = _props[id]
		var src = pr[0]
		var px: Node3D = pr[1]
		if not is_instance_valid(src) or (src as Node).is_queued_for_deletion():
			if is_instance_valid(px):
				px.queue_free()
			_props.erase(id)
			_crate_holds.erase(id)
			continue
		var s2 := src as Node2D
		if s2.visible != bool(pr[2]):
			pr[2] = s2.visible
			if s2.visible:
				_clear_rubble_near(float(pr[3].x), 4.0)          # skrzynia wraca (wipe, punkt kontrolny — wracają wszystkie naraz): jej drzazgi znikają
			else:
				pr[3] = px.position                               # rozbita albo wybuchła: tu leżą jej drzazgi
		var wr := bool(s2.get("wreck"))
		if wr != bool(px.get_meta("wreck", false)):
			_set_wreck(pr, wr)
		px.visible = s2.visible or wr
		px.position = Level3D.px_to_m(s2.global_position) + Vector3(0.0, 0.0, PROP_Z)      # na drodze gracza: przeszkoda, przez którą się skacze i na której się stoi
		px.rotation = Vector3(0.0, float(px.get_meta("yaw", 0.0)), -s2.global_rotation + float(px.get_meta("tilt", 0.0)))
		_crate_hold(id, px, s2, delta)

## Skrzynia w dłoniach Wołka (W5, etap 4 — raport Wolek-AAA L5). Chwyt (`_crate_grips`, zapowiedź rzutu): od klatki chwytu klipu `throw` (CRATE_LIFT)
## bryła idzie za środkiem dłoni (spód 7 px pod nim), w głąb wolniej (CRATE_LIFT_Z). Po końcu chwytu: rzut (`attack_action` „throw” tego Wołka albo
## skrzynia 2D już ruszyła) — bryła czeka w punkcie wyrzutu, aż obraz lotu (u klienta z bufora stanów, z opóźnieniem) dojdzie do dłoni, i wygasza
## różnicę (CRATE_BLEND); bez rzutu przez CRATE_WAIT s (zachwianie, śmierć) — idzie jeszcze za dłońmi, potem opada na miejsce (CRATE_DROP).
## Serwer rzuca z tego samego punktu (`enemy_bruiser.gd: _throw_from`, `grab.crate`), więc różnica to ułamki piksela, nie skok.
func _crate_hold(id: int, px: Node3D, s2: Node2D, delta: float) -> void:
	var base := px.position
	var gone: bool = not s2.visible or bool(s2.get("exploded"))
	var h: Dictionary = _crate_holds.get(id, {})
	if _crate_grips.has(id) and not gone:
		var cg: Array = _crate_grips[id]
		var we: Node3D = cg[0]
		var prog := float(cg[1])
		var wxy := smoothstep(CRATE_LIFT.x, CRATE_LIFT.y, prog)
		var wz := smoothstep(CRATE_LIFT_Z.x, CRATE_LIFT_Z.y, prog)
		if wxy <= 0.001 or not is_instance_valid(we):
			_crate_holds.erase(id)
			return
		var mid := _crate_palms(we)
		px.position = Vector3(lerpf(base.x, mid.x, wxy), lerpf(base.y, mid.y, wxy), lerpf(base.z, mid.z, wz))
		if h.is_empty() or String(h["st"]) != "grip":
			h = {"st": "grip", "enemy": int(cg[2]), "thrown": false, "rest": s2.global_position}
		h["we"] = we
		h["pos"] = px.position
		h["t"] = 0.0
		_crate_holds[id] = h
		return
	if h.is_empty():
		return
	if gone:
		_crate_holds.erase(id)
		return
	h["t"] = float(h["t"]) + delta
	var held: Vector3 = h["pos"]
	var rest: Vector2 = h["rest"]
	var rel2 := Vector2(held.x / PX, -held.y / PX)                       # punkt wyrzutu w px 2D (spód skrzyni w dłoniach)
	var moved := s2.global_position.distance_to(rest) > 3.0
	match String(h["st"]):
		"grip", "wait":
			if bool(h["thrown"]) or moved:
				h["st"] = "thrown"
				h["t"] = 0.0
			elif float(h["t"]) >= CRATE_WAIT:
				h["st"] = "drop"
				h["t"] = 0.0
			else:
				h["st"] = "wait"
				var we2: Node3D = h.get("we")
				if is_instance_valid(we2):
					h["pos"] = _crate_palms(we2)                          # nie wiadomo jeszcze, czy rzuci: skrzynia zostaje w dłoniach
				px.position = h["pos"]
				return
	match String(h["st"]):
		"thrown":
			# lot (u klienta z opóźnieniem bufora) ruszył spod miejsca, w którym stała, ku dłoniom — dopóki ich nie dogoni, skrzynia czeka w dłoniach
			var reach := s2.global_position.distance_to(rest) >= rest.distance_to(rel2) - 2.0
			if reach or float(h["t"]) >= CRATE_HOLD_MAX:
				h["st"] = "blend"
				h["t"] = 0.0
				h["off"] = held - base
			else:
				px.position = held
				return
	match String(h["st"]):
		"blend":
			var off: Vector3 = h["off"]
			var kxy := 1.0 - smoothstep(0.0, CRATE_BLEND.x, float(h["t"]))
			var kz := 1.0 - smoothstep(0.0, CRATE_BLEND.y, float(h["t"]))
			px.position = base + Vector3(off.x * kxy, off.y * kxy, off.z * kz)
			if kz <= 0.0:
				_crate_holds.erase(id)
		"drop":
			var k := smoothstep(0.0, CRATE_DROP, float(h["t"]))
			px.position = held.lerp(base, k)
			if k >= 1.0:
				_crate_holds.erase(id)

## Środek dłoni Wołka obejmujących skrzynię, przesunięty do jej spodu (7 px — pół boku), w metrach świata.
func _crate_palms(we: Node3D) -> Vector3:
	return (we.call("palm_world", "Right") as Vector3 + we.call("palm_world", "Left") as Vector3) * 0.5 - Vector3(0.0, 7.0 * PX, 0.0)

## Szuka skrzyni 2D po stabilnej nazwie z serwera (WOLEK_PLAN.md W5 — nigdy lokalny wybór najbliższej).
func _find_prop_by_name(cname: String) -> Node2D:
	for id in _props:
		var src = _props[id][0]
		if is_instance_valid(src) and String((src as Node).name) == cname:
			return src as Node2D
	return null

## Czy żywy gracz stoi na skrzyni albo tuż przy jej wierzchu — wtedy obraz skrzyni nie odrywa się od aktywnej kolizji.
func _prop_has_player(prop_node: Node2D) -> bool:
	var pp := prop_node.global_position
	for p in get_tree().get_nodes_in_group("players"):
		if not is_instance_valid(p) or bool(p.get("dead")):
			continue
		var pos := (p as Node2D).global_position
		if absf(pos.x - pp.x) < 16.0 and pos.y <= pp.y + 4.0 and pos.y >= pp.y - 26.0:
			return true
	return false

## Wrak beczki (prop.gd `wreck`, DESTRUCTION_PLAN.md D1): bryła zgnieciona i przekrzywiona, osmalona nakładką (`_wreck_mat`), pod nią
## plama sadzy, przez kilka sekund dogasający żar. `on` = false (wipe) — beczka znów cała, sadza i żar znikają.
func _set_wreck(pr: Array, on: bool) -> void:
	var px: Node3D = pr[1]
	px.set_meta("wreck", on)
	var meshes: Array = px.find_children("*", "MeshInstance3D", true, false)
	if px is MeshInstance3D:
		meshes.append(px)
	for mi in meshes:
		(mi as GeometryInstance3D).material_overlay = _wreck_mat() if on else (Level3D.wet_prop_pass() if Level3D.wet_on and (mi as Node).is_in_group("wet_prop") else null)
	var h := hash(String((pr[0] as Node).name))
	px.scale = (pr[5] as Vector3) * (Vector3(1.12, 0.68, 1.12) if on else Vector3.ONE)        # rozerwana i przysiadła
	px.set_meta("tilt", (float(h % 21) - 10.0) * 0.012 if on else 0.0)
	px.set_meta("yaw", float(h % 360) * PI / 180.0 if on else 0.0)
	for nd in pr[4]:
		if is_instance_valid(nd):
			(nd as Node).queue_free()
	pr[4] = []
	if not on:
		return
	var foot := (pr[0] as Node2D).global_position
	if _scorch_tex == null:
		_scorch_tex = _make_mark_tex(true)
	pr[4].append(_mark(foot, Vector2.UP, WRECK_SOOT_M, _scorch_tex, 0.5))
	var ember := OmniLight3D.new()
	ember.light_color = Color(1.0, 0.45, 0.15)
	ember.light_energy = 1.4
	ember.omni_range = 1.3
	ember.shadow_enabled = false
	ember.light_cull_mask = LAYER_WORLD
	ember.position = Level3D.px_to_m(foot) + Vector3(0.0, 0.3, 0.35)
	_world.add_child(ember)
	var tw := ember.create_tween()
	tw.tween_property(ember, "light_energy", 0.0, WRECK_EMBER_S).set_ease(Tween.EASE_IN)
	tw.tween_callback(ember.queue_free)
	pr[4].append(ember)

const WRECK_SOOT_M := 1.7                  ## średnica plamy sadzy pod wrakiem beczki [m]
const WRECK_EMBER_S := 9.0                 ## s dogasania żaru we wraku
static var _wreck_mat_c: StandardMaterial3D

## Nakładka osmalenia: mnoży obraz bryły przez plamisty szum sadzy (tekstura beczki zostaje pod spodem), w przestrzeni świata —
## wrak stoi, więc nic nie pływa, a ta sama nakładka pasuje do modelu w pikselach i do bryły zastępczej w metrach.
static func _wreck_mat() -> StandardMaterial3D:
	if _wreck_mat_c == null:
		var nz := FastNoiseLite.new()
		nz.seed = 87
		nz.frequency = 0.035
		var g := Gradient.new()
		g.set_color(0, Color(0.05, 0.045, 0.04))
		g.set_color(1, Color(0.45, 0.36, 0.3))
		var nt := NoiseTexture2D.new()
		nt.width = 128
		nt.height = 128
		nt.seamless = true
		nt.noise = nz
		nt.color_ramp = g
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		m.albedo_texture = nt
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * 1.6
		_wreck_mat_c = m
	return _wreck_mat_c

## Materiał PBR świata dla ruchomej bryły: kopia z triplanarem w przestrzeni obiektu (światowy „pływałby” po przesuwanej skrzyni).
func _prop_mat(name: String, per_m: float, tint := Color.WHITE) -> StandardMaterial3D:
	var m := Level3D.make_pbr(name, per_m, Color(0.4, 0.33, 0.26)).duplicate() as StandardMaterial3D
	m.uv1_world_triplanar = false
	m.albedo_color = m.albedo_color * tint
	return m

## Drewno belek rekwizytów (`Timber3D.timber_box`: słoje wzdłuż belki) w odcieniu `tint` desek z `_prop_mat("plank")`.
func _timber_mat(tint: Color) -> StandardMaterial3D:
	return Timber3D.timber_material(tint * Timber3D.TIMBER_DECK, "")

func _prop_part(parent: Node3D, mesh: Mesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.material_override = mat
	mi.layers = LAYER_WORLD
	parent.add_child(mi)
	return mi

## Skrzynia 14×14 px (stopy w początku układu, jak kształt kolizji): deski + rama z kantówek i dwie poprzeczki na froncie.
func _make_crate() -> Node3D:
	var root := Node3D.new()
	var s := 14.0 * PX
	var d := 0.95
	var planks := _prop_mat("plank", 0.9, Color(0.78, 0.66, 0.5))
	var frame := _prop_mat("post", 1.4, Color(0.55, 0.46, 0.36))
	var body := BoxMesh.new()
	body.size = Vector3(s * 0.94, s * 0.94, d * 0.94)
	_prop_part(root, body, Vector3(0.0, s * 0.5, 0.0), planks)
	var t := s * 0.11
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var post := BoxMesh.new()
			post.size = Vector3(t, s, t)
			_prop_part(root, post, Vector3(sx * (s - t) * 0.5, s * 0.5, sz * (d - t) * 0.5), frame)
	for sy in [0.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var rail := BoxMesh.new()
			rail.size = Vector3(s - t * 2.0, t, t)
			_prop_part(root, rail, Vector3(0.0, t * 0.5 + sy * (s - t), sz * (d - t) * 0.5), frame)
		for sx in [-1.0, 1.0]:
			var side := BoxMesh.new()
			side.size = Vector3(t, t, d - t * 2.0)
			_prop_part(root, side, Vector3(sx * (s - t) * 0.5, t * 0.5 + sy * (s - t), 0.0), frame)
	var brace := BoxMesh.new()
	brace.size = Vector3(s * 1.22, t * 0.8, t * 0.5)
	var b := _prop_part(root, brace, Vector3(0.0, s * 0.5, d * 0.5 - t * 0.2), frame)
	b.rotation.z = PI * 0.25
	return root

## Beczka 10×15 px: stalowy płaszcz w wyblakłej czerwieni, trzy obręcze, wieko z kołnierzem.
func _make_barrel() -> Node3D:
	var root := Node3D.new()
	var r := 5.0 * PX
	var h := 15.0 * PX
	var shell := _prop_mat("metal", 1.2, Color(0.62, 0.16, 0.12))
	shell.metallic = 0.35
	var steel := _prop_mat("metal", 1.2, Color(0.42, 0.40, 0.38))
	var body := CylinderMesh.new()
	body.top_radius = r * 0.96
	body.bottom_radius = r * 0.96
	body.height = h
	body.radial_segments = 20
	_prop_part(root, body, Vector3(0.0, h * 0.5, 0.0), shell)
	for f in [0.04, 0.36, 0.66, 0.96]:
		var hoop := CylinderMesh.new()
		hoop.top_radius = r * 1.03
		hoop.bottom_radius = r * 1.03
		hoop.height = h * 0.045
		hoop.radial_segments = 20
		_prop_part(root, hoop, Vector3(0.0, h * f, 0.0), steel)
	return root

# ---------------------------------------------------------------- światła

## Przegląd w następnej klatce zamiast po 0,5 s. Zapalane światło prosi o to samo (`Lights.GameLight.lit`); to wywołanie jest dla zmian,
## których światło nie widzi (np. właściciel pokazany po ukryciu).
func lights_changed() -> void:
	_scan_t = 0.0

func _scan_lights() -> void:
	Lights.GameLight.lit = false
	var found: Array = []
	var brief: Array = []
	var loot := {}                                              # poświata znajdźki → LOOT_LIGHT_BACK
	for gl in get_tree().get_nodes_in_group("game_lights"):
		if is_instance_valid(gl) and not (gl as Node).is_queued_for_deletion():
			if not (gl as Lights.GameLight).brief:
				if gl.get_parent() != null and (gl.get_parent() as Node).is_in_group("pickups"):
					loot[gl] = LOOT_LIGHT_BACK
				found.append(gl)
			elif gl.enabled and gl.energy > Lights.DARK:
				brief.append(gl)
	var cam_x := _cam_a.global_position.x / PX
	var nearer := func(a, b): return absf(a.global_position.x - cam_x) + float(loot.get(a, 0.0)) < absf(b.global_position.x - cam_x) + float(loot.get(b, 0.0))
	found.sort_custom(nearer)
	brief.sort_custom(nearer)
	found = brief.slice(0, MAX_BRIEF) + found                    # błyski mają własny limit: strzał nie gasi lampy na krawędzi kadru
	var keep := {}
	var n := 0
	for l in found:
		if n >= MAX_LIGHTS:
			break
		var li := l as Lights.GameLight
		# latarka gracza zostaje także w dołku migotania (słaba bateria, dawniej też rój): przegląd, który na to trafił, gasił ją w scenie do
		# następnego (0,5 s)
		var torch: bool = li.is_cone and li.get_parent() != null and (li.get_parent() as Node).is_in_group("players")
		if not li.enabled or (li.energy <= 0.02 and not torch) or not li.is_visible_in_tree():
			continue
		# aura gracza (ciepła poświata 6 m): w 3D słabsza niż zwykłe światło omni i bez cieni — ta sama plama widoczności wokół gracza co w 2D
		if li.get_parent() != null and li.get_parent().get("static_display") == true and _item_scene("lamp") != null:
			continue                                      # broń na stojaku: oświetla ją lampa nad stojakiem, nie kolorowa poświata pickupu
		var is_aura: bool = li.has_meta("aura") or li.get_parent() is CharacterBody2D and not li.is_cone and (li.get_parent() as Node).is_in_group("players")      # `aura`: udawany gracz (mimic_decoy.gd)
		var is_pickup: bool = li.get_parent() != null and (li.get_parent() as Node).is_in_group("pickups")
		var id := li.get_instance_id()
		keep[id] = true
		li.shown = true
		n += 0 if li.brief else 1
		if not _lights.has(id):
			var is_cone := li.is_cone
			var l3: Light3D
			if is_cone:
				var sp := SpotLight3D.new()
				sp.spot_angle = 24.0
				sp.spot_attenuation = 0.55
				if not _old_torch:
					sp.spot_angle = TORCH_ANGLE
					sp.spot_attenuation = TORCH_DECAY
					sp.spot_angle_attenuation = TORCH_CONE_EXP
				sp.light_specular = TORCH_SPECULAR
				sp.shadow_caster_mask &= ~MothShade.LAYERS          # swój rój dokłada `_moth_shade`
				l3 = sp
			else:
				l3 = OmniLight3D.new()
			l3.light_color = li.color
			l3.layers = LAYER_WORLD | LAYER_ACTORS
			if is_aura:
				l3.light_specular = AURA_SPECULAR
			elif not is_cone:
				l3.light_specular = OMNI_SPECULAR
			var l3a: Light3D = null
			if is_cone:
				# reflektor oświetla i teren, i graczy (cień: `_pick_shadows`); latarka gracza dostaje też poświatę na samego trzymającego
				if li.get_parent() != null and (li.get_parent() as Node).is_in_group("players"):
					l3a = OmniLight3D.new()
					l3a.light_cull_mask = LAYER_ACTORS
					l3a.shadow_enabled = false
					l3a.light_volumetric_fog_energy = 0.0
					l3a.layers = LAYER_WORLD | LAYER_ACTORS
					(l3a as OmniLight3D).omni_range = FLASH_SPILL_RANGE
					(l3a as OmniLight3D).omni_attenuation = 1.6
					_world.add_child(l3a)
			else:
				# światło omni jest rozdzielone na dwie warstwy: świat (z cieniami dla kilku najbliższych) i gracze (bez cieni, osobne światło) —
				# cień światła omni w tej samej warstwie co modele graczy gubił je w warstwie z maską kamery (Compatibility)
				l3.light_cull_mask = LAYER_WORLD
				# rzucający cień też tylko ze świata: `light_cull_mask` ich nie odcina (od Godota 4.4 robi to `shadow_caster_mask`, domyślnie
				# wszystkie warstwy), a światło widzi też kamera graczy — do 1.7.864 VpActors liczył mapę cieni każdej lampy z cieniem z oryginałów
				# graczy, pierwszego planu, ścian i drzew, choć ta lampa w obrazie graczy niczego nie oświetla (cień gracza na świecie robi kopia
				# z `ShadowCasts` w VpWorld)
				l3.shadow_caster_mask = LAYER_WORLD
				l3a = OmniLight3D.new()
				l3a.light_color = li.color
				l3a.light_cull_mask = LAYER_ACTORS | Front3D.LAYER_FRONT | Front3D.LAYER_WALL | Front3D.LAYER_TREE   # lampy oświetlają też pierwszy plan (front3d.gd)
				if not is_aura:
					l3a.light_cull_mask |= LAYER_MOTH
				if is_pickup:
					# poświata znajdźki bez ścian przekroju: światło bez cienia oświetlało przez skałę bok ściany końca sali nad wykopem 1.3
					# (uwaga z gry 2026-11-19, niebieska plama nad tunelem); ściany z ciemnym `ambient_k` i tak nie potrzebują tej plamki
					l3a.light_cull_mask &= ~Front3D.LAYER_WALL
				l3a.shadow_enabled = false
				l3a.light_specular = AURA_SPECULAR if is_aura else OMNI_SPECULAR
				l3a.light_volumetric_fog_energy = 0.0
				l3a.layers = LAYER_WORLD | LAYER_ACTORS
				_world.add_child(l3a)
			_world.add_child(l3)
			_lights[id] = [li, l3, l3a, is_aura, is_pickup]
	for id in _lights.keys():
		if not keep.has(id):
			var pair: Array = _lights[id]
			if is_instance_valid(pair[0]):
				(pair[0] as Lights.GameLight).shown = false
			for k in [1, 2]:
				if pair[k] != null and is_instance_valid(pair[k]):
					(pair[k] as Node).queue_free()
			_lights.erase(id)
			if _moth_shades.has(id):
				if is_instance_valid(_moth_shades[id]): (_moth_shades[id] as Node).queue_free()
				_moth_shades.erase(id)
	_pick_shadows()

## Cień dla najwyżej SHADOW_LIGHTS świateł najbliższych środka kadru (odległość 2D, więc lampy innego piętra są dalej), wybierany przy
## każdym przeglądzie, z histerezą (`ShadowCasts.pick`). Aura gracza i poświaty znajdziek nigdy (ta sama plama widoczności co w 2D,
## a poświata leży tuż przy przedmiocie); lampa z `no_shadow` też nie. Do 1.7.523 cień przydzielało tylko tworzenie światła: lampy, które
## weszły do zestawu w czasie gry, nie miały go nigdy.
func _pick_shadows() -> void:
	var ctr := Vector2(_cam_a.global_position.x, -(_cam_a.global_position.y - _eye_up)) / PX
	var cand: Array = []
	var current := {}
	for id in _lights.keys():
		var pair: Array = _lights[id]
		var li := pair[0] as Lights.GameLight
		var l3 := pair[1] as Light3D
		if not is_instance_valid(li) or not is_instance_valid(l3):
			continue
		if l3.shadow_enabled:
			current[id] = true
		if l3 is SpotLight3D or not (bool(pair[3]) or bool(pair[4]) or li.no_shadow):
			cand.append([li.global_position.distance_squared_to(ctr), id])
	cand.sort_custom(func(a, b): return a[0] < b[0])
	var ranked: Array = []
	for c in cand:
		ranked.append(c[1])
	var want := ShadowCasts.pick(ranked, current, SHADOW_LIGHTS, SHADOW_KEEP)
	for id in _lights.keys():
		var l3 := (_lights[id] as Array)[1] as Light3D
		if is_instance_valid(l3) and l3.shadow_enabled != want.has(id):
			l3.shadow_enabled = want.has(id)

## Kontra i otoczenie modeli graczy zależne od miejsca (niebo nad graczem tego okna, płynnie): pod niebem kontra księżyca idzie za pogodą,
## pod dachem, skałą i w tunelu słabnie i ociepla się (ACTOR_RIM_INDOOR), otoczenie gaśnie z głębią podziemi (`depth_mult`).
func _sync_actor_light(delta: float) -> void:
	var focus: Node2D = null
	for p in get_tree().get_nodes_in_group("players"):
		if is_instance_valid(p) and p.get("is_bot") == false and (p as Node).is_multiplayer_authority():
			focus = p
			break
	var sky := 1.0
	if focus != null and _level != null and _level.has_method("sky_open_at") and not _flat_aura:
		sky = 1.0 if _level.sky_open_at(focus.global_position + Vector2(0.0, -8.0)) else 0.0
	_actor_sky = move_toward(_actor_sky, sky, delta / ACTOR_SKY_T)
	var moon_k := 1.0
	var mr: DirectionalLight3D = null
	if _geo != null:
		mr = _geo.get_node_or_null("MoonRim") as DirectionalLight3D
	if mr != null and not _flat_aura:
		moon_k = clampf(mr.light_energy / Level3D.MOON_RIM, 0.3, 2.0)      # pogoda i błysk burzy (`_sync_weather`)
	for e in _actor_dl:
		var dl := e[0] as DirectionalLight3D
		if is_instance_valid(dl):
			dl.light_energy = float(e[1]) * lerpf(ACTOR_RIM_INDOOR, moon_k, _actor_sky)
			dl.light_color = ACTOR_RIM_INDOOR_COL.lerp(e[2] as Color, _actor_sky)
	var env := _cam_b.environment if _cam_b != null else null
	if env != null:
		var deep = _level.get("depth_mult") if _level != null and not _flat_aura else null
		env.ambient_light_energy = ACTOR_AMBIENT * lerpf(ACTOR_AMB_INDOOR, 1.0, _actor_sky) * (float(deep) if deep != null else 1.0)

static var _contact_shader: Shader = null

## Plama styku pod stopami gracza w warstwie świata (ten sam shader co plama pod rurą przekroju, `Front3D.CONTACT_SHADER`).
func _actor_contact(rig: Dictionary, p: Node, actor: Node3D) -> void:
	var blob = rig.get("contact")
	if blob == null or not is_instance_valid(blob):
		if _contact_shader == null:
			_contact_shader = Shader.new()
			_contact_shader.code = Front3D.CONTACT_SHADER
		var q := PlaneMesh.new()
		q.size = ACTOR_CONTACT_SIZE
		var mi := MeshInstance3D.new()
		mi.name = "Contact_" + String(p.name)
		mi.mesh = q
		var m := ShaderMaterial.new()
		m.shader = _contact_shader
		mi.material_override = m
		mi.layers = LAYER_WORLD
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(mi)
		rig["contact"] = mi
		blob = mi
	var on_floor := p.has_method("_anim_grounded") and bool(p.call("_anim_grounded"))              # także u zdalnego gracza, którego ciało nie liczy `is_on_floor`
	var k := 0.0 if _flat_aura or not on_floor or float(rig.get("wade", 0.0)) > 0.05 else 1.0
	var bm := (blob as MeshInstance3D).material_override as ShaderMaterial
	var cur := float(bm.get_shader_parameter("strength")) if bm.get_shader_parameter("strength") != null else 0.0
	bm.set_shader_parameter("strength", move_toward(cur, ACTOR_CONTACT * k, 0.12))
	(blob as MeshInstance3D).visible = cur > 0.01 or k > 0.0
	var c3 = p.get("c3d")
	var at := Vector2(float(c3.ground_x_m), float(c3.ground_m) * (1.0 - float(c3.terrain_step_w))) if c3 != null else Vector2.ZERO      # pod modelem na stopniu i przy krawędzi; w ruchu przy stopach ciała
	(blob as MeshInstance3D).position = Level3D.px_to_m(_vis_pos(p as Node2D)) + Vector3(at.x, at.y + 0.012, actor.position.z)

## Wylot reflektora gracza w scenie 3D: lufa modelu broni (punkt `muzzle` z pliku broni), a bez niego wysokość barku. `d` — kierunek snopa.
func _torch_at(p: Node2D, d: Vector3) -> Vector3:
	var rig = _rigs.get(p)
	var c3 = p.get("c3d")
	if rig != null and c3 != null and is_instance_valid(c3) and rig["gun"] != null and is_instance_valid(rig["gun"]) and (rig["gun"] as Node3D).visible:
		return (rig["gun"] as Node3D).global_transform * (c3._gun_info["muzzle"] as Vector3) + d * 0.05
	var up_px := FLASH_UP_PX * (0.62 if bool(p.get("crouching")) else 1.0)
	return Level3D.px_to_m(_vis_pos(p) + Vector2(0.0, -up_px)) + d * 0.35 - Vector3(0.0, 0.0, 0.2)

## Miejsce modelu Ćmy [m] dla celu `at` z symulacji: siedząca trzyma się szkła prawdziwego reflektora (`_torch_at`), a nie punktu światła 2D, który
## nie zna brodzenia (`wade`): u gracza stojącego w wodzie rój wisiał pół metra nad bronią. Rysuje ją wtedy warstwa graczy, inaczej broń
## zasłaniałaby rój. Część siedzi i chodzi po szkle, reszta podlatuje tuż przed nim (`MOTH_HOP`). Jedzie sztywno z latarką, więc obrót i zamach
## gracza nie ciągną roju przez jego ciało. Skok celu (siadanie, odlot, zaśnięcie) model nadrabia w ułamku sekundy i do końca dolotu leci w warstwie
## świata: u klienta stan „siedzi” wyprzedza pozycję o drogę przez sieć. Zabita opada z miejsca, w którym było ją widać (`moth_dead`).
func _moth_place(e: Node3D, src: Node2D, st: Dictionary, info: Dictionary, at: Vector3, dt: float) -> Vector3:
	if not bool(info["alive"]):
		for k in ["moth_goal", "moth_rest", "moth_host", "moth_glow", "moth_glass"]: st.erase(k)          # ożywiona po restarcie zaczyna u siebie, bez drogi od miejsca śmierci
		e.set("moth_lamp", Vector4.ZERO)
		if not st.has("moth_dead"):
			return at
		var land := float(e.get("_land_t"))                             # odrzut kończy się razem z upadkiem, dokładnie nad policzonym gruntem
		var flung := float(st.get("moth_fling", 0.0)) * (1.0 - exp(-5.0 * minf(float(e.get("_dead_t")), land))) / maxf(1.0 - exp(-5.0 * land), 0.001)
		return (st["moth_dead"] as Vector3) + Vector3(flung, -float(e.call("death_drop")), 0.0)
	var no := int(info.get("seat", 0))
	var own := fposmod(float(no) * 0.618034, 1.0)
	var p = info.get("glass")
	var on: bool = p != null and is_instance_valid(p)
	var asleep := not on and not bool(info.get("awake", true))
	var t := float(st.get("moth_t", 0.0)) + dt
	st["moth_t"] = t
	var goal := at
	var sit := 0.0
	var up := Vector3.ZERO
	var base := Vector3.ZERO
	var d := Vector3.RIGHT
	var shade := Vector3.ZERO                                       # kąt i odległość od osi szkła, podlot: ta sama ćma w cieniu snopa
	if on:
		var lamp := _moth_lamp(p)
		d = lamp[0]
		var side := Vector3(-d.y, d.x, 0.0)
		base = lamp[1]
		var u := fposmod(_moth_clock / MOTH_HOP.x + float(no % 12) / 12.0, 1.0)
		var hop := sin(PI * (u - MOTH_HOP.y) / (1.0 - MOTH_HOP.y)) if u > MOTH_HOP.y else 0.0      # rozłożone po numerze: zawsze kilka w powietrzu
		st["moth_hop"] = hop
		sit = 1.0 - smoothstep(0.0, 0.25, hop)
		var turn := own * TAU + 0.5 * sin(t * lerpf(0.5, 1.1, own) + own * 7.0)
		var out := side * sin(turn) + Vector3(0.0, 0.0, absf(cos(turn)))      # od strony kamery: za bronią nie byłoby jej widać
		var back := fposmod(own * 3.37, 1.0)                            # od szkła po oprawę i broń: na samym szkle dwanaście ćm to jedna plama
		up = (d * (1.0 - back) + out * back).normalized()
		shade = Vector3(turn + own * 5.0, sqrt(fposmod(own * 7.13, 1.0)), hop)
		goal = base + out * lerpf(MOTH_GLASS_R.x, MOTH_GLASS_R.y, fposmod(own * 7.13, 1.0)) + d * lerpf(0.03, -0.32, back) + Vector3(0.0, 0.0, 0.05)
		goal += (d * lerpf(0.10, 0.24, own) + out * 0.10 + side * 0.09 * sin(t * 9.0 + own * 20.0) + Vector3(0.0, 0.0, 0.07 * sin(t * 7.0 + own * 11.0))) * hop
		var walk := turn + own * 5.0 + 0.8 * sin(t * 0.7 + own * 13.0)
		var along := side * sin(walk) + Vector3(0.0, 0.0, 1.0) * cos(walk) + d * back * cos(walk * 1.3)
		e.set("moth_fwd", along - up * along.dot(up))
	elif asleep:
		if not st.has("moth_roost"):
			st["moth_roost"] = _moth_roost(src, own)
		goal += st["moth_roost"] as Vector3
	if not asleep and (st.has("moth_scare") or not _moth_scares.is_empty()):
		var off := _moth_scare(st, e.position, own)
		var far := clampf(off.length() / MOTH_SCARE.y, 0.0, 1.0)
		goal += off
		sit *= 1.0 - far
		shade.z = maxf(shade.z, far)
	var rest: Vector3 = st.get("moth_rest", Vector3.ZERO)
	var step: Vector3 = goal - (st.get("moth_goal", goal) as Vector3)
	var host: int = p.get_instance_id() if on else 0
	var rode: bool = on and int(st.get("moth_host", 0)) == host and bool(st.get("moth_on", false))          # siedziała już na tej samej latarce; dolatująca leci sama
	if rode:
		# przesunięcie i obrót latarki niosą siedzącą sztywno; własnym ruchem jest tylko reszta
		var spin := (st["moth_d"] as Vector3).signed_angle_to(d, Vector3.BACK)
		step = goal - base - ((st["moth_goal"] as Vector3) - (st["moth_base"] as Vector3)).rotated(Vector3.BACK, spin)
		rest = rest.rotated(Vector3.BACK, spin)
		if absf(spin) > 0.001:
			e.call("moth_turn", spin)
	st["moth_host"] = host
	st["moth_goal"] = goal
	st["moth_base"] = base
	st["moth_d"] = d
	var reset := int(info.get("reset", 0))
	var fresh := reset != int(st.get("moth_reset", reset))
	st["moth_reset"] = reset
	# symulacja rusza ćmę co krok fizyki, więc przy szybszym obrazie jej ruch przychodzi całym krokiem w jednej klatce
	var frames := maxf(dt * 60.0, 1.0)
	var fly := float(info.get("fly", 0.0)) * maxf(dt, 1.0 / 60.0) + 1.0
	var moved := step.length()
	if fresh:
		rest = Vector3.ZERO                                          # restart misji: od razu u siebie
		st.erase("moth_glow")
		e.set("moth_lamp", Vector4.ZERO)
		e.set("moth_snap", true)
	elif moved > maxf(MOTH_JUMP_PX * minf(frames, 1.5), fly) * PX:
		rest = rest - step if moved < 4.0 else Vector3.ZERO
		moved = 0.0
	if rest != Vector3.ZERO:
		# własny ruch i nadrabianie razem mieszczą się w tym, co wolno
		rest = rest.move_toward(rest * exp(-dt / MOTH_CATCH_S), maxf(maxf(MOTH_JUMP_PX * frames, fly) * PX * 0.95 - moved, 0.3 * frames * PX))
	st["moth_rest"] = rest
	var left := rest.length()
	var there := on and (rode or left < MOTH_TOUCH)
	_moth_layer(e, st, there)
	# światło szkła, na którym siedzi: gaśnie z żarówką, a z odległością w shaderze
	if on or st.has("moth_glow"):
		var glow := move_toward(float(st.get("moth_glow", 0.0)), 1.0 if on and bool(src._beh.lamp_lit(p)) else 0.0, dt / MOTH_GLOW_S)
		var glass: Vector3 = base if on else st["moth_glass"]
		e.set("moth_lamp", Vector4(glass.x, glass.y, glass.z, glow))
		if on or glow > 0.0: st["moth_glow"] = glow
		else: st.erase("moth_glow")
	if on:
		st["moth_glass"] = base
		e.set("moth_lamp_col", src._beh.lamp_color(p))
		if there:
			if not _moth_seats.has(p): _moth_seats[p] = []
			(_moth_seats[p] as Array).append(PackedFloat32Array([shade.x, shade.y, shade.z, float(e.get("wing_deg")), own]))
	e.set("moth_up", up if there else Vector3.ZERO)
	e.set("moth_sit", sit * (1.0 - smoothstep(MOTH_TOUCH * 0.4, MOTH_TOUCH, left)) if there else 0.0)
	return goal + rest

## Odskok ocalałej od zabitej obok [m]: prysnęła i wraca, każda w swoją stronę i chwilę później. Tylko obraz: w symulacji siedzi albo leci dalej.
func _moth_scare(st: Dictionary, at: Vector3, own: float) -> Vector3:
	if not st.has("moth_scare"):
		for s: Array in _moth_scares:
			var from: Vector3 = at - (s[0] as Vector3)
			if from.length() < MOTH_SCARE.x:
				var a := own * 47.0
				var way := (from.normalized() + Vector3(cos(a), 0.35 + 0.5 * sin(a), 0.3 * sin(a * 1.7))).normalized()
				st["moth_scare"] = [_moth_clock + 0.09 * fposmod(own * 5.3, 1.0), way * lerpf(MOTH_SCARE.y, MOTH_SCARE.z, fposmod(own * 3.1, 1.0))]
				break
		if not st.has("moth_scare"):
			return Vector3.ZERO
	var u := (_moth_clock - float(st["moth_scare"][0])) / MOTH_SCARE_S
	if u >= 1.0:
		st.erase("moth_scare")
		return Vector3.ZERO
	return (st["moth_scare"][1] as Vector3) * (smoothstep(0.0, 0.3, u) - smoothstep(0.3, 1.0, u))

## m w bok, o które cios odrzuca zabitą w punkcie `at` [px] od strony bijącego; przed ścianą mniej.
func _moth_fling(src: Node2D, at: Vector2, from: float, no: int) -> float:
	if from == 0.0:
		return 0.0
	var want := -signf(from) * MOTH_FLING * lerpf(0.15, 1.0, fposmod(float(no) * 0.381966, 1.0)) / PX
	var q := PhysicsRayQueryParameters2D.create(at, at + Vector2(want + signf(want) * 2.0, 0.0), Layers.WORLD)
	q.hit_from_inside = true                                         # szkło w ścianie: żadnego odrzutu, także na drugą stronę cienkiej ściany
	var hit := src.get_world_2d().direct_space_state.intersect_ray(q)
	return (want if hit.is_empty() else signf(want) * maxf(absf((hit["position"] as Vector2).x - at.x) - 2.0, 0.0)) * PX

## Gdzie widać Ćmę `src` [m] i w jakiej jest odmianie barwy: skąd sypią się łuski (`Vfx.moth_break`). Pusta, gdy nie ma jej w kadrze.
func moth_seen(src: Node2D) -> Array:
	var pair: Array = _enemies.get(src.get_instance_id(), [])
	if pair.size() < 2 or not is_instance_valid(pair[1]) or not (pair[1] as Node3D).visible:
		return []
	var e := pair[1] as Node3D
	return [e.position + Vector3(0.0, float(e.get("_moth_c")), 0.0), Enemy3D.MOTH_TONES[maxi(int(e.get("pack_no")), 0) % Enemy3D.MOTH_TONES.size()], LAYER_WORLD]

## Miejsce śpiącej w gronie, liczone raz [m od punktu w symulacji]: rząd co 2 px zbija się w nierówne grono, a dwie skrajne (znaczniki
## na mapie, 24 px od środka) przysuwają się do niego. Mnożnik 6 daje najrówniejsze grono: przerwa do 0,3 m w każdym gnieździe. Tylko pod tym
## samym stropem: nad krawędzią szybu albo przy uskoku zostaje bliżej swojego punktu. W komorze strefy kopania punkty są na zmianę 3 i 6 px pod
## stropem, a brzeg skały od strony kamery zachodzi na niego: wszystkie wiszą tuż pod tym brzegiem, ani w powietrzu, ani za skałą.
func _moth_roost(src: Node2D, own: float) -> Vector3:
	var space := src.get_world_2d().direct_space_state
	var x := (fposmod(own * 6.0, 1.0) - 0.5) * 2.0 * MOTH_ROOST_PX
	var home: Vector2 = src.get("_home")
	var nest := int(src.get_meta("nest", 0))
	if nest > 0 and not src.has_meta("chamber"):
		var mid := 0.0
		var n := 0
		for m in get_tree().get_nodes_in_group("moths"):
			if int(m.get_meta("nest", 0)) == nest:
				mid += (m.get("_home") as Vector2).x
				n += 1
		var far := mid / maxf(n, 1.0) - home.x
		if absf(far) > MOTH_FAR_PX:
			x += clampf(far * 0.6, -15.0, 15.0)
	var ys: Array[float] = []
	for k in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var from := home + Vector2(x * k, 2.0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(from, from - Vector2(0.0, 24.0), Layers.WORLD))
		ys.append(float((hit["position"] as Vector2).y) if not hit.is_empty() else INF)
	var same := 0
	while same < 4 and is_equal_approx(ys[same + 1], ys[0]): same += 1
	x *= same * 0.25
	var up := clampf(home.y - ys[0] - 3.5, -3.0, 6.0) if src.has_meta("chamber") and ys[0] != INF else 0.0
	return Vector3(x * PX, up * PX - 0.012 * fposmod(own * 9.7, 1.0), (fposmod(own * 5.7, 1.0) - 0.5) * 0.42)

## Latarka gracza `p`, wspólna dla całego roju i liczona raz na klatkę: kierunek snopa i wylot (`_torch_at`) [m].
func _moth_lamp(p: Node2D) -> PackedVector3Array:
	if not _moth_lamps.has(p):
		var beam = p.get("_beam")
		var a := float((beam as Node2D).global_rotation) if beam != null else 0.0
		var d := Vector3(cos(a), -sin(a), 0.0)
		_moth_lamps[p] = PackedVector3Array([d, _torch_at(p, d)])
	return _moth_lamps[p]

## Warstwa rysowania Ćmy: na szkle w obrazie graczy, w locie i po śmierci ze światem.
func _moth_layer(e: Node3D, st: Dictionary, on: bool) -> void:
	if on == bool(st.get("moth_on", false)):
		return
	st["moth_on"] = on
	# silnik odpina światła od modelu według jego obecnej warstwy: zmiana na widocznym zostawiała w nich stare powiązanie
	# („BUG, indexing did not unpair geometries from light”)
	var shown := e.visible
	e.visible = false
	_set_layer(e, LAYER_MOTH if on else LAYER_WORLD)
	e.visible = shown

## Sylwetki roju z poświatą szkła: w ciemności rój ma za sobą jasną plamkę lampy, więc z jednej klatki widać, co obsiadł.
func _moth_shade_make(to: Node3D, slot := 0) -> MultiMeshInstance3D:
	var s := MothShade.make(slot)
	var glow := _glow_quad(Color(0.0, 0.0, 0.0, 0.0))
	glow.name = "Glass"
	(glow.material_override as StandardMaterial3D).albedo_texture = _halo()
	glow.layers = LAYER_WORLD                                     # za graczem, bronią i siedzącymi ćmami
	glow.scale = Vector3.ONE * 0.28
	s.add_child(glow)
	to.add_child(s)
	return s

## Latarka zgaszona: bez sylwetek i bez poświaty (następna zapala ją od zera).
func _moth_shade_off(id: int) -> void:
	var s = _moth_shades.get(id)
	if s == null or not is_instance_valid(s) or not (s as Node3D).visible:
		return
	(s as Node3D).visible = false
	(((s as Node).get_child(0) as MeshInstance3D).material_override as StandardMaterial3D).albedo_color.a = 0.0

## Cienie roju w snopie tej latarki: powstają z pierwszą siedzącą i znikają z ostatnią.
func _moth_shade(id: int, p: Node2D, l3: Light3D, d: Vector3) -> void:
	var seats: Array = _moth_seats.get(p, [])
	var s = _moth_shades.get(id)
	if s == null or not is_instance_valid(s):
		if seats.is_empty():
			return
		var taken := 0
		for o in _moth_shades.values():
			if is_instance_valid(o): taken |= (o as VisualInstance3D).layers
		var slot := 0
		while slot < 3 and (taken & ((1 << 14) << slot)) != 0:
			slot += 1
		s = _moth_shade_make(_world, slot)
		_moth_shades[id] = s
		l3.shadow_caster_mask |= (s as VisualInstance3D).layers
	elif seats.is_empty() and not (s as Node3D).visible:
		return
	(s as Node3D).visible = true
	# latarka poza pulą świateł z cieniem (`_pick_shadows`) ma samą poświatę
	s.fit(l3.position, d, (l3 as SpotLight3D).spot_angle, seats if l3.shadow_enabled else [])
	var glow := s.get_child(0) as MeshInstance3D
	glow.global_position = _moth_lamp(p)[1] + Vector3(0.0, 0.0, -0.05)
	var gm := glow.material_override as StandardMaterial3D
	gm.albedo_color = Color(l3.light_color, move_toward(gm.albedo_color.a, minf(float(seats.size()) * 0.12, MOTH_GLASS_A), get_process_delta_time() * MOTH_GLASS_A / 0.4))
	if seats.is_empty() and gm.albedo_color.a <= 0.0:                  # ostatnia odleciała: poświata przygasa razem z odlotem
		(s as Node3D).visible = false

## Energia światła omni we mgle wolumetrycznej, zanim osłabi ją gęstość mgły (`FOG_LIGHT_EXP`).
static func omni_fog_energy(aura: bool, pickup: bool) -> float:
	return AURA_FOG_ENERGY if aura else (PICKUP_FOG_ENERGY if pickup else OMNI_FOG_ENERGY)

func _sync_lights() -> void:
	var hub := _level != null and String(_level.get("objective")) == "hub"
	for id in _lights.keys():
		var pair: Array = _lights[id]
		var li_v = pair[0]
		var l3: Light3D = pair[1]
		var l3a = pair[2]
		if not is_instance_valid(li_v) or not (li_v as Lights.GameLight).is_inside_tree() or not (li_v as Lights.GameLight).enabled:      # poza drzewem: gracz właśnie wychodzi
			if is_instance_valid(l3):
				l3.visible = false
			if l3a != null and is_instance_valid(l3a):
				(l3a as Light3D).visible = false
			_moth_shade_off(id)
			continue
		var li: Lights.GameLight = li_v
		l3.visible = true
		# w gęstszej mgle (pogoda MGŁA) to samo światło rozświetlało jej bryłę kilka razy mocniej: snop latarki zalewał pół kadru bielą
		var fog_k := pow(maxf(_fog_dens, 1.0), -FOG_LIGHT_EXP)
		var beam_fog := BEAM_FOG_ENERGY if _old_torch else lerpf(TORCH_FOG_ENERGY, TORCH_FOG_DENSE, 1.0 if hub else _fog_wx)
		l3.light_volumetric_fog_energy = (beam_fog if l3 is SpotLight3D else omni_fog_energy(bool(pair[3]), pair.size() > 4 and bool(pair[4]))) * fog_k
		var rng_px := li.range_px
		var gp := li.global_position
		var pick := pair.size() > 4 and bool(pair[4])
		var lz := PICKUP_GLOW_Z if pick else 1.0
		if li.get_parent() != null and (li.get_parent() as Node).is_in_group("handcar"):
			gp.y += Level3D.TRENCH_D / PX                      # latarnia drezyny zjeżdża z nią do koryta toru (jak model)
		elif li.has_meta("nest"):
			lz += NEST_LIGHT_Z + _nest_lift(int(li.get_meta("nest")))      # światło gniazda przed skorupą, a w hali razem z modelem przed Żyłą
		var lrange := clampf(rng_px * PX, PICKUP_GLOW_RANGE.x, PICKUP_GLOW_RANGE.y) if pick else clampf(rng_px * PX, 3.0, 24.0)
		l3.light_color = li.color
		if l3a != null and is_instance_valid(l3a) and not (l3 is SpotLight3D):
			var la := l3a as OmniLight3D
			la.visible = true
			la.light_color = li.color
			la.position = Level3D.px_to_m(gp) + Vector3(0.0, 0.0, lz)
			la.light_energy = li.energy * (AURA_ACTOR if pair[3] else 4.0)
			la.omni_range = lrange
			la.omni_attenuation = 1.0
			var feet_p := li.get_parent() as Node2D
			if pair[3] and feet_p != null and not _flat_aura:
				la.position = Level3D.px_to_m(_vis_pos(feet_p)) + Vector3(0.0, AURA_ACTOR_POS.x, AURA_ACTOR_POS.y)
				la.light_color = li.color.lerp(AURA_BOUNCE, AURA_BOUNCE_K)
				la.omni_range = AURA_ACTOR_RANGE
				la.omni_attenuation = AURA_ACTOR_ATT
		if l3 is SpotLight3D:
			var a := li.global_rotation
			var d := Vector3(cos(a), -sin(a), 0.0)
			# światło 2D latarki wisi 9 px nad stopami (środek sprite'a) — na modelu 1,8 m to wysokość kolan. W 3D latarka jest na broni:
			# snop wychodzi z wylotu lufy modelu (punkt `muzzle` z pliku broni, w świecie 3D). Bez modelu broni — z wysokości barku.
			var owner_p := li.get_parent() as Node2D
			var src := Level3D.px_to_m(gp) + Vector3(0.0, 0.0, 0.6)
			if owner_p != null and owner_p.is_in_group("players"):
				src = _torch_at(owner_p, d) + Vector3(0.0, 0.0, 0.5)      # lekko ku kamerze: snop oświetla też fronty przeszkód na drodze
			l3.position = src
			l3.basis = Basis.looking_at(d + Vector3(0.0, 0.0, -0.04), Vector3.UP)
			l3.light_energy = li.energy * (13.0 if _old_torch else TORCH_ENERGY)
			if l3a != null and is_instance_valid(l3a):
				var sp_l := l3a as OmniLight3D
				sp_l.visible = not _flat_aura
				sp_l.light_color = li.color
				sp_l.position = src - d * 0.25 + Vector3(0.0, 0.0, 0.25)      # tuż za wylotem, ku kamerze: dłonie, broń, twarz
				sp_l.light_energy = li.energy * FLASH_SPILL
			# dolna granica 8 m skaluje się z ćmami na szkle (`beam_mult`): inaczej rój przyciemniał snop, ale go nie skracał (przy 12 ćmach 8 m zamiast ok. 1,5)
			var min_r := 8.0 * (float(owner_p.get("beam_mult")) if owner_p != null and owner_p.get("beam_mult") != null else 1.0)
			(l3 as SpotLight3D).spot_range = clampf(rng_px * PX * 1.35, min_r, 30.0)
			_moth_shade(id, owner_p, l3, d)
		else:
			l3.position = Level3D.px_to_m(gp) + Vector3(0.0, 0.0, lz)
			l3.light_energy = li.energy * (AURA_WORLD if pair[3] else 4.0)
			# aura gracza: mała plama pod nogami (AURA_RANGE_M), żeby nie potknąć się o własne stopy — drogę i wrogów pokazuje latarka
			(l3 as OmniLight3D).omni_range = AURA_RANGE_M if pair[3] else lrange

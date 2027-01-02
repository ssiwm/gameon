extends Node3D
## Wróg jako prawdziwy model 3D w widoku 3D (view3d.gd). Model to rig Tripo z `tools/prep_enemy3d.py` (art/enemy3d/<rodzaj>.glb); pozę liczymy
## co klatkę z nazwy animacji 2D (sleep / idle / walk / run / windup), tak jak arkusze HD były wypiekane w `concept/monster_tripo_bake.py` —
## te same pozy (kąty tułowia, kroki, ręce), tylko w czasie rzeczywistym na szkielecie Mixamo (dwukostkowe IK jak w `char3d.gd`).
## Trzosek (czworonóg) odtwarza klipy z pliku (ruch wilka Quaterniusa przeniesiony `tools/retarget_quad.py`: galop, chód, atak, trafienie, skok, śmierć);
## siad przy czekaniu i śnie składa kod (`_build_sit`). Oczy (żółto-pomarańczowe piksele tekstury) świecą emisją.
##
## Układ: Enemy3D (pozycja stóp, skala.x = ±1 odbicie) → pivot (skala dopasowana do rozmiaru sprite'a 2D) → model.
## Model w układzie Godota: +X to przód, Y w górę, Z do kamery (blenderowe −Y); stąd przeliczenia osi względem skryptu wypieku.

const TURN_TIME := 0.16                      ## s: obrót przy zmianie kierunku (jak Char3D.TURN_TIME)
const BODY_YAW := -22.0                      ## °: tułów zwrócony ku kamerze (jak Char3D.BODY_YAW)
const CharClips := preload("res://scripts/char_clips.gd")
const EnemyDefs := preload("res://scripts/enemy_defs.gd")
const Motion := preload("res://scripts/enemy_motion.gd")
const Climb := preload("res://scripts/stalker_climb.gd")
const IdleLife := preload("res://scripts/idle_life.gd")
const WolfMotion := preload("res://scripts/wolf_motion.gd")
const BlindMotion := preload("res://scripts/blind_motion.gd")
const VeinMotion := preload("res://scripts/vein_motion.gd")
const LeechMotion := preload("res://scripts/leech_motion.gd")
const BodyWounds := preload("res://scripts/body_wounds.gd")
const MoleSkin := preload("res://scripts/mole_skin.gd")
const VeinSkin := preload("res://scripts/vein_skin.gd")
const LeechSkin := preload("res://scripts/leech_skin.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const ModelData := preload("res://scripts/model_data.gd")
const Char3D := preload("res://scripts/char3d.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")
const DIR := "res://art/enemy3d/"
const PRE := "mixamorig_"
const BACK_LAMP_RANGE := 1.6               ## m: lampa górnicza na skorupie Łupacza oświetla tylko jego grzbiet i najbliższy chodnik
const BACK_LAMP_ENERGY := 0.7
const BACK_LAMP_FOG := 0.3                 ## z pełną energią we mgle lampa robiła brunatną plamę większą niż samo zwierzę
const BACK_LAMP_FADE := 0.95               ## s: rozbita lampa i lampa zabitego dogasa z migotaniem (do 1.7.1063 znikała w jednej klatce)
const BACK_LAMP_RISE := 0.4                ## s: płyta zadu odrosła — płomień rozpala się na nowo
const BACK_LAMP_BELLY := Vector3(0.0, 0.42, 0.62)   ## m: gdy leży na grzbiecie, lampa jest pod nim, więc światło wychodzi nad brzuch od strony kamery
const BACK_LAMP_BELLY_RANGE := 1.15       ## m: wyżej i dalej rzucało plamę na ścianę obok i za jej krawędź
const BACK_LAMP_BELLY_SIL := 0.12         ## i sam brzuch trochę jaśniejszy, zamiast jeszcze mocniejszej lampy
const BACK_LAMP_GROUND := 0.16            ## m nad gruntem: w chwycie zad siedzi w dołku, ale blask lampy z niego wychodzi
const BACK_LAMP_UP := 0.9                 ## o tyle mocniej (× energii) świeci wtedy: 2 s z brzuchem do góry to nagroda, więc ma być widać, gdzie strzelać
const BACK_LAMP_REAR := Vector3(0.75, 0.05, 0.6)    ## m (x — w stronę pyska): w zamachu światło obchodzi ciało, bo uniesiony brzuch był czarny
const PX := 1.8 / 22.0                     ## metrów na piksel świata (jak Level3D.PX)
## Ręce pod stropem (`ceiling`): wysoki wróg (Kapłan, 44 px) mieści się pod kładką, ale gest z rękami w górze sięga ~56 px. Cel dłoni
## schodzi pod strop nad jej kolumną: kość dłoni o tyle (m modelu) niżej, ile nad nią sięgają palce — dłoń w górze / dłoń w przód.
const CEIL_HAND_UP := 0.40
const CEIL_HAND_FWD := 0.12
const CEIL_HAND_R := 0.25                  ## m modelu: palce sięgają tyle w bok od kości dłoni — strop sprawdzamy też w sąsiednich kolumnach
const CEIL_PROBE := 80.0                   ## px: dalej nad stopami stropu nie szukamy (gest nie sięga)
const CEIL_PLATE := 4.0                    ## px: najgrubsza płyta pomostu (Level3D.DECK_H „=” 0,24 kafla) — ręka wyżej nad jej krawędzią przechodzi nad nią
## Świat wokół modelu (CLEARANCE_PLAN.md): dłonie, głowa i tasak nie wchodzą w ścianę (`wall`), wysoki wróg schyla się pod niskim stropem
## (`_squeeze_pose`). Stalker (SPEC `phase`) jako jedyny przenika przeszkody — bez tych ograniczeń, z krawędzią przenikania w shaderze;
## wyjątek to lita skała nad głową (SPEC `duck`).
const BLADE_SPIN := 2100.0                 ## °/s (`_ease_blade`): 35° na 1/60 s, najszybsze cięcie tasakiem ma 32°
const BLADE_LATE := 0.3                     ## s: dłużej ostrze nie szuka drogi wokół przeszkody (`_ease_blade`; w grze do 0,17 s) — idzie prosto
const WALL_RATE := 6.0                     ## 1/s (`_wall_step`)
const BLADE_SLACK := 0.3                   ## px: tyle ostrza tasaka może wejść w świat, zanim obrócimy je w dłoni (cel planu: ≤ 4 px)
const BLADE_HOLD := 1.6                     ## px: przy tylu dotychczasowe ułożenie zostaje, gdy następne wolne jest dalej niż 45° (oddech nie przerzuca tasaka pod kratą)
const SQUEEZE_LEAD := 0.25                 ## s: prześwit sprawdzamy na drodze, jaką ciało przejdzie w tym czasie — schyla się, zanim wejdzie
const SQUEEZE_RISE := 0.15                 ## s: wygładzenie powrotu prześwitu w górę (krawędź kraty bez drgań); w dół od razu (jest wyprzedzenie)
const SQUEEZE_GAP := 1.1                   ## px: tyle pod stropem zostaje wierzch otoczki skóry (otoczka to próbka siatki — w głębokim skłonie zaniża wierzch o ~1 px)
const SQUEEZE_GAIN := 0.8                  ## sprzężenie zwrotne: część nadmiaru wierzchu (otoczka po pozie kontra prześwit) poprawiana w klatce
const SQUEEZE_LEAN_MAX := 72.0             ## °: najgłębszy skłon
const SQUEEZE_DROP := 0.4                  ## część obniżenia brana z kolan (reszta ze skłonu)
const SQUEEZE_DROP_MAX := 0.42             ## część wysokości bioder: najgłębszy przysiad
const SQUEEZE_DROP_WALL := 0.6             ## …a ze ścianą tuż przed nim: skłon wkładałby głowę w ścianę, więc najpierw kolana i przysiad głębszy
const SQUEEZE_FRONT := 5.0                  ## px (SPEC `squeeze_ease`): schyla się już tyle przed krawędzią kładki — cios idzie pod nią i sięga gracza, który pod nią stoi
const SQUEEZE_BACK := 6.0                   ## px (SPEC `squeeze_ease`): tyle cofają się biodra w pełnym skłonie
const SQUEEZE_WALL := 27.0                  ## px (SPEC `squeeze_ease`): ściana wyżej niż tyle to brzeg kładki, pod którą się mieści (najniższa: 28 px)
const SQUEEZE_NEAR := 16.0                  ## px (SPEC `squeeze_ease`): na takiej drodze przed ścianą skłon przechodzi w głęboki przysiad
## Stalker pod litą skałą (SPEC `duck` = najwięcej px, STALKER_PLAN.md ST4.1, decyzja D3 a): opuszcza głowę i barki, gdy ich wierzch nie mieści
## się pod stropem. `ceiling` daje mu tylko bryły (stalker.gd `headroom_at`) — kładki, kraty i resztę ponad `duck` dalej przenika, a dłonie
## nad głową też.
const DUCK_GAP := 2.5                      ## px: tyle zostaje między czaszką i skałą (lico skały w obrazie wystaje z kafla)
const DUCK_W := 14.0                       ## 1/s: sprężyna krytyczna schylenia, bez odbicia — ok. 0,25 s do celu, tyle co wyprzedzenie SQUEEZE_LEAD
const DUCK_FRONT := 8.0                    ## px: głowa wystaje przed ciało, więc strop sprawdzamy i przed nim
const PHASE_COLS := 9                      ## Stalker: okno kafli wokół stóp dla krawędzi przenikania (kolumny, wiersze)
const PHASE_ROWS := 7
const PHASE_BAND := 0.15                   ## m: szerokość krawędzi przenikania (ciemnieje i rozpływa się w szumie)
const WING_HZ := 12.6                      ## Ćma: machnięcia skrzydeł na sekundę w locie (duże ćmy 8–20 Hz; 1.7.446: 14 → 12,6, tempo −10%)
const WING_HZ_FAST := 18.9                 ## …przy zapowiedzi, nurkowaniu i na szkle latarki (`_sp` ≠ 0)
const MOTH_LAMP := 2.6                     ## Ćma na szkle: siła światła latarki tuż przy szkle (`moth_lamp`); sama nie świeci

## fit: [„height" | „length", rozmiar w pikselach świata] — jak w wypieku; frame_h: wysokość ramki sprite'a (Skoczek wisi u jej góry);
## cycle: okres cyklu kroku (s); prof: profil pozy (jak PROF w wypieku); yaw: obrót modelu (stopnie), by przód patrzył w +X.
## no_shadow: model nie rzuca cienia (Ćma — rój małych siatek byłby rysowany w każdym przebiegu cieni).
## lod: `lod_bias` siatki; 0,5 — Ćma z odległości gry rysuje uproszczoną wersję z importu (944 z 1890 trójkątów), pełną dopiero w zbliżeniu i w 4K.
## idle: profil warstwy spoczynku (idle_life.gd, IDLE_PLAN.md warstwa A) — okres oddechu `breath` (s), tiki `tics`, odstępy `rate` [min, max] s.
## walk_clip: zestaw klipów chodu z char_clips.gd — „zombie" (powłóczysty krok) albo „human" (zwykły chód: Mimik udaje człowieka);
## bez tego klucza rodzaj chodzi pozą z kodu. attack_clip: zapowiedź i cios z klipu (zestaw musi je mieć), ręce wtedy z klipu.
const SPEC := {
	# `back_lamp` (1.7.682, zaktualizowane dla v3 w 1.7.864): lampa górnicza na tylnym zwalisku (Plate2, kość `Hips` — widoczna z obu boków);
	# świeci, dopóki płyta zadu (bit 2 maski `shell`) jest cała.
	# `ball` (L4): środek (x, y) i promień kłębka z ostatniej klatki klipu `curl` w metrach modelu (rig_lupacz.py „predator”, obwiednia siatki) —
	# wokół niego model obraca się w toczeniu; `belly_y`: połowa wysokości grzbietu — oś, wokół której przewraca się na plecy po zderzeniu.
	# Łupacz: 12 px na cykl przy 30 px/s. Osobne stęp i sus dobiera _burrow_stride.
	# AO (E6): ORM v3 ma AO ze źródła (`prep_lupacz_v3.py`), a albedo nie ma cienia we wnękach, więc `ao_strength` zostaje domyślne 1,0
	# (w snopie latarki wnęki ciemnieją o 4%, czernie bez zgniecenia).
	# Śmierć (BURROW_DEATH_TIP, `_pose_burrow_death`): `death_floor` — otoczka skóry gotowa przy budowie modelu, nie w klatce śmierci.
	# `back_lamp.sil` i `raw`: bez lampy ciało i odsłonięte mięso mają słabe światło własne (jak `sil` Ślepca), bo zwierzę znikało w mroku,
	# gdy gracz rozbił płytę zadu.
	"lupacz": {"fit": ["length", EnemyDefs.Mole.LENGTH_PX], "quad": true, "clips": true, "burrow_clips": true, "death_floor": true, "death_dur": 1.3,
		"cycle": 0.4, "eye_glow": 0.0, "flare": 0.55, "back_lamp": {"bone": "Hips", "at": Vector3(-0.26, 0.68, 0.0), "bare": Vector3(-0.26, 0.49, 0.0), "sil": 0.20, "raw": 0.13, "tint": Vector3(0.80, 0.80, 0.86)},
		# `wounds` (raport Lupacz-AAA etap 2): rany tylko w ciele i na mięsie po rozbitych płytach (`plates`), całe płyty dostają odprysk (mole_skin.gd).
		# `low`: poniżej 40% zdrowia zwiesza łeb, ciężko dyszy i paruje; `mouth`: koniec pyska (m modelu od kości głowy)
		"wounds": {"pinned": true, "ragged": true, "lip": true, "lift": 3.0, "plates": true, "r": 0.10, "grow": 0.45, "low": [0.15, 0.40], "breath": [1.0, 0.8], "drip": [0.8, 1.5, 1.4], "belly": 9.0, "bare": 6.0},
		"breath_fx": 0.6, "mouth": [0.20, -0.04],
		# `steps` (raport Lupacz-AAA etap 3): każda łapa osobno, w chwili postawienia z klipu (PAW_FALLS)
		"steps": {"claws": "lupacz_step", "paws": true, "db": -10.0, "run": 2.2, "dirt": [-2.5, 0.88], "water": [-9.0, 0.85]},
		"ball": Vector3(0.063, 0.555, 0.560), "belly_y": 0.49},
	# Chód z kodu (`gait: heavy`, `_heavy_gait`): ciężki, kołyszący krok goryli z wymachem długich rąk. Klip `zombie` dawał drobny
	# krok na palcach z głową opuszczoną pod barki (krótkie nogi Wołka). Cykl 0.62 s: podpora przesuwa stopę z prędkością ciała z DEFS.
	# Oczy: tekstura ma ledwie kilka ciepłych pikseli, więc maska HSV nie dawała zapowiedzi — świecą kulki przy kości głowy (`eye_lamp`:
	# emisja jak `eye_glow` + ciepłe światło w zapowiedzi). `flare`: ciepła obwódka ciała w ostatniej ćwiartce sekundy zapowiedzi.
	# `death_floor`: upadek opiera się na najniższym punkcie skóry (przewrót wokół stóp wbijał głowę i rogi w podłogę).
	# `heft` (ENEMY_POLISH_PLAN.md E7): ciężar przy ruszaniu i hamowaniu (`_heft_step`); Wołek 1,5 — najcięższy, a chodzi najwolniej (36 px/s:
	# przy 1,0 ledwie 1,5° w przód), Rzeźnik 1,0, Kapłan 0,6 (lżejszy, w szacie).
	"wolek": {"heft": 1.5, "fit": ["height", 32.0], "frame_h": 44.0, "cycle": 0.62, "prof": {"lean": 1.0, "lean_walk": 7.0}, "body_motion": true, "gait": "heavy", "clips": true, "clip_amp": 0.6, "stun": true,
		"sleep_pose": "knuckle",
		"idle": {"breath": 3.2, "tics": ["heave", "look"], "rate": [4.0, 9.0]},
		"eyes": true, "eye_off": [0.33, 0.118, 0.073], "eye_r": 0.028, "eye_lamp": true, "flare": 0.7,
		# `steps`: kroki z fazy kroku (postawienie stopy co pół cyklu) — dźwięk, pył i wstrząs (enemy_fx.gd `step`, raport Wolek-AAA S1/V3):
		# `db` głośność kroku, `pitch` wysokość, `thud` dB tąpnięcia ciężaru względem kroku. `breath_fx`: para z nozdrzy (`EnemyFx.breath`).
		"steps": {"db": -9.0, "pitch": 0.62, "thud": -3.0}, "breath_fx": true,
		# `skirt` (raport Wolek-AAA A4): przepaska na 8 łańcuchach `cloth_<i>` z `rig_secondary.py` (wcześniej sztywno z udami i biodrami).
		# Ciężka poszarpana skóra: sztywniejsza od szaty Kapłana, krótki koniec (płaty do połowy ud); kapsuły grube jak uda i łydki Wołka.
		"skirt": {"name": "cloth", "count": 8, "spring": [4.0, 0.25, 0.5, 0.12], "legs": [0.11, 0.09]},
		# `plant` (A4): klatka i brzuch osiadają przy postawieniu stopy — [szczyt opadu klatki °, ω 1/s, tłumienie ζ, udział dłoni w galopie].
		# Sprężyna z kodu (brzuch i futro karku nie mają kości: wagi płaszcza siedzą na barkach i ramionach, `rig_secondary.py`).
		"plant": [2.4, 15.0, 0.3, 0.5],
		# `hit_zones` (raport Wolek-AAA A6): strefa trafienia z serwera (`hit_zone` w kontrakcie widoku). `head`: [szarpnięcie głowy od źródła °,
		# skręt głowy °, udział tułowia]; `heavy` (śrut, szyna, wybuch, mocne ogłuszenie): [mnożnik reakcji tułowia i jej limitów, krok stopy
		# po stronie pchnięcia (m modelu), czas kroku s]. Bez stref sama sprężyna ×0,6 (`clip_amp`) była prawie niewidoczna.
		"hit_zones": {"head": [26.0, 11.0, 0.55], "heavy": [1.8, 0.24, 0.75]},
		# `wounds` (raport Wolek-AAA V1): rany na skórze w punktach trafień (`hit_at`), ciało jako pasek zdrowia. `r`: promień rany (m modelu),
		# `grow`: o ile rosną wszystkie rany przy zdrowiu 0; `low`: zdrowie (ułamek), od którego zaczyna się i w którym jest pełna zadyszka
		# (smoothstep od `low[1]` w dół do `low[0]`); `breath`: [dodatkowa głębokość oddechu klatki, dodatkowe tempo oddechu] przy pełnej zadyszce;
		# `drip`: spływ krwi w dół ciała z każdej rany — [najkrótszy, najdłuższy w promieniach rany, przyrost promieni/s]. Same plamy (r 0,034,
		# bez spływu) w grze czytały się jak cętki skóry Wołka.
		"wounds": {"r": 0.04, "grow": 0.7, "low": [0.15, 0.45], "breath": [1.6, 0.9], "drip": [1.6, 3.2, 1.7]},
		# `gallop` (raport Wolek-AAA A1): szarża to galop na kostkach jak u goryla zamiast truchtu w kucki — `cycle` px drogi na cykl
		# (2,75 cyklu/s przy pełnej szarży 122 px/s), `lean` stopni pochylenia, w którym dłonie sięgają gruntu; tory w `_gallop_params`.
		"gallop": {"cycle": 44.0, "lean": 42.0},
		"death": {"dir": -1.0, "lean": 2.0, "tilt": 89.0, "dur": 1.2, "hands": [0.22, 1.18, 0.86], "feet": [0.12, 0.04], "shift": 0.02, "straighten": 0.80, "toe": 22.0}, "death_floor": true},
	# Rzeźnik (F4e): model z osobnym tasakiem przypiętym do prawej dłoni (`tools/rig_trellis.py --attach`, art/enemy3d/rzeznik.glb)
	# Śmierć: domyślny przewrót (lean 32 + tilt 84) stawiał go na głowie ok. 1 m pod podłogą; teraz pada na twarz z prostymi nogami
	# i rozrzuconymi rękami (opuszczone pod klatkę podpierały go po przewrocie jak przy pompce).
	# `death_blade`: tasak (powierzchnia 1 siatki) wisi z dłoni ostrzem w dół i podpierał zwłoki na sztorc — w przewrocie
	# dłoń kładzie go płasko na ziemi w kierunku `dir` (układ wroga: +x przód, +z strona kamery).
	# v2 (ANIM_QUALITY_PLAN.md A6c): model z Meshy, pazury (`grip`: prawa dłoń zaciśnięta na rękojeści tasaka, `_curl_claws`), fartuch na
	# łuku 5 łańcuchów (`skirt`, `rig_secondary.py` kind `skirt` z `arc`) z kapsułami nóg, oczy z żarem jak u Wołka i Kapłana (koncept ma
	# pomarańczowe oczy) — dotąd w ciemności zapowiedź ciosu niosła sama sylwetka.
	# Krok (raport Rzeznik-AAA etap 2, 1.7.941): proceduralny ciężki chód `gait: heavy` z cyklem 0,40 s pod krótkie nogi (0,39×H)
	# i prędkość 60 px/s zastąpił dawny ludzki klip `walk_clip: human` — poślizg stopy 0,01 zamiast 0,08, bez wejścia butem w ścianę 14 px.
	# Chwyt (1.7.811): rękojeść na osi kości `RightGrip` z `rig_trellis.py --attach`, pazury prawej dłoni zgięte do styku z nią (`_fit_grip`);
	# `death_blade.rest_dir` — kierunek ostrza w spoczynku sprzed tej zmiany, pod który ułożono klipy i zamach (`_aim_blade`).
	"rzeznik": {"ao_strength": 0.5, "heft": 1.0, "skirt": {"name": "apron", "count": 5, "spring": [3.5, 0.2, 0.5, 0.2], "legs": [0.11, 0.08], "fold": "out"}, "grip": "Right",
		"eyes": true, "eye_off": [0.320, 0.132, 0.06], "eye_r": 0.016, "eye_lamp": true, "lamp_glow": 1.4,
		# Etap 4 (raport Rzeznik-AAA V1–V4): światło oczu tylko na ciało i graczy (`eye_light_layers`), bez mgły. Zasięg jak dotąd 2,6 m: tasak nad głową jest do 2,1 m od lampy, a z 1,35 m znikał w ciemności razem z zapowiedzią. Do 1.7.956 lampa paliła też las i mgłę
		# i paliło pomarańczową kulę na lesie; obwódka o połowę słabsza (0,6 z bloomem zalewało ciało żółcią); rany przypięte do kości, poza tasakiem
		# (`_wound_mats`); para z ust, w ryku i przy niskim zdrowiu gęstsza (ROAR_PUFFS, `wounds.low`)
		"flare": 0.30, "back_faces": true, "eye_light": {"range": 2.6, "energy": 2.4, "atten": 0.9, "fog": 0.0, "at": [0.28, -0.05, 0.30]},
		# `chain_uv` — kafel stali łańcuchów w atlasie (`rzeznik_chains.py` TILE): ogniwa to ozdoba, więc nie biorą ran
		"chain_uv": Rect2(187.0 / 2048.0, 1329.0 / 2048.0, 176.0 / 2048.0, 176.0 / 2048.0),
		# `hull` — otoczka ciała z pliku (`tools/bake_enemy_hull.gd`), a nie z siatki: zwłoki i schylanie liczą się na niej, więc zmiana wyglądu
		# siatki nie zmienia ruchu. Zapisana z modelu Etapu 5 (ten sam szkielet); ponowny zapis tylko przy nowym szkielecie albo kształcie ciała
		"hull": "res://art/enemy3d/rzeznik_hull.json",
		"wounds": {"pinned": true, "skinned": true, "r": 0.05, "grow": 0.35, "low": [0.15, 0.40], "breath": [1.2, 0.8], "drip": [1.8, 3.4, 1.4]}, "breath_fx": 1.2, "mouth": [0.39, 0.0],
		"squeeze_arms": true, "squeeze_ease": 40.0,
		# Etap 2 (raport Rzeznik-AAA A2/L3): proceduralny ciężki chód (`gait: heavy`, cykl 0,40 s pod krótkie nogi 0,39×H przy 60 px/s —
		# poślizg stopy 0,023 < 0,03 w 30/60/120 kl./s i brak wejścia butem w ścianę 14 px; dłonie wyżej i na zewnątrz przez `gait_hand`,
		# żeby tasak nie wchodził w fartuch ani podłogę), osiadanie klatki `plant` i kroki `steps` (EnemyFx.step).
		"fit": ["height", 44.0], "frame_h": 58.0, "cycle": 0.40, "gait": "heavy", "gait_hand": Vector3(0.06, -0.02, 0.04), "gait_hand_amp": 0.28,
		"steps": {"db": -7.5, "pitch": 0.54, "thud": -1.5}, "fall_snd": ["rzeznik_fall", 2, -5.0, 1.0], "plant": [2.2, 15.0, 0.3, 0.0],
		# Etap 3 (raport Rzeznik-AAA A5): strefy trafień — kula w głowę odrzuca czaszkę przy sztywnym tułowiu, śrut/wybuch robi ciężki krok w tył
		"hit_zones": {"head": [22.0, 10.0, 0.50], "heavy": [1.65, 0.22, 0.70]},
		"prof": {"windup": "cleave", "lean": 2.0, "lean_walk": 5.0}, "body_motion": true, "eye_glow": 0.0, "attack_kind": "cleave", "clips": true, "clip_amp": 0.6, "stun": true,
		"sleep_pose": "crouch",
		"idle": {"breath": 3.0, "tics": ["heave", "look", "twitch"], "rate": [4.0, 9.0]},
		"death": {"dir": -1.0, "lean": 0.0, "tilt": 82.0, "dur": 1.2, "hands": [0.2, 1.0, 0.7], "hand_near": [0.20, 0.70, 0.55, 0.40], "back": 0.60, "feet": [-0.10, -0.25], "shift": 0.10, "straighten": 1.0}, "death_floor": true, "death_blade": {"surface": 1, "dir": [1.0, -0.5, 0.5], "rest_lean": 32.0, "sleep_dir": [1.0, 0.0, 0.25], "stun_dir": [0.55, -0.82, 0.08], "charge_dir": [-0.84, -0.52, 0.14], "wall_dir": [0.70, 0.70, 0.08], "skid_dir": [-0.88, -0.44, 0.16], "face": 0.35, "rest_dir": [0.743, -0.668, -0.035]}},
	# Ślepiec v2 (ANIM_QUALITY_PLAN.md A6e): koncept Flux → model z Meshy, stawy z auto-rigu Meshy, wagi i 16 kości pazurów z
	# `tools/rig_trellis.py --joints --claws`. `eye_glow` 0: jest ślepy — puste oczodoły, a maska ciepłych pikseli zapalała żółtawe zęby.
	# Krok (ENEMY_POLISH_PLAN.md E4): `tempo` — tempo i długość kroku z klipu `zombie_walk` (`_clip_cycle_px`); dawny cykl 1,0 s przy 70 px/s
	# kazał stopie podporowej sunąć z 74% prędkości ciała. `lunge_pose`: szarża `Ai.LUNGE` (168 px/s) to osobna poza z liniową podporą
	# (`_charge_step`, pół wykroku = 0,85 długości nogi) zamiast przyspieszonego marszu.
	# Łachman na barkach (E7): dół płachty na plecach i płaty po bokach na pięciu łańcuchach `rag_<i>` od Spine2 (`rig_secondary.py`
	# kind `strands`), kapsuły od bioder po kark (`spring_caps`) trzymają je na plecach, a płaszczyzna `spring_back` nie wpuszcza ich na przód ciała.
	# Sprężyna słaba (0,6), ciężar duży (4): łachman kładzie się na plecach. Do 1.7.970 (5 / 0,5) wracał do pozy z modelu, wyprostowanej, więc
	# u zgarbionego sterczał w tył, w szarży do 77° od pleców (raport Slepiec-AAA W1).
	# `crash`: poza po uderzeniu w ścianę (`_sp` 4, `_crash_pose`); `gait_vary`: faza kroku z ziarna wroga (para nie idzie krok w krok);
	# `backs`: krok w tył, gdy odsuwa się od gracza przodem do niego (enemy_blind.gd `before_slide`). `lanes`: dwóch wędrowców Dyrektora staje
	# przy graczu w tym samym x, więc każdy ma swój pas w głębi z numeru węzła, zamiast stać jeden w drugim (A6). Tylko obraz.
	# `one_step`: na postoju i w zamachu w powietrzu jest najwyżej jedna stopa, a poprawka podeszwy i uskok gruntu zmieniają tylko wysokość
	# kotwicy. Bez tego po szarży odrywał obie naraz, a stojąca stopa przeskakiwała po ziemi do 2,5 px w klatce.
	# `hears`: nasłuch, zapowiedź szarży i pobudka w ciele (blind_motion.gd). Zwrot 0,30 s z głową przodem i krokami (`turn_ahead`: części czasu obrotu,
	# w których dochodzą głowa i barki), w zapowiedzi szarży 0,20 s, w zamachu i szarży dalej 0,16 s. Kroki kończą się razem z obrotem.
	# `stand`: strona → fazy klipu chodu (0–1), w których stopa niesie ciężar (`_stand_k`): klip trzyma ją wtedy 2–6 cm nad ziemią.
	"slepiec": {"ao_strength": 0.5, "body_motion": true, "flare": 0.34, "wet": [0.74, 0.30, 0.8, 1.2], "sheen": 0.026, "sil": 0.15,
		"wounds": {"pinned": true, "flexed": true, "tight": 12.0, "arms": 1.0, "core": true, "step": 1, "ragged": true, "pale": true, "skull": 0.30, "skull_r": 0.8, "r": 0.055, "grow": 0.3, "drip": [1.4, 2.4, 1.4]}, "claw_gore": [0.13, 0.16, 0.19],
		"steps": {"claws": "slepiec_step", "contact": true, "even": true, "db": 0.0, "run": 3.0, "dirt": [-2.0, 0.92], "water": [-8.0, 0.95]}, "crash": true, "gait_vary": true, "backs": true, "one_step": true,
		"hears": true, "turn_time": 0.30, "turn_lead": 0.35, "turn_step": 0.08, "turn_ahead": [0.35, 0.85], "stand": {"Right": [0.42, 0.12], "Left": [0.91, 0.57]},
		"lanes": {"z": [0.3, 0.02, 0.58], "bite": 0.3, "circle": 0.3, "post": 0.3, "deck": 0.3, "trench": 0.3},
		"springs": [["rag_1_1", "rag_1_2", 0.6, 0.4, 4.0, 0.14], ["rag_2_1", "rag_2_2", 0.6, 0.4, 4.0, 0.14], ["rag_3_1", "rag_3_2", 0.6, 0.4, 4.0, 0.14],
			["rag_4_1", "rag_4_2", 0.6, 0.4, 4.0, 0.14], ["rag_5_1", "rag_5_2", 0.6, 0.4, 4.0, 0.14]],
		"spring_caps": [["Hips", "Spine", 0.10], ["Spine", "Spine2", 0.085], ["Spine2", "Neck", 0.09]], "spring_back": ["Spine1", -0.06], "fit": ["height", 27.0], "frame_h": 32.0, "cycle": 1.0, "tempo": [0.9, 0.15, 0.7, 3.2, 0.7, 1.4], "lunge_pose": 0.62, "claw_stop": 2.0, "hit_amp": 1.15, "hit_zones": {"head": [48.0, 16.0, 0.6], "heavy": [1.5, 0.16, 0.6]}, "prof": {"hy": 0.50, "hz": 0.35, "windup": "claw", "hunch": 18.0, "crouch": 0.10}, "clips": true, "attack_kind": "claw", "walk_clip": "zombie", "eye_glow": 0.0,
		"sleep_pose": "crouch",
		"idle": {"breath": 2.2, "tics": ["jerk", "shudder", "twitch", "look"], "rate": [2.5, 7.0]},
		"death": {"dir": 1.0, "lean": -8.0, "dur": 0.95, "tilt": 86.0}, "death_floor": true},
	# Podsłuchacz v2 (ANIM_QUALITY_PLAN.md A6f): koncept Flux → model z Meshy, stawy z auto-rigu Meshy, wagi i 16 kości pazurów z
	# `tools/rig_trellis.py --joints --claws`. Bez `hunch`: stary model też stał prosto (biodra i głowa w jednej pionie).
	# Oczy (ENEMY_POLISH_PLAN.md E2): żar w głębi pustych oczodołów czaszki (zbliżenia z markerami w pozie spoczynkowej), jasność jak u Kapłana.
	# Uszy (ENEMY_POLISH_PLAN.md E7): płaty nietoperza na łańcuchach `ear_1` / `ear_2` od kości głowy (`rig_secondary.py` kind `strands`) —
	# sztywne jak chrząstka (25 / 0,6: w zwrocie o 180° w 0,16 s odchylają się o ok. 17°, przy 6 / 0,4 — 44°), drgają przy kroku, zwrocie
	# i krzyku; dotąd miały 15–20% wag barków i szły za uniesionymi rękami.
	# Sen (E7): `sleep_pose` `listen` — przysiad z głową uniesioną i przechyloną ku barkowi, jedno ucho w górę (dotąd spał na stojąco).
	"podsluchacz": {"ao_strength": 0.65, "body_motion": true, "flare": 0.55, "fit": ["height", 34.0], "frame_h": 40.0, "cycle": 1.0,
		"springs": [["ear_1_1", "ear_1_2", 25.0, 0.6, 0.15, 0.06], ["ear_2_1", "ear_2_2", 25.0, 0.6, 0.15, 0.06]],
		"eyes": true, "eye_off": [0.255, 0.105, 0.057], "eye_r": 0.016, "eye_lamp": true, "eye_glow": 0.0, "lamp_glow": 1.4,      # maska ciepłych pikseli zapalała kropki na skórze
		"eye_light": {"range": 0.95, "energy": 2.4, "atten": 0.8, "fog": 0.0, "at": [0.20, -0.05, 0.24], "floor": 0.35},
		# `watch_roll` — ° przechyłu głowy w czuwaniu (bliższe kamerze ucho wyżej), `sil` — sylwetka w mroku, gaśnie po śmierci
		"watch_roll": 18.0, "sil": 0.09, "squeeze_hands": true,
		# Nasłuch (raport Podsluchacz-AAA, etap 2): `ears` — korzenie łańcuchów uszu (`_hark_step`, `_hark_pose`). Zwrot prowadzi głowa, za nią barki
		# i biodra, stopy przestępują także w zapowiedzi.
		"ears": ["ear_1_1", "ear_2_1"], "turn_time": 0.30, "turn_lead": 0.35, "turn_step": 0.14, "turn_windup": true,
		# `shout` — krzyk bez zdarzenia ciosu (dołączający w środku krzyku) wchodzi od razu w pozę krzyku ([s klipu, s: trzyma do końca pola]); `hit_zones` (etap 3) jak u Wołka
		"shout": [0.35, 1.33], "hit_zones": {"head": [24.0, 13.0, 0.5], "heavy": [1.5, 0.16, 0.6]},
		# etap 4: rany przypięte do kości (atlas ma 790 drobnych wysp); trafienie w pole ochronne ran nie zostawia (`track_hits`)
		# `spare` — ręce i uszy ustępują tułowiowi, głowie i nogom: wiszą przed ciałem albo za plecami, a kula idzie w ciało (`_skin_spot`).
		# Rana trzyma się skóry wszystkimi wagami, bo na szyi, barkach i przy uszach ciągnie ją kilka kości naraz (czaszka od 1.7.1026 idzie cała za głową)
		"wounds": {"pinned": true, "r": 0.056, "grow": 0.35, "drip": [1.3, 2.3, 1.6], "lift": 3.0,
			"spare": ["Arm", "Hand", "Claw", "ear_"], "apart": ["ear_"]},
		"prof": {"lean": 4.0, "lean_walk": 6.0, "hy": 0.42, "hz": 0.55, "sleep_lean": 14.0, "windup": "point"}, "clips": true, "attack_kind": "scream", "walk_clip": "zombie",
		# `wake` — wstaje z przysiadu tyle, ile się otrząsa w symulacji (`enemy_listener.gd` GROGGY); we śnie oczy ledwo się tlą (`eyes`), zapalają się pierwsze
		"sleep_pose": "listen", "wake": {"dur": 0.7, "eyes": 0.12},
		"idle": {"tics": ["look", "jerk", "twitch"], "rate": [3.0, 8.0]},
		"death": {"dir": 1.0, "lean": -4.0, "dur": 1.0, "tilt": 88.0}, "death_floor": true},
	# Kapłan (F4e): model z Meshy (image-to-3D, A6c), stawy z auto-rigu Meshy, wagi i pazury z `tools/rig_trellis.py --joints --claws` (art/enemy3d/kaplan.glb). Chód `human`, cykl 0,75 s: klip `zombie` z cyklem 1,0 s przy 42 px/s
	# wlókł prawą stopę po ziemi przez ponad połowę cyklu (1,27 m), a sylwetka przysiadała w wykroku (ELITE_PLACEMENT_PLAN.md K1).
	# Oczy (`eye_lamp`) i obwódka (`flare`): w ciemności sama sylwetka z zapowiedzią ginie, więc gest musi być widoczny także bez latarki (K4).
	# `eye_glow` 0 (ENEMY_POLISH_PLAN.md E2): maska ciepłych pikseli zapalała czaszki przy pasie — świecą tylko kulki oczu (`lamp_glow`).
	# `springs` (ANIM_QUALITY_PLAN.md A6b): łańcuchy kości luźnych części z `tools/rig_secondary.py` — czaszka i kość na sznurkach u pasa,
	# [korzeń, koniec, sztywność, opór, grawitacja, długość końca w m modelu] dla SpringBoneSimulator3D (`_add_springs`). `skirt`: pierścień
	# `count` łańcuchów dołu szaty `<name>_<i>_1..2` (A6c, `rig_secondary.py` kind `skirt`) z ustawieniami `spring`; `legs`: promień kapsuł
	# na udach i goleniach [udo, goleń] w m modelu — nogi w kroku odpychają szatę zamiast przez nią przechodzić.
	# Przegląd ruchu 2026-12-18: `wake` (E3), `turn_*` (E4), `track` i `awake_tics` (E5) opisane przy swoim kodzie; `clasp` — dłonie złożone
	# [x od bioder, wysokość, rozstaw] w m modelu (`_biped_params`), `gesture_in` s wejścia gestu (`_advance_motion`), `hit_amp` — siła reakcji na trafienie, `death`: `knees` część upadku do
	# klęku, `kpole` kierunek kolan w klęku, `start` / `contact` początek przewrotu i przejęcie ciężaru przez tułów (części czasu `dur`).
	# Raport Kaplan-AAA etap 1: `eye_light` tylko na ciało i graczy, bez mgły — z domyślnej lampy (2,6 m, mgła) w każdej zapowiedzi świeciły na czerwono
	# słupy, belki i grunt. Zasięg do uniesionych dłoni, `floor` — czytelny od pierwszej chwili zapowiedzi. `corpse_hold`: s leżenia widocznych zwłok (view3d.gd)
	"kaplan": {"eye_light": {"range": 2.8, "energy": 3.4, "atten": 0.8, "fog": 0.0, "at": [0.24, 0.08, 0.32], "floor": 0.8},
		# etap 2: `gesture_eyes` — oczy w geście [mnożnik, barwa]: krzyk pali na czerwono, przy wezwaniu przygasają na rzecz dłoni; `hand_light` — światło
		# z dłoni: zimne w wezwaniu, zielone w leczeniu; `no_flare` — klipy bez obwódki ciosu, bo nikogo nie ranią
		"gesture_eyes": {"ritual": [1.25, Color(1.0, 0.16, 0.05)], "summon": [0.3, Color(1.0, 0.45, 0.15)]}, "no_flare": ["summon", "summon_break", "mend"],
		"hand_light": {"range": 2.4, "energy": 3.0, "cold": Color(0.60, 0.80, 1.0), "heal": Color(0.34, 1.0, 0.48)},
		# etap 3: rany w ciele i w szacie (`cloth`, `body_wounds.gd`), nigdy na ozdobach (`skip`: kości z wagami tych kości, `skip_ball`: kula na piersi, środek i promień, `face`: tak daleko, m modelu, szuka trójkąta na torze kuli — `_face_spot`); wilgotna skóra przy matowej
		# szacie z mapy `enemy_skin.py: paint_robe`; `hit_zones` jak u Wołka i Rzeźnika, bez zmiany obrażeń i ogłuszenia
		"wounds": {"pinned": true, "skinned": true, "ragged": true, "cloth": true, "skip": ["skull_", "bone_"], "skip_ball": [Vector3(0.120, 1.3707, -0.0065), 0.0440], "flexed": true, "tight": 30.0, "face": 0.10, "step": 2, "r": 0.05, "grow": 0.35, "low": [0.15, 0.40], "breath": [1.0, 0.7], "drip": [1.6, 3.0, 1.2]},
		"hit_zones": {"head": [26.0, 14.0, 0.50], "heavy": [1.5, 0.16, 0.60]}, "wet": [0.55, 0.32, 0.8, 1.2], "sheen": 0.022,
		"steps": {"claws": "kaplan_step", "calm": true, "contact": true, "even": true, "db": 0.0, "dirt": [-2.0, 0.92], "water": [-8.0, 0.88]},      # etap 4: bosa stopa, szata i kości, bez hałasu w NoiseMgr
		"back_faces": true, "corpse_hold": 6.0, "ao_strength": 0.45, "heft": 0.6, "body_motion": true, "springs": [["skull_1", "skull_2", 1.0, 0.2, 1.0, 0.095], ["bone_1", "bone_2", 1.0, 0.2, 1.0, 0.12]],
		"skirt": {"name": "hem", "count": 8, "spring": [3.0, 0.1, 0.5, 0.23], "legs": [0.05, 0.045]},
		"fit": ["height", 44.0], "frame_h": 52.0, "cycle": 0.75, "eyes": true, "eye_off": [0.182, 0.132, 0.04], "eye_r": 0.013, "eye_lamp": true, "flare": 0.32,
		"eye_glow": 0.0, "lamp_glow": 1.4,
		"prof": {"lean": 4.0, "lean_walk": 6.0, "hy": 0.42, "hz": 0.55, "sleep_lean": 14.0, "windup": "point"}, "clips": true, "attack_kind": "scream", "walk_clip": "human",
		"sleep_pose": "kneel", "wake": {"dur": 1.0, "eyes": 0.5}, "turn_time": 0.45, "turn_lead": 0.35, "turn_step": 0.2, "turn_windup": true,
		"idle": {"breath": 2.8, "tics": ["nod", "look"], "rate": [4.0, 10.0], "awake_tics": ["tilt", "twitch"]}, "track": [40.0, 14.0, 55.0, 30.0],
		"death": {"dir": 1.0, "lean": -4.0, "dur": 1.3, "tilt": 88.0, "start": 0.46, "contact": 0.80, "knees": 0.5, "feet": [-0.20, -0.26],
			"kpole": Vector3(1.0, -0.3, 0.0)}, "death_floor": true, "hit_amp": 1.4, "clasp": [0.26, 1.16, 0.06], "gesture_in": 0.25},
	# Stalker v2 (ANIM_QUALITY_PLAN.md A6g): koncept Flux → model z Meshy, stawy z auto-rigu Meshy, wagi i 20 kości pazurów (5 palców, `--claw-min=0.03`)
	# z `tools/rig_trellis.py --joints --claws`. Stary model miał w siatce stopy 0,29 m za biodrami (całe ciało ok. 9° w przód) i ugięte kolana;
	# nowy stoi prosto, więc pochylenie i przysiad daje profil `hunch` / `crouch`.
	# `phase` (CLEARANCE_PLAN.md D3): jako jedyny przenika kładki, kraty i ściany — pełny gest, bez rąk pod stropem i cofania sprzed ściany;
	# za przeszkodą ciemnieje i rozpływa się w szumie (`PHASE_FN`, `_phase_update`). Od 1.7.904 (STALKER_PLAN.md ST4): `duck` — pod litą skałą
	# schyla się najwyżej o tyle px (`_duck_amount`), `gaze` — twarz trzyma cel (`_gaze_head`), `tempo_lurk` — krok w czatowaniu, szukaniu
	# i odejściu (`_lurk_pose`).
	# Oczy (ENEMY_POLISH_PLAN.md E2, GDD §8.5): czerwone jak w koncepcie A6g, w oczodołach modelu v2; jasność `eye_a` ze `stalker.gd`
	# (`eye_fade`: moc ∝ `eye_a`, liczona lokalnie od własnego gracza), a przy `mod.a` = 0 ciało jest ukryte — z daleka same oczy
	# Krok (E4): `tempo` z klipu `zombie_walk` — w pościgu (88 px/s) i podchodzeniu (55 px/s) stopa w podporze stoi; dawny cykl 1,1 s
	# przy prędkości odniesienia 95 px/s (Stalker nie ma wpisu w DEFS) dawał 64% poślizgu.
	# Włosy i przepaska (E7): płat włosów za plecami na trzech łańcuchach `hair_<i>` (po 4 człony) od kości głowy, przepaska na pierścieniu 6
	# łańcuchów `cloth_<i>` z bioder (`rig_secondary.py` kind `strands` i `skirt`). Włosy miały ok. 50% wag rąk z auto-wag i unosiły się z rękami
	# w zamachu. Kapsuły tułowia (`spring_caps`, promień = skóra pleców + 0,005 m) i nóg (`skirt.legs`) — włosy nie wchodzą w plecy w garbie.
	# Pasma `lock_<i>` (ST3, `rig_secondary.py` `LOOSE`): od skroni na klatkę, też od głowy — w klęku i w ukłonie wiszą wokół twarzy. Dawniej
	# miały wagi barków i ciągnęły się między głową a uniesioną ręką.
	# Sprężyny liczą w świecie, więc opór działa jak wiatr przy stałej prędkości: przy sztywności 1,5 włosy w pościgu (88 px/s) odginały się
	# o 40° (60 kl./s), przepaska 8 / 0,3 ok. 23° (test_enemy_springs.gd). Włosy: 20 / 0,6 z grawitacją 2 (ST3) to długie, ciężkie, mokre pasma;
	# przy 6 / 0,4 szarpnięcie głową raz na krok biegło po nich jak po bacie — człony łamały się do 79°, a końce leciały 0,4 m nad biodra.
	# Zapowiedzi (STALKER_PLAN.md ST1, decyzja D1 a): rany `wounds` z czarnej mazi zasklepiają się w `heal` s, każda kula to słaby odrzut sprężyny
	# (`hit_amp` 0,45 — masa, nie ból), `react` — odrzut, wabik, światło i naparcie z liczników kontraktu (`_react_info`), `eye_light` —
	# czerwone światło oczu w zapowiedzi, rośnie razem z nią: przed twarzą i bliżej kamery (`at` m: w przód, w górę, ku kamerze), zasięg 2,6 m
	# obejmuje uniesione dłonie (1,6–1,9 m od oczu, ciało ma 4,4 m), a łagodny spadek `atten` trzyma twarz najjaśniejszą. Świeci tylko na
	# Stalkera i graczy (`eye_light_layers`): graczowi w zasięgu czerwienieje hełm i ramiona, a ściana zostaje ciemna. `fog` 0: mgła
	# wolumetryczna nie zna masek warstw i rysowała czerwoną aureolę obok twarzy, przy nogach gracza (do 1.7.896 wyglądała jak interfejs).
	# ST2 (1.7.898): `rim` — siła blasku krawędzi w mroku (VEIL_LIGHT). `steps`: krok z kontaktu stopy (`EnemyFx.tread`), nie z drogi co 26 px:
	# `voice` głos stwora, `ground` dB odgłosu podłoża względem niego, `drag` ułamek cyklu, w którym ciągnięta prawa stopa zaczyna szurać
	# (klip `zombie_walk`: lewa staje na początku cyklu, prawa w połowie, prawa sunie po ziemi od 0,12 do 0,27 cyklu). Głośność daje `tread`.
	# ST5 (1.7.905): `wet` — warstwa wody na skórze (WET_*): siła, szorstkość, udział wypukłości, rozmycie normalnych w mipach. `wet_fx` (stalker_wet.gd):
	# skąd kapie woda (`tips`: końce pasm i pazurów), kącik ust i środek poduszki stopy — kość i punkt w jej układzie, z siatki GLB.
	"stalker": {"ao_strength": 0.6, "body_motion": true, "flare": 0.18, "phase": true, "fit": ["height", 54.0], "frame_h": 60.0, "cycle": 1.1, "tempo": [0.95, 0.13, 0.7, 2.8, 0.65, 1.2],
		"tempo_lurk": [0.42, 0.12, 0.5, 2.0, 0.8, 1.5], "plant": [1.8, 16.0, 0.35, 0.5], "gaze": [70.0, 62.0, 48.0], "duck": 10.0,
		"wounds": {"r": 0.04, "heal": 1.3, "goo": true, "drip": [0.9, 1.8, 1.3]}, "hit_amp": 0.45, "react": true, "climbs": true,
		"eye_light": {"range": 2.6, "energy": 2.4, "atten": 0.8, "fog": 0.0, "at": [0.15, 0.15, 0.35]}, "rim": 0.05, "wet": [1.3, 0.22, 0.8, 1.4],
		"wet_fx": {"tips": [["hair_3_4", 0.016, 0.371, -0.008], ["hair_3_4", 0.115, 0.501, -0.136], ["hair_1_3", 0.067, 0.142, 0.025],
			["lock_1_2", -0.002, 0.2, -0.001], ["lock_2_2", -0.025, 0.169, 0.0], ["LeftClaw1_2", 0.001, 0.071, 0.0], ["LeftClaw3_2", 0.0, 0.06, 0.0],
			["RightClaw1_2", 0.002, 0.068, -0.002], ["RightClaw3_2", 0.002, 0.058, -0.003]],
			"mouth": ["Head", 0.114, 0.018, 0.01], "sole": [["LeftToeBase", -0.019, 0.03, -0.021], ["RightToeBase", 0.016, 0.039, -0.023]]},
		"steps": {"voice": "stalker_step", "db": -8.0, "pitch": 0.86, "ground": 2.0, "drag": 0.12},
		"springs": [["hair_1_1", "hair_1_4", 20.0, 0.6, 2.0, 0.36], ["hair_2_1", "hair_2_4", 20.0, 0.6, 2.0, 0.36], ["hair_3_1", "hair_3_4", 20.0, 0.6, 2.0, 0.36],
			["lock_1_1", "lock_1_2", 6.0, 0.4, 0.6, 0.1], ["lock_2_1", "lock_2_2", 6.0, 0.4, 0.6, 0.1]],
		"drape": {"hair": ["Spine2", "Spine1", "Hips", ""], "lock": ["", ""]},
		"skirt": {"name": "cloth", "count": 6, "spring": [8.0, 0.3, 0.5, 0.1], "legs": [0.05, 0.045]},
		"spring_caps": [["Hips", "Spine1", 0.095], ["Spine1", "Neck", 0.095]],
		"eyes": true, "eye_off": [0.141, 0.111, 0.037], "eye_r": 0.012, "eye_lamp": true, "eye_fade": true, "eye_color": [1.0, 0.1, 0.05],
		"prof": {"lean": 5.0, "lean_walk": 8.0, "hy": 0.42, "hz": 0.62, "stride": 0.28, "windup": "reach", "hunch": 9.0, "crouch": 0.06}, "clips": true, "attack_kind": "grab", "walk_clip": "zombie",
		"idle": {"breath": 2.8, "tics": ["jerk", "shudder"], "rate": [4.0, 10.0]}, "immortal": true},
	# Oczy pełzaczy i Trzoska (ENEMY_POLISH_PLAN.md E2): kulki `eye_lamp` jak u Kapłana — rozbłysk i światło z pyska w zapowiedzi. Skoczek i Trzosek
	# na żółtych oczach z tekstury (skupiska tekseli maski oka → trójkąt UV → punkt w pozie spoczynkowej), Żerca w ciemnych migdałach oczu;
	# czwarta liczba `eye_off` — środek między oczami w bok od kości (głowy modeli nie leżą na osi kości). Żerca i Trzosek mają `eye_glow` 0:
	# maska HSV zapalała sznur między udami Żercy i bark Trzoska, więc świecą same kulki (`lamp_glow`).
	# Skoczek (raport Skoczek-AAA V2): bez `eye_light` brał zasięg Wołka (2,6 m) z mgłą — w locie i w każdej zapowiedzi palił ciało i 2,6 m
	# podłogi na pomarańczowo. Teraz krótkie światło tylko na ciało i graczy (`eye_light_layers`), w locie bez lampy — tylko błysk przy puszczeniu stropu (`DROP_FLASH`)
	# Zwis (etap 1, A1, V3, L6): `ceiling_grip` — dłonie i stopy na spodzie stropu (`_ceiling_grip`), oddech, przełożenia łap z pyłem i zgrzytem
	# w poruszeniu, krople z pyska, połysk oczu w pobliżu snopu latarki; `hang_h` px od stropu do punktu symulacji (do 1.7.924 model wisiał
	# o `frame_h` wyżej i do połowy chował się w stropie); `track` — głowa za graczem w poruszeniu (enemy_ambusher.gd `view_extra`)
	# Walka (etap 2, A2): `land_k` — ugięcie na czterech łapach po lądowaniu (× klucz `landing`), spadek spod stropu z łapami szeroko (`_drop_fall`),
	# skok pod strop (`climb`) obraca go do góry nogami już w locie
	# Głos i trafienia (etap 3, S1, S3, A4): `steps.claws` — szybki, suchy stukot pazurów w biegu (EnemyFx.claws, bez wstrząsu), `steps.land` —
	# chrzęst pazurów przy każdym lądowaniu (spadek, doskok, odskok; zdarzenie `claws_land`), `limb_jerk` — szarpnięcie łap po stronie trafienia
	# (z przodu dłonie, z tyłu stopy; ułamki zasięgu łapy, s, × przy ciężkim), `wounds.pinned` — rany przypięte do kości jak u Trzoska
	"skoczek": {"ao_strength": 0.4, "flare": 0.58, "eye_light": {"range": 0.85, "energy": 2.4, "atten": 0.8, "fog": 0.0, "at": [0.22, -0.06, 0.24]},
		"fit": ["height", 17.0], "frame_h": 26.0, "cycle": 0.5, "crawler": true, "clips": true, "death_floor": true,
		"eyes": true, "eye_off": [0.112, 0.088, 0.049, 0.017], "eye_r": 0.011, "eye_lamp": true,
		"ceiling_grip": true, "hang_h": 14.0, "track": [0.0, 0.0, 50.0, 50.0], "land_k": 1.8,
		"steps": {"claws": "skoczek_step", "land": "skoczek_land", "db": -5.0, "pitch": 1.0, "land_db": -5.0},
		"hit_amp": 1.4, "hit_zones": {"heavy": [1.4, 0.0, 0.0]}, "limb_jerk": {"back": 0.3, "lift": 0.22, "dur": 0.28, "heavy": 1.6, "deg": 30.0},
		"wounds": {"pinned": true, "r": 0.06, "grow": 0.3, "drip": [1.4, 2.4, 1.6]}},
	# Żerca v2 (ANIM_QUALITY_PLAN.md A6d): model z Meshy (image-to-3D), stawy z auto-rigu Meshy, wagi i 16 kości pazurów z
	# `tools/rig_trellis.py --preset=crawler --joints --claws` (art/enemy3d/zerca.glb); pazury zgina `_pose_crawler` przez `_curl_claws`
	# Światło oczu jak u Skoczka: krótkie, tylko na ciało i graczy, bez mgły (raport Zerca-AAA O6; bez `eye_light` paliło 2,6 m podłogi i mgłę)
	# Porwanie i walka (raport Zerca-AAA etap 3): `veil` — wyłania się z mroku w chwili porwania i rozpływa po posiłku (1/s: w przód, z powrotem; VEIL_FRAG
	# jak u Stalkera); `limb_jerk`, `hit_zones` — trafienie szarpie łapą i głową, ale go nie zatrzymuje
	# Skóra i rany (etap 4): do sześciu ran na ciele i jedna na czaszce, które rosną głównie ze spadkiem zdrowia (300 HP; `steps` — skok wielkości poniżej połowy i ćwiartki, `limb_r` — mniejsze
	# na rękach i nogach, `run_max` — m strużki), zadyszka na końcu, `late` — ranny ma rany także u dołączającego; krew na łapach (`claw_gore`)
	# i pysku (`maw`, `maw_at` — [przód, góra] m modelu od kości głowy) ze stanu serwera (enemy_devourer.gd `net_bits`)
	"zerca": {"wet": [0.9, 0.26, 0.8, 1.4], "sheen": 0.024, "claw_gore": [0.13, 0.17, 0.21], "maw": [0.14, 0.21], "maw_at": [0.40, -0.03], "claw_tip": 0.9,
		"wounds": {"pinned": true, "flexed": true, "tight": 12.0, "arms": 1.0, "core": true, "step": 1, "ragged": true, "always": true, "flesh": true, "near": true, "late": true, "skull": 0.30, "skull_r": 0.9, "max": 7, "limb_r": 0.62, "r": 0.075, "deepen": [1.05, 1.15], "grow": 0.5, "steps": [[0.5, 0.2], [0.25, 0.2]], "run_max": 0.32, "low": [0.12, 0.40], "breath": [1.4, 0.8], "drip": [1.6, 3.0, 1.5], "lift": 1.5},
		"veil": [5.0, 3.6], "wall_bands": true, "load_ease": [0.1, 0.035], "rim": 0.05, "hit_zones": {"head": [26.0, 13.0, 0.6], "heavy": [1.5, 0.0, 0.0]}, "limb_jerk": {"back": 0.2, "lift": 0.12, "dur": 0.3, "heavy": 1.5, "deg": 20.0}, "ao_strength": 0.4, "flare": 0.52, "eye_light": {"range": 1.0, "energy": 2.4, "atten": 0.8, "fog": 0.0, "at": [0.24, -0.06, 0.24]}, "fit": ["height", 30.0], "frame_h": 40.0, "cycle": 0.5, "crawler": true, "clips": true, "death_floor": true, "death_fall": "back", "tail": [-0.4, 0.8],
		"steps": {"db": -11.0, "pitch": 0.74, "thud": -7.0, "haul": -14.0, "body": ["zerca_haul", 4, -6.0], "smear": 4.0}, "edge_feet": true,
		"eyes": true, "eye_off": [0.38, 0.12, 0.064, 0.014], "eye_r": 0.010, "eye_lamp": true, "eye_glow": 0.0, "lamp_glow": 1.4},
	# Galop (ENEMY_POLISH_PLAN.md E4): `cycle` z drogi łapy w podporze klipu `gallop` (88 px/s × 0,33 s = 29 px na cykl, 3 cykle na sekundę;
	# przegląd 0,24–0,45 s z kotwicami `_quad_support` i domkniętą pętlą klipu, `_fix_quad_clips`) przy każdej prędkości — dawne 0,55 s (48 px na cykl) dawało 59% poślizgu
	# łap i przeskoki kotwic po 35 cm, a krok skracany jak √prędkości poślizg w błocie. Łap nie rozsuwamy jak stóp dwunożnych (`tempo`):
	# tylne nie sięgają wtedy ziemi.
	# Światło zapowiedzi (raport Trzosek-AAA V2): do 1.7.907 domyślne, ustawione pod Wołka — 2,6 m zasięgu przy wilku długości 1,72 m, więc podłoga
	# była jaśniejsza niż w snopie latarki, a kłów nie było widać. Teraz krótkie, tuż przed pyskiem od strony kamery, tylko na wilki i graczy.
	"trzosek": {"ao_strength": 0.5, "flare": 0.35, "eye_light": {"range": 1.05, "energy": 2.6, "atten": 0.8, "fog": 0.0, "at": [0.30, -0.10, 0.26]}, "fit": ["length", 21.0], "frame_h": 22.0, "cycle": 0.33, "quad": true, "yaw": -90.0, "clips": true, "idle_t": 0.0, "death_dur": 1.0, "rest": true, "death_floor": true,
		"jaw": "tripo__Head_3", "turn_time": 0.28, "variants": {"scars": "res://art/enemy3d/trzosek_scars.png"},
		"springs": [["bone_31", "tripo__Tail_3", 3.0, 0.45, 0.2, 0.08]], "paws": {"db": -8.0, "walk": 6.0, "pitch": 1.0},
		# skóra i ciało (raport Trzosek-AAA V3, V4): `sheen` — odbicie na wprost (mokry mięsień zamiast suchego rogu); `wounds.pinned` — rany
		# przypięte do kości (body_wounds.gd) zamiast plam w UV; `maw` — promienie krwi na pysku (m) po pierwszym i po kolejnym celnym ugryzieniu;
		# `breath_fx` — wielkość obłoczków pary; `spit_fx` — nitka śliny z żuchwy w postawie bojowej (stalker_wet.gd `spit`)
		"sheen": 0.028, "wounds": {"pinned": true, "r": 0.085, "grow": 0.3, "drip": [1.5, 2.6, 1.6]}, "maw": [0.13, 0.18], "breath_fx": 0.55,
		"spit_fx": {"mouth": ["tripo__Head_3", 0.1, 0.185, 0.035], "n": 1, "every": [1.3, 3.2], "len": [0.1, 0.24], "grow": 1.1, "r": [0.007, 0.013]},
		"lanes": {"z": [0.3, -0.05, 0.6], "bite": 0.3, "circle": -0.5, "post": -0.1, "deck": 0.2, "trench": -0.12},
		"eyes": true, "eye_bone": "tripo__Head_2", "eye_off": [0.225, 0.0, 0.088, 0.016], "eye_r": 0.016, "eye_lamp": true, "eye_glow": 0.0, "lamp_glow": 1.4},
	# Mimik to model gracza z kolorem „kolegi” i świecącymi oczami; pozostałe poniżej to modele statyczne animowane deformacją wierzchołków w shaderze
	# (`DEFORM`), tak jak wypiek `concept/static_tripo_bake.py` — poza z numeru klatki sprite'a 2D (animacja idzie w tempie gry).
	# Przebranie (MIMIC_PLAN.md M1–M2): `carry` — broń opuszczona lufą w dół w obu dłoniach, dopóki udaje; `eye_shine` — oczy tylko połyskują
	# w snopie latarki (oddech też tylko w świetle), po demaskacji świecą stale; w świetle odwraca twarz od kamery.
	# Krok (E4): po demaskacji biegnie klipem biegu gracza (zestaw `mimic`, char_clips.gd) z tempem jak `GAIT.run` w char3d.gd; klip `walk`
	# przy 95 px/s sunął stopą podporową z 73% prędkości ciała.
	"mimik": {"body_motion": true, "no_heed": true, "model": "res://art/char3d/mpfb/male_scav.glb", "eye_off": [0.12, 0.095, 0.033], "fit": ["height", 22.0], "fit_mesh": "body", "frame_h": 28.0, "cycle": 0.8, "eyes": true, "turn": true,
		"tempo": [0.95, 0.12, 0.8, 2.2, 0.6, 1.2],
		"carry": "m83", "eye_shine": true, "human": true, "scale": 1.0,
		# raport Mimik-AAA etap 1: zapowiedź widać w ciemności, kroki słychać — jedno i drugie dopiero po demaskacji
		"flare": 0.32, "eye_color": [1.0, 0.78, 0.36], "eye_light": {"range": 1.3, "energy": 0.7, "atten": 0.8, "fog": 0.0, "at": [0.28, -0.08, 0.30], "floor": 0.4},
		"steps": {"db": -9.0, "pitch": 0.86, "thud": -9.0, "shake": 0.0},
		"prof": {"lean": 3.0, "lean_walk": 7.0, "hy": 0.21, "hz": 0.80, "stride": 0.24, "windup": "reach", "sleep_lean": 3.0}, "clips": true, "attack_kind": "grab", "walk_clip": "mimic", "run_through": true, "hit_amp": 1.4, "hit_zones": {"head": [40.0, 26.0, 0.45], "heavy": [1.5, 0.24, 0.7]}, "hold_sp": 1, "morph": true,
		# etap 4: rany na skórze i stroju (nigdy na sprzęcie), dopiero gdy się zdemaskuje; na wstającym ciele te same (corpse3d.gd `track_rise`)
		"wounds": {"pinned": true, "flexed": true, "tight": 12.0, "arms": 1.0, "core": true, "step": 3, "ragged": true, "flesh": true, "always": true, "near": true, "late": true,
			"skull": 0.5, "skull_seen": true, "level": 0.35, "skull_r": 0.62, "max": 6, "limb_r": 0.72, "r": 0.058, "deepen": [1.05, 1.15], "grow": 0.45, "run_max": 0.3, "drip": [0.8, 3.4, 1.5], "lift": 2.0, "vary": 0.7, "last": true},
		"idle": {"tics": ["look"], "rate": [3.0, 7.0]},
		"death": {"dir": 1.0, "lean": 8.0, "dur": 1.2, "tilt": 84.0}, "death_floor": true},
	# Ćma: naturalna rozpiętość ok. 14 cm (1,7 px; było 18 px = 1,5 m); skrzydła machają z własnego zegara (WING_HZ), nie w tempie klatek sprite'a
	"cma": {"ao_strength": 0.4, "fit": ["width", 1.7], "frame_h": 2.0, "deform": "cma", "float": true, "clips": true, "death_dur": 0.9, "no_shadow": true, "sil": 0.02, "eye_glow": 0.0, "lod": 0.5},
	# gniazdo: śmierć to wybuch kwasu (NEST_BURST_AT) — kikut z korzeniami dymi do końca `death_dur`, potem zapada się jak zwłoki
	"nest": {"ao_strength": 0.45, "fit": ["height", 30.0], "frame_h": 34.0, "deform": "nest", "clips": true, "death_dur": 1.6, "two_sided": true,
		"wet": [1.0, 0.24, 0.8, 1.4], "sheen": 0.028},      # materiał Żyły (raport Zyla-AAA, Etap 7; `enemy_skin.py: paint_nest`)
	# Żyła: `eye_glow` 0 (ENEMY_POLISH_PLAN.md E2, asercja false_glow); własny szkielet 51 kości (`rig`, tools/rig_vein.py, ruch w vein_motion.gd);
	# wysokość 58 px mieści się pod pomostem r22 (61,18 px) przy gardzielach G_W/G_E. Zwłoki są wysokie, więc zapadają się głębiej i wolniej
	# (Etap 4) `wet` + `sheen`: mokre mięso, sucha chityna (maska z `enemy_skin.py: paint_hide`); rany faz, puls i oczy w vein_skin.gd
	"vein": {"ao_strength": 0.75, "fit": ["height", 58.0], "rig": "vein", "clips": true, "death_dur": 1.8, "sink_frac": 0.84, "sink_dur": 1.3, "eye_glow": 0.0,
		"wet": [1.0, 0.24, 0.8, 1.4], "sheen": 0.028, "wounds": {"pinned": true, "r": 0.05, "grow": 0.3, "drip": [1.2, 2.2, 1.2]}},
	# Pijawka (Etap 4): `wet` + `sheen` — śluz, suchsze płyty, dziąsła i zęby (maska z `enemy_skin.py: paint_leech`); rozdarcia faz i woda ściekająca
	# po wynurzeniu w leech_skin.gd
	"leech": {"ao_strength": 0.45, "fit": ["height", 66.0], "scale": 1.0, "frame_h": 80.0, "deform": "leech", "clips": true, "death_dur": LeechMotion.DEATH_S, "eye_glow": 0.0,
		"wet": [1.0, 0.19, 0.6, 2.0], "sheen": 0.026, "wounds": {"pinned": true, "r": 0.10, "grow": 0.25, "drip": [1.2, 2.2, 1.2]}},
}

## AO wrogów w świetle bezpośrednim (ENEMY_POLISH_PLAN.md E6): otoczenie aktorów to tylko ACTOR_AMBIENT 0,09 (`view3d.gd`), więc samo `AO`
## (tłumi tylko otoczenie) prawie nic nie zmieniało — `AO_LIGHT_AFFECT` przyciemnia wnęki także w snopie latarki i w świetle flary.
## AO z geometrii wypieka `tools/bake_enemy_ao.py`; SPEC `ao_strength` — część AO, której albedo z generatora jeszcze nie ma (raport narzędzia,
## zaokrąglony do 0,05; Stalker 0,6 zamiast 1,0 — równo ciemne albedo myli miarę, a pełne AO gasiło wnęki o 44%), `ao_light` nadpisuje stałą.
## 0,6 jak modele pierwszego planu (`front3d.gd`): przy planowanym 0,35 wnęki ciemniały o 5–14% (5. percentyl), średnio o 1% — niewidocznie.
const AO_LIGHT := 0.6
## Materiał: kolor + normalne + ORM z modelu, bez metaliczności; oczy świecą (maska jak `pack_monsters_hd.py::glow_mask`);
## `mod` to modulate sprite'a 2D (błysk trafienia, zapowiedź ataku, przygaszenie śpiącego, przezroczystość Stalkera).
## Tył ściany w materiale dwustronnym: Godot sam odwraca `NORMAL` ku kamerze (DO_SIDE_CHECK), więc ten blok odwraca go drugi raz — wnętrze
## i skrawki ubrania dostają światło od złej strony (czarne plamy) i całą obwódkę `flare` naraz. SPEC `back_faces` usuwa go z shadera:
## Rzeźnik (raport Rzeznik-AAA V2) i Kapłan (raport Kaplan-AAA etap 1, wnętrze kaptura i szaty). Innym zmieniłoby to wygląd.
const BACK_FLIP := """	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
		TANGENT = -TANGENT;
		BINORMAL = -BINORMAL;
	}
"""
## Znikanie zwłok (`_fade_corpse`): ciało ciemnieje i rozpada się w nieregularne plamki (szum w świecie: płaty ok. 4 cm i ziarno 1 cm, zwłoki już
## wtedy leżą), tak samo w kolorze, głębi i cieniu. Wszystko w tym samym shaderze co żywy wróg. Do 1.7.1108 zwłoki gasiło `transparency` siatki:
## silnik budował wtedy osobny, przezroczysty wariant shadera, gdy znikały pierwsze zwłoki gatunku, i obraz stał ok. 1 s w środku walki.
const FADE_FN := """
uniform float gone = 0.0;              // 0..1: jaka część zwłok już zniknęła
float fade_cell(ivec3 c) {
	uvec3 q = uvec3(c + ivec3(65536)) * uvec3(1597334673u, 3812015801u, 2798796415u);
	uint n = (q.x ^ q.y ^ q.z) * 1597334673u;
	return float(n >> 8u) / 16777216.0;
}
float fade_noise(vec3 p) {
	vec3 b = p / 0.045;
	ivec3 i = ivec3(floor(b));
	vec3 f = fract(b);
	f = f * f * (3.0 - 2.0 * f);
	float lo = mix(mix(fade_cell(i), fade_cell(i + ivec3(1, 0, 0)), f.x), mix(fade_cell(i + ivec3(0, 1, 0)), fade_cell(i + ivec3(1, 1, 0)), f.x), f.y);
	float hi = mix(mix(fade_cell(i + ivec3(0, 0, 1)), fade_cell(i + ivec3(1, 0, 1)), f.x), mix(fade_cell(i + ivec3(0, 1, 1)), fade_cell(i + ivec3(1, 1, 1)), f.x), f.y);
	return min(0.6 * smoothstep(0.2, 0.8, mix(lo, hi, f.z)) + 0.4 * fade_cell(ivec3(floor(p / 0.012))), 0.9999);
}
"""
const FADE_FRAG := """
	if (gone > 0.0 && fade_noise((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz) < gone) {
		discard;
	}
"""
const FADE_TONE := """
	ALBEDO *= 1.0 - 0.85 * smoothstep(0.0, 0.8, gone);
	EMISSION *= 1.0 - gone;
"""

const SHADER := """
shader_type spatial;
//RENDER
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool has_normal = false;
uniform bool has_orm = false;
uniform float ao_strength = 1.0;       // SPEC `ao_strength`: jaka część AO z ORM ściemnia wnęki (reszta cienia jest już w albedo)
uniform float ao_light = 0.0;          // AO_LIGHT_AFFECT: wnęki ciemnieją też w świetle bezpośrednim (latarka, flara), AO_LIGHT
uniform float metallic_factor = 0.0;
uniform float normal_strength = 1.0;
uniform vec4 mod = vec4(1.0);
uniform float eye_glow = 1.4;
uniform float sil = 0.06;              // słaba, chłodna sylwetka widoczna w całkowitej ciemności (jak warstwa `Silhouette` arkuszy HD w 2D)
uniform vec3 sil_tint = vec3(0.55, 0.70, 1.0);   // barwa tej sylwetki; SPEC `back_lamp.tint`: mocniejsza chłodna robiła z czerwonego mięsa fioletowe
uniform float flare = 0.0;             // 0..1: ciepła obwódka ciała tuż przed ciosem (SPEC `flare`), czytelna także w ciemności
uniform float raw_amt = 0.0;           // 0..1: powierzchnia jako surowe, mokre ciało (rozbita płyta skorupy Łupacza, `_plate_mats`)
uniform vec2 raw_side = vec2(0.0);     // 1: przednia | tylna sąsiadka tej płyty jest cała; jej ściana (UV2: odległość od krawędzi, rig_lupacz.py) zostaje kamieniem
uniform float raw_sil = 0.0;           // słabe światło własne surowego ciała (SPEC `back_lamp.raw`), gdy lampa na grzbiecie nie świeci
uniform float char_amt = 0.0;          // 0..1: zwęglenie (płonące gniazdo, nest.gd `char`)
uniform float ember = 0.0;             // żar w ciemnych szczelinach (płonące gniazdo; po zgaśnięciu słabo tli się w zwęglonym)
uniform vec4 gore = vec4(0.0);         // xyz: koniec pyska w świecie, w: promień (m) — krew na pysku jedzącego Trzoska (TRZOSEK_REST_PLAN.md T2); 0 = bez
uniform float sheen = 0.015;           // SPEC `sheen`: odbicie na wprost (F0); mokry mięsień Trzoska ma je wyższe niż sucha skóra
//FADEFN
float raw_at(vec2 uv2) {
	vec2 wall = raw_side * (1.0 - smoothstep(vec2(0.38), vec2(0.52), uv2));
	return raw_amt * (1.0 - max(wall.x, wall.y));
}
//WOUNDFN
//SKINFN
//PHASEFN
//VEILFN
//WETFN
//VARYFN
//VERTEX
vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}
void fragment() {
	//FADEFRAG
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
		TANGENT = -TANGENT;
		BINORMAL = -BINORMAL;
	}
	float raw = raw_at(UV2);
	vec3 c = texture(albedo_tex, UV).rgb;
	//VARYFRAG
	vec3 h = rgb2hsv(c);
	float eye = smoothstep(0.05, 0.075, h.x) * (1.0 - smoothstep(0.17, 0.2, h.x)) * smoothstep(0.55, 0.68, h.y) * smoothstep(0.5, 0.65, h.z);
	ALBEDO = c * clamp(mod.rgb, 0.0, 1.0);
	EMISSION = c * eye * eye_glow + max(mod.rgb - vec3(1.0), vec3(0.0)) * 0.28 + c * sil_tint * sil * (1.0 - raw);
	EMISSION += vec3(1.0, 0.42, 0.12) * flare * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	//LAMPFRAG
	ALBEDO = mix(ALBEDO, vec3(0.34, 0.038, 0.026) * (0.30 + 2.4 * dot(c, vec3(0.333))), raw);
	EMISSION += ALBEDO * raw * raw_sil;
	ALBEDO = mix(ALBEDO, ALBEDO * vec3(0.20, 0.15, 0.12), char_amt);
	float gore_k = 0.0;
	if (gore.w > 0.0) {
		// krew na pysku: ciemnoczerwona, mokra, z poszarpanym brzegiem — najgęstsza na końcu pyska, rzednie ku oczom
		vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - gore.xyz;       // względem pyska: poszarpany brzeg nie pełznie po skórze w biegu
		float gd = length(wp) / gore.w + 0.18 * sin(wp.x * 140.0 + wp.y * 97.0) * sin(wp.z * 121.0 - wp.y * 63.0);
		gore_k = 1.0 - smoothstep(0.55, 1.0, gd);
		ALBEDO = mix(ALBEDO, vec3(0.055, 0.004, 0.005) * (0.6 + 0.8 * dot(c, vec3(0.333))), gore_k * 0.95);
	}
	//WOUNDFRAG
	if (ember > 0.0) {
		// szczeliny = ciemniejsze od otoczenia (różnica z mipem ~32× mniejszym), nie cała ciemna tekstura; żar wędruje plamami
		float lum = dot(c, vec3(0.333));
		float crev = smoothstep(0.008, 0.032, dot(textureLod(albedo_tex, UV, 5.0).rgb, vec3(0.333)) - lum) * (1.0 - smoothstep(0.06, 0.10, lum));
		float wander = 0.55 + 0.45 * sin(UV.x * 53.0 + TIME * 3.1) * sin(UV.y * 47.0 - TIME * 2.3);
		EMISSION += vec3(1.0, 0.34, 0.07) * ember * crev * wander;
	}
	//FRAG
	float shown = 1.0;                     // ile połysku wody widać (przenikanie, wyłanianie z mroku)
	//FADETONE
	//PHASEFRAG
	//VEILFRAG
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).xyz;
		NORMAL_MAP_DEPTH = normal_strength;
	}
	if (has_orm) {
		vec4 o = texture(orm_tex, UV);
		AO = mix(1.0, o.r, ao_strength);
		AO_LIGHT_AFFECT = ao_light;
		ROUGHNESS = o.g;
		METALLIC = o.b * metallic_factor;
		//WETFRAG
	} else {
		ROUGHNESS = 0.85;
		METALLIC = metallic_factor;
	}
	//VARYROUGH
	ROUGHNESS = mix(ROUGHNESS, 0.28 + 0.30 * ROUGHNESS, raw);
	ROUGHNESS = mix(ROUGHNESS, 0.92, char_amt);
	ROUGHNESS = mix(ROUGHNESS, 0.18, gore_k);
	SPECULAR = mix(0.18, 0.50, max(raw, gore_k));
	METALLIC *= 1.0 - raw;
}
// Miękki bark luminancji (niezależny od kolejności świateł): poniżej `k` światło 1:1 jak dotąd,
// powyżej łagodnie spłaszcza się ku `k + h`, więc wróg w pełnym snopie latarki + ogniu nie przepala się na białą żarówkę.
vec3 _soft_add(vec3 acc, vec3 add, float k, float h) {
	float y = max(acc.r, max(acc.g, acc.b));
	vec3 raw_acc = (y > k) ? acc * ((k + h * (y - k) / max(h - (y - k), 0.02)) / max(y, 1.0e-5)) : acc;
	vec3 tot = raw_acc + add;
	float x = max(tot.r, max(tot.g, tot.b));
	if (x <= k) {
		return tot;
	}
	float compressed = k + h * (x - k) / (h + (x - k));
	return tot * (compressed / max(x, 1.0e-5));
}
void light() {
	float ndotl = max(dot(NORMAL, LIGHT), 0.0);
	if (ndotl > 0.0) {
		float ndotv = max(dot(NORMAL, VIEW), 1.0e-4);
		vec3 half_v = normalize(LIGHT + VIEW);
		float ndoth = max(dot(NORMAL, half_v), 0.0);
		float ldoth = max(dot(LIGHT, half_v), 0.0);
		// Burley diffuse (spójny ze StandardMaterial3D świata)
		float fd90 = 0.5 + 2.0 * ROUGHNESS * ldoth * ldoth;
		float fl = 1.0 + (fd90 - 1.0) * pow(1.0 - ndotl, 5.0);
		float fv = 1.0 + (fd90 - 1.0) * pow(1.0 - ndotv, 5.0);
		vec3 light_irrad = LIGHT_COLOR * ATTENUATION * ndotl;
		vec3 diff_add = light_irrad * (fl * fv / PI);
		DIFFUSE_LIGHT = _soft_add(DIFFUSE_LIGHT, diff_add, 1.0, 0.95);
		// GGX specular z poszanowaniem SPECULAR_AMOUNT światła (w tym AURA_SPECULAR = 0)
		if (SPECULAR_AMOUNT > 0.0) {
			float a = max(ROUGHNESS * ROUGHNESS, 0.002);
			float a2 = a * a;
			float denom = ndoth * ndoth * (a2 - 1.0) + 1.0;
			float d_ggx = a2 / max(PI * denom * denom, 1.0e-5);
			float vis_v = ndotl * sqrt(ndotv * ndotv * (1.0 - a2) + a2);
			float vis_l = ndotv * sqrt(ndotl * ndotl * (1.0 - a2) + a2);
			float v_ggx = 0.5 / max(vis_v + vis_l, 1.0e-5);
			float raw = raw_at(UV2);
			vec3 f0 = mix(vec3(mix(sheen, 0.04, raw)), ALBEDO, METALLIC);
			vec3 fresnel = f0 + (vec3(1.0) - f0) * pow(1.0 - ldoth, 5.0);
			vec3 spec_add = light_irrad * (d_ggx * v_ggx) * fresnel * SPECULAR_AMOUNT;
			SPECULAR_LIGHT = _soft_add(SPECULAR_LIGHT, spec_add, 0.35, 0.45);
		}
	}
	//WETLIGHT
	//VEILLIGHT
	//WINGLIGHT
}
"""

## Odmiany jednego modelu (SPEC `variants`, raport Trzosek-AAA V1): odcień skóry i układ blizn. Maska (`tools/enemy_scars.py`): 0,5 — martwy, ciemny
## mięsień, 1 — jasna, gładka blizna w kolorze ścięgien; rysunek skóry pod spodem zostaje.
const VARY_FN := """
uniform vec3 tint = vec3(1.0);
uniform sampler2D scar_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform vec3 scar_pick = vec3(0.0);    // który układ blizn (kanał maski)
uniform float lead = 0.0;              // przewodnik: wybielone kolce, kły i pysk (wszystko, co w teksturze jest kością)
"""
const VARY_FRAG := """
	float scar = clamp(dot(texture(scar_tex, UV).rgb, scar_pick), 0.0, 1.0);
	float scar_dead = smoothstep(0.08, 0.42, scar) * (1.0 - smoothstep(0.55, 0.85, scar));
	float scar_pale = smoothstep(0.52, 0.90, scar);
	c *= tint * mix(vec3(1.0), vec3(0.30, 0.24, 0.26), scar_dead);
	c = mix(c, vec3(0.40, 0.19, 0.135) * (0.40 + 3.2 * dot(c, vec3(0.333))), scar_pale);
	if (lead > 0.0) {
		float lum = dot(c, vec3(0.333));
		float bone = smoothstep(0.42, 0.66, c.g / max(c.r, 0.001)) * smoothstep(0.03, 0.12, lum) * smoothstep(0.10, 0.25, c.b / max(c.g, 0.001));
		c = mix(c, vec3(0.92, 0.88, 0.78) * (0.30 + 1.9 * lum), lead * bone);
	}
"""
const VARY_ROUGH := """
	ROUGHNESS = clamp(ROUGHNESS + 0.10 * scar_dead - 0.22 * scar_pale, 0.1, 1.0);
"""

## Szum przyklejony do skóry (STALKER_PLAN.md ST2.1): próg 0..1 z UV, ten sam w kolorze, głębi i cieniu, więc nie płynie po ciele w ruchu.
## Siatka Stalkera ma równe UV (mediana 6,1 m na jednostkę, 5,5–7,6), stąd rozmiary: pół na pół miękkie plamy ok. 4 cm i ziarno 1,3 cm
## (ok. 1 px kadru 1080p) — ciało rozpada się jak dym, a nie w mozaikę kwadratów (próby: scena z ośmioma odsłonięciami). Skrót liczony na
## liczbach całkowitych zamiast sin(): ten sam wzór na każdej karcie.
const SKIN_NOISE := """
float skin_cell(ivec2 c) {
	uvec2 q = uvec2(c + ivec2(4096)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	return float(n >> 8u) / 16777216.0;
}
float skin_noise(vec2 uv) {
	vec2 p = uv * 150.0;
	ivec2 i = ivec2(floor(p));
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float blob = mix(mix(skin_cell(i), skin_cell(i + ivec2(1, 0)), f.x), mix(skin_cell(i + ivec2(0, 1)), skin_cell(i + ivec2(1, 1)), f.x), f.y);
	return min(0.5 * smoothstep(0.12, 0.88, blob) + 0.5 * skin_cell(ivec2(floor(uv * 450.0))), 0.9999);
}
"""

## Krawędź przenikania Stalkera (SPEC `phase`, CLEARANCE_PLAN.md E5): okno kafli wokół stóp w teksturze `phase_cells` (R: zajęta część kafla od
## góry — 1 lity, grubość pomostu, 0 powietrze), `_phase_update`. Fragment, do którego promień z rdzenia ciała (`phase_core`) wchodzi przez
## przeszkodę, ma głębokość > 0 (px od wejścia); w powietrzu — minus odległość do najbliższej ściany albo stropu (podłoga i stopnie pod nim się
## nie liczą). W pasie ±`phase_band` ciało ciemnieje i rozpływa się w szumie, dalej znika. `phase_depth_px` w GDScript liczy to samo (testy).
## `phase_gate` (ST2.5): wiersz okna, przez który właśnie przechodzi (deski nad nim albo pod nim, krawędź półki) — ciało widać po obu jego
## stronach, znika tylko to, co jest w środku materiału. Reszta przeszkód (strop nad półką, ściany) działa jak zwykle.
const PHASE_FN := """
uniform bool phase_on = false;
uniform sampler2D phase_cells : filter_nearest, repeat_disable;
uniform vec4 phase_grid = vec4(0.0, 0.0, 1.0, 1.0);   // px świata gry: lewy górny róg okna (y w dół), kolumny, wiersze
uniform vec2 phase_core = vec2(0.0);                    // px: rdzeń ciała (biodra)
uniform float phase_band = 1.8;                         // px: pół szerokości krawędzi
uniform float phase_px = 12.2222;                       // px świata gry na metr
uniform int phase_gate = -1;                            // wiersz okna przekraczanej powierzchni, -1: brak
float _phase_cell(ivec2 c) {
	if (c.x < 0 || c.y < 0 || c.x >= int(phase_grid.z) || c.y >= int(phase_grid.w)) {
		return 0.0;
	}
	return texelFetch(phase_cells, c, 0).r;
}
float _phase_enter(vec2 a, vec2 b, vec2 lo, vec2 hi) {
	vec2 d = b - a;
	vec2 inv = vec2(abs(d.x) > 1.0e-5 ? 1.0 / d.x : 1.0e9, abs(d.y) > 1.0e-5 ? 1.0 / d.y : 1.0e9);
	vec2 t0 = (lo - a) * inv;
	vec2 t1 = (hi - a) * inv;
	float te = max(min(t0.x, t1.x), min(t0.y, t1.y));
	float tx = min(max(t0.x, t1.x), max(t0.y, t1.y));
	return (te <= tx && tx >= 0.0 && te <= 1.0) ? max(te, 0.0) : 2.0;
}
float _phase_depth(vec2 q) {
	vec2 g = (q - phase_grid.xy) / 16.0;
	vec2 a = (phase_core - phase_grid.xy) / 16.0;
	ivec2 lo = ivec2(floor(min(a, g)));
	ivec2 hi = ivec2(floor(max(a, g)));
	float te = 2.0;
	for (int j = 0; j < 8; j++) {
		int cy = lo.y + j;
		if (cy > hi.y) {
			break;
		}
		if (cy == phase_gate) {
			continue;
		}
		for (int i = 0; i < 10; i++) {
			int cx = lo.x + i;
			if (cx > hi.x) {
				break;
			}
			float v = _phase_cell(ivec2(cx, cy));
			if (v > 0.0) {
				te = min(te, _phase_enter(a, g, vec2(float(cx), float(cy)), vec2(float(cx) + 1.0, float(cy) + v)));
			}
		}
	}
	if (te <= 1.0) {
		return (1.0 - te) * length(g - a) * 16.0;
	}
	ivec2 qc = ivec2(floor(g));
	if (qc.y == phase_gate) {
		float gv = _phase_cell(qc);
		vec2 f = g - vec2(qc);
		if (f.y < gv) {
			float inside = f.y;                              // od wierzchu; spód i boki tylko tam, gdzie obok jest powietrze
			if (gv < 1.0 || _phase_cell(qc + ivec2(0, 1)) <= 0.0) {
				inside = min(inside, gv - f.y);
			}
			if (_phase_cell(qc + ivec2(-1, 0)) <= 0.0) {
				inside = min(inside, f.x);
			}
			if (_phase_cell(qc + ivec2(1, 0)) <= 0.0) {
				inside = min(inside, 1.0 - f.x);
			}
			return inside * 16.0;
		}
	}
	float dmin = 1000.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			ivec2 c = qc + ivec2(i, j);
			float v = _phase_cell(c);
			if (v <= 0.0 || g.y < float(c.y)) {
				continue;
			}
			vec2 dd = max(max(vec2(c) - g, g - (vec2(c) + vec2(1.0, v))), vec2(0.0));
			dmin = min(dmin, length(dd) * 16.0);
		}
	}
	return -dmin;
}
"""
const PHASE_FRAG := """
	if (phase_on) {
		vec3 pw = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float pk = smoothstep(-phase_band, phase_band, _phase_depth(vec2(pw.x, -pw.y) * phase_px));
		if (pk > 0.0) {
			if (skin_noise(UV) < pk) {
				discard;
			}
			ALBEDO *= 1.0 - 0.8 * pk;
			EMISSION *= 1.0 - pk;
			shown *= 1.0 - pk;
		}
	}
"""

## Wyłanianie się Stalkera z mroku (STALKER_PLAN.md ST2.1, raport V1). Ciało jest zawsze nieprzezroczyste: odsłonięcie to udział fragmentów,
## które przechodzą próg z `skin_noise`; reszta jest odrzucana tak samo w kolorze, głębi i cieniu. Do 1.7.897 był tu `ALPHA` z `blend_mix`:
## przez tułów widać było ścianę, pasma włosów nakładały się warstwami, a cień był pełny przy połowie ciała.
## - `veil_from`: xy kierunek do lokalnego gracza, z skos VEIL_SKEW, w pół rozmiaru ciała (m) — strona od gracza wychodzi z mroku pierwsza;
## - kolejność: czarna sylwetka, potem blik krawędzi (`v_rim`, światło z boku i z tyłu), na końcu skóra. Świeżo odsłonięta komórka jest czarna;
## - cień ma własne odsłonięcie `veil_shadow` (stalker.gd `SHADOW_LEAD`): widać go przed ciałem (GDD §7.3 „sylwetka, dźwięk, cień”).
const VEIL_FN := """
uniform float veil = 1.0;
uniform float veil_shadow = 1.0;
uniform vec4 veil_from = vec4(1.0, 0.0, 0.0, 1.0);
uniform vec2 veil_at = vec2(0.0);
uniform float veil_rim = 0.0;
varying float v_rim;
"""
const VEIL_FRAG := """
	{
		vec3 vw = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float front = clamp(dot(vw.xy - veil_at, veil_from.xy) / max(veil_from.w, 0.01), -1.0, 1.0);
		float rv = (IN_SHADOW_PASS ? veil_shadow : veil) * (1.0 + veil_from.z) - veil_from.z * (0.5 - 0.5 * front);
		float vn = skin_noise(UV);
		if (rv <= vn) {
			discard;
		}
		float skin = smoothstep(0.0, 0.35, rv * 1.35 - vn) * smoothstep(0.15, 0.9, rv);
		ALBEDO *= mix(0.12, 1.0, skin);
		EMISSION *= skin;
		shown *= smoothstep(0.2, 0.8, rv);
		v_rim = veil_rim * smoothstep(0.2, 0.8, rv) * pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
	}
"""
## Blik krawędzi mokrej skóry w `light()`: rysuje sylwetkę światłem z boku i z tyłu, także zanim widać samą skórę. Kąt do kamery z normalnej
## siatki, nie z mapy normalnych (`v_rim` z fragment()): z mapą krawędzie goleni i żeber iskrzyły pojedynczymi kropkami.
const VEIL_LIGHT := """
	SPECULAR_LIGHT = _soft_add(SPECULAR_LIGHT, LIGHT_COLOR * (ATTENUATION * v_rim * smoothstep(-0.35, 0.45, dot(NORMAL, LIGHT)) * SPECULAR_AMOUNT), 0.35, 0.45);
"""

## Mokra skóra (SPEC `wet`, STALKER_PLAN.md ST5.1): druga, gładka warstwa odbicia nad skórą, jak clearcoat w StandardMaterial3D — własne `light()`
## nie liczy wbudowanej. Maska z ORM.B (`tools/enemy_skin.py`: skóra tak, włosy i tkanina nie), więc `metallic_factor` takiego modelu jest 0.
## - Woda wygładza drobne nierówności: jej normalna bierze mapę z mipu o WET_BLUR dalej i tylko w części WET_BUMP, więc odblask biegnie po żebrach
##   i ścięgnach, a nie iskrzy na porach.
## - `v_wet.w` to kwadrat chropowatości po poprawce na gęstość pikseli (jak `screen_space_roughness_limiter` silnika, którego warstwa wody nie
##   dostaje): z daleka odblask mięknie zamiast migotać.
## - W trakcie wyłaniania (`veil`) połysk pojawia się po sylwetce, razem z blikiem krawędzi; w szczelinie przenikania gaśnie.
const WET_FN := """
uniform float wet = 1.0;                // siła warstwy wody: 0 sucha, 1 jak prawdziwa woda
uniform float wet_rough = 0.2;          // chropowatość tafli
uniform float wet_bump = 0.8;           // ile mapy normalnych widać pod wodą
uniform float wet_blur = 1.4;           // o tyle mipów rozmyta mapa normalnych
varying vec4 v_wet;                     // xyz: normalna warstwy wody (przestrzeń kamery), w: α² po poprawce
varying float v_coat;
"""
const WET_FRAG := """
		v_coat = o.b * wet * shown;
		{
			vec3 gn = normalize(NORMAL);
			vec2 wm = texture(normal_tex, UV, wet_blur).xy * 2.0 - 1.0;
			vec3 wn = normalize(gn + (TANGENT * wm.x + BINORMAL * wm.y) * (normal_strength * wet_bump));
			vec3 wx = dFdx(wn);
			vec3 wy = dFdy(wn);
			float wa = wet_rough * wet_rough;
			v_wet = vec4(wn, min(wa * wa + min(0.5 * (dot(wx, wx) + dot(wy, wy)), 0.18), 1.0));
		}
"""
const WET_LIGHT := """
	if (v_coat > 0.001 && SPECULAR_AMOUNT > 0.0) {
		vec3 wn = normalize(v_wet.xyz);
		float wl = dot(wn, LIGHT);
		if (wl > 0.0) {
			vec3 wh = normalize(LIGHT + VIEW);
			float wnh = max(dot(wn, wh), 0.0);
			float wlh = max(dot(LIGHT, wh), 0.0);
			float wd = wnh * wnh * (v_wet.w - 1.0) + 1.0;
			float wf = 0.04 + 0.96 * pow(1.0 - wlh, 5.0);                 // woda: 4% na wprost, przy krawędzi całość
			float ws = v_wet.w / (PI * wd * wd) * 0.25 / max(wlh * wlh, 0.1) * wf;      // GGX i widoczność Kelemena
			SPECULAR_LIGHT = _soft_add(SPECULAR_LIGHT, LIGHT_COLOR * (ATTENUATION * wl * ws * v_coat * SPECULAR_AMOUNT), 0.35, 0.45);
		}
	}
"""

## Dopiski do `fragment()` modeli deformowanych (po kolorze i emisji, przed przezroczystością).
const DEFORM_FRAG := {
	"nest": """
	// pory: żar w kolorze oczu Żyły (vein_skin.gd). Wspólna maska oczu (`eye`) łapie dopiero żółć, więc pory mają własną: jasna czerwień bez niebieskiego
	float pore = smoothstep(0.16, 0.40, c.r) * (1.0 - smoothstep(0.06, 0.12, c.b / max(c.r, 1.0e-3)));
	EMISSION += mix(vec3(1.0, 0.13, 0.02), vec3(1.0, 0.33, 0.05), smoothstep(0.45, 0.9, c.r)) * (pore * c.r * eye_glow);
	vec3 acid_col = vec3(0.42, 1.0, 0.12);                // = vein_fx.gd ACID
	float a_lum = dot(c, vec3(0.333));
	float a_seam = smoothstep(0.008, 0.032, dot(textureLod(albedo_tex, UV, 5.0).rgb, vec3(0.333)) - a_lum);
	if (burst > 0.0) {
		// strzępy: drobne komórki (ok. 4% wysokości, w skośnej siatce — bez kratki) znikają losowo, wyżej wcześniej;
		// brzeg kikuta poszarpany zębami wokół osi
		vec3 q = mat3(vec3(0.80, 0.36, -0.48), vec3(-0.48, 0.80, -0.36), vec3(0.36, 0.48, 0.80)) * vb;
		float n = fract(sin(dot(floor(q * 24.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		float ang = atan(vb.y, vb.x);
		float cut = stump + 0.055 * sin(ang * 5.0 + 1.3) + 0.035 * sin(ang * 13.0 + 0.4) + 0.03 * abs(sin(ang * 29.0));
		if (vb.z > cut && n < burst * 1.9 - 0.3 + 0.8 * (vb.z - cut)) { discard; }
		float rim = 1.0 - smoothstep(0.0, 0.025, abs(cut - vb.z));
		EMISSION += acid_col * acid * rim * 1.2;
	}
	EMISSION += acid_col * acid * 1.4 * a_seam * (1.0 - pore);
	if (!FRONT_FACING) {                                  // wnętrze rozerwanego gniazda: mokre, ciemne, kwas na ściankach
		ALBEDO *= vec3(0.60, 0.24, 0.17);
		// kilka cienkich strużek kwasu różnej długości; w mroku ekspozycja gry podbija już emisję 0,03, a równa poświata robiła zielony papier
		float way = (atan(vb.y, vb.x) * 23.0 + 1.6 * sin(vb.z * 24.0 + vb.x * 11.0) + 0.5 * sin(vb.z * 61.0)) / 6.2831853;
		float len = fract(sin(floor(way) * 78.233) * 43758.5453);
		float trick = smoothstep(0.17, 0.03, abs(fract(way) - 0.5)) * step(0.45, len) * smoothstep(0.0, 0.05, vb.z - stump + 0.55 * (len - 0.45));     // od brzegu w dół
		float low = 1.0 - smoothstep(stump - 0.12, stump + 0.10, vb.z);
		EMISSION = acid_col * acid * (0.035 * trick + 0.010 * low * low + 0.004 * a_seam);
	}
""",
}

## Tętno gniazda na mokrym mięsie (w miejscu //VARYROUGH, bo potrzebuje maski wody `v_coat`): ta sama zmiana koloru i połysku co u Żyły
## (vein_skin.gd LIFE_FRAG), bez świecenia. Fala idzie od korzeni w górę: gniazdo pompuje w siebie to, co ciągnie z ziemi.
const NEST_LIFE := """
	{
		float run = fract(beat.x - vb.z * 0.55);
		float b = smoothstep(0.0, 0.12, run) * (1.0 - smoothstep(0.12, 0.55, run)) * beat.y * clamp(v_coat / max(wet, 0.001), 0.0, 1.0);
		ALBEDO *= mix(vec3(1.0), vec3(1.35, 0.80, 0.80), b);
		ROUGHNESS = max(ROUGHNESS - 0.05 * b, 0.1);
		v_coat *= 1.0 - char_amt;                          // zwęglone nie jest mokre
		if (!FRONT_FACING) {                               // od środka to rozdarte mięso, nie gładka tafla
			v_coat *= 0.12;
			ROUGHNESS = 0.55;
		}
	}
"""

## Deformacje wierzchołków (modele statyczne). Współrzędne liczone jak w wypieku Blendera: b = (x przód, y bok, z góra) = (VERTEX.x, −VERTEX.z, VERTEX.y);
## model jest ustawiony przez `prep_enemy3d.py` jak w wypieku (obrót, stopy na z = 0, środek w x, y).
## Pochodne kierunkowe całej deformacji, łącznie z ruchem szczęki i falą Pijawki.
## Dla siatki bez stycznych wyznaczamy parę pomocniczą. Zachowujemy znak lustrzanych UV.
const SOFT_RIG := """
uniform vec3 rag_mid = vec3(0.0);
uniform vec3 rag_tip = vec3(0.0);
uniform float rag_height = 1.0;
vec3 rag_offset(vec3 v) {
	float h = clamp(v.y / max(0.0001, rag_height), 0.0, 1.0);
	return rag_mid * (1.0 - abs(2.0*h - 1.0)) + rag_tip * max(2.0*h - 1.0, 0.0);
}
"""
const DEFORM_FRAME := """
vec3 skin_soft(vec3 v) {
	return deform(v) + rag_offset(v);
}
void vertex() {
	//REST
	vec3 t = TANGENT;
	if (dot(t, t) < 0.001) {
		t = normalize(cross(NORMAL, abs(NORMAL.y) < 0.9 ? vec3(0.,1.,0.) : vec3(1.,0.,0.)));
	}
	vec3 b = cross(NORMAL, t);
	float hand = dot(b, BINORMAL) < 0.0 ? -1.0 : 1.0;
	vec3 p = skin_soft(VERTEX);
	vec3 dt = skin_soft(VERTEX + 0.0001 * t) - p;
	vec3 db = skin_soft(VERTEX + 0.0001 * b) - p;
	vec3 n = cross(dt, db);
	if (dot(n, n) > 1e-22) {
		NORMAL = normalize(n);
		TANGENT = normalize(dt);
		BINORMAL = cross(NORMAL, TANGENT) * hand;
	}
	VERTEX = p;
}
"""
const LEECH_FURY_RIM := 0.6                ## furia Pijawki: szczyt pulsującej, ciepłej obwódki (zamiast czerwonego świecenia całego ciała)
const FLARE_EDGE := "clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5)"             ## obwódka `flare` z normalnych; Pijawka ma własną, bo jej fałdy zapalały cały grzbiet
const LEECH_FLARE_EDGE := "abs(dot(normalize(v_out + vec3(0.0, 0.0, 1.0e-4)), VIEW)), 6.0) * (1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0)) * smoothstep(0.0, 0.4, dot(NORMAL, normalize(v_out + vec3(0.0, 0.0, 1.0e-4)))) * texture(orm_tex, UV).r * (1.0 - tail)"      ## …liczoną od osi ciała (`leech_skin.gd rim`): świeci obrys, a nie krawędzie płyt, fałdy ani gardło (tam skóra patrzy ku osi)
const DEFORM := {
	"cma": """
uniform vec4 lamp = vec4(0.0);          // latarka, na której siedzi: xyz środek szkła w świecie, w siła
uniform vec3 lamp_col : source_color = vec3(1.0);
uniform vec4 tone = vec4(1.0);          // odmiana barwy (`MOTH_TONES`): xyz mnożnik, w nasycenie
varying float thin;                     // 0 tułów, 1 błona skrzydła: przepuszcza światło
uniform float wing = 0.0;               // kąt skrzydeł (°): 0 płasko, + w stronę grzbietu; oś zawiasu wzdłuż tułowia
// Model: rozpiętość w x, tułów wzdłuż y (głowa w górę), grzbiet w stronę −z. Do 1.7.1098 zawias szedł w poprzek (po z): skrzydła stały, a zgniatał się tułów.
vec3 flap(vec3 v, float c, float s) {
	return vec3(v.x * c + v.z * s, v.y, v.z * c - v.x * s);
}
void vertex() {
	float side = VERTEX.x >= 0.0 ? 1.0 : -1.0;
	thin = smoothstep(0.025, 0.055, abs(VERTEX.x));
	float a = radians(wing) * side * smoothstep(0.018, 0.045, abs(VERTEX.x));
	float c = cos(a);
	float s = sin(a);
	vec3 hinge = vec3(0.022 * side, 0.0, -0.008);
	VERTEX = hinge + flap(VERTEX - hinge, c, s) + rag_offset(VERTEX);
	NORMAL = normalize(flap(NORMAL, c, s));
	TANGENT = normalize(flap(TANGENT, c, s));
	BINORMAL = normalize(flap(BINORMAL, c, s));
}
""",
	"nest": """
uniform float pulse = 0.0;              // −1..1: puls gniazda (przekrój ±4%, wysokość ±6%)
uniform float burst = 0.0;              // 0..1: rozerwanie (śmierć, A6i): góra rozchyla się płatami i rozpada w strzępy, zostaje kikut z korzeniami
uniform float stump = 0.34;             // wysokość kikuta (część wysokości modelu)
uniform float H = 1.0;                  // wysokość modelu w jednostkach siatki
uniform float acid = 0.0;               // 0..1: kwas przebija spod skóry (napięcie przed wybuchem), potem dymi na brzegu rozdarcia i we wnętrzu
uniform vec2 beat = vec2(0.0);          // tętno mięsa: faza (cykle), siła 0..1
varying vec3 vb;                        // pozycja w spoczynku / H (stałe komórki strzępów niezależnie od rozchylenia)
vec3 deform(vec3 pos) {
	vec3 b = vec3(pos.x, -pos.z, pos.y);
	b = vec3(b.x * (1.0 + 0.04 * pulse), b.y * (1.0 + 0.04 * pulse), b.z * (1.0 + 0.06 * pulse));
	if (burst > 0.0) {
		float h = b.z / H;
		float up = smoothstep(stump - 0.04, stump + 0.30, h);
		vec2 rad = normalize(b.xy + vec2(1.0e-4, 0.0));
		float tear = burst * up;
		b.xy += rad * tear * H * (0.08 + 0.32 * max(h - stump, 0.0));     // płaty wywinięte na zewnątrz, wyższe dalej
		b.z += tear * H * (0.12 * max(h - stump, 0.0) - 0.05 * burst);     // i w górę, potem opadają
	}
	return vec3(b.x, b.z, -b.y);
}
""" + DEFORM_FRAME,
}

## Światło Ćmy (raport Cma-AAA etap 3): żadnego własnego. Latarka świeci spod niej, a reflektor sceny stoi pół metra dalej i jej nie sięga, więc to
## światło liczy shader: brzuch jasny, z drugiej strony ciemny tułów i prześwitujące skrzydła. Prześwit od świateł sceny liczy `MOTH_WING_LIGHT` w `light()` (własne `light()` pomija wbudowane `BACKLIGHT`):
## w snopie ciepła, przy flarze czerwona, po ciemku ciemna.
## Trzy odmiany barwy z jednej tekstury (raport Cma-AAA etap 4): piaskowa (jak w źródle), brunatna i popielata. Wybiera je numer z nazwy węzła, więc
## sąsiednie ćmy się różnią, a każdy gracz widzi tę samą. Mają zbliżoną jasność: ciemne ginęły
## przy flarze na tle ściany. Ciemne plamy i czerwone oczy zostają.
const MOTH_TONES: Array[Vector4] = [Vector4(1.0, 1.0, 1.0, 1.0), Vector4(1.05, 0.78, 0.61, 1.0), Vector4(1.0, 1.01, 1.05, 0.35)]
const MOTH_TONE := """c = mix(vec3(dot(c, vec3(0.333))), c, max(tone.w, smoothstep(1.8, 2.4, c.r / max(c.g, 0.001)) * smoothstep(0.02, 0.06, c.r))) * tone.xyz;"""
const MOTH_LIGHT := """vec3 to_lamp = lamp.xyz - (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float facing = dot(NORMAL, normalize((VIEW_MATRIX * vec4(to_lamp, 0.0)).xyz + vec3(1.0e-5)));
	EMISSION += c * lamp_col * lamp.w / (1.0 + 90.0 * dot(to_lamp, to_lamp)) * (max(facing, 0.0) + thin * (0.10 + 0.32 * max(-facing, 0.0)) + 0.03);"""
const MOTH_WING_LIGHT := """float back = max(-dot(NORMAL, LIGHT), 0.0) * thin;
	if (back > 0.0) DIFFUSE_LIGHT = _soft_add(DIFFUSE_LIGHT, LIGHT_COLOR * ATTENUATION * (back * 0.55 / PI), 1.0, 0.95);"""

var kind := ""
var ok := false
var _spec: Dictionary = {}
var _pivot: Node3D
var _model: Node3D
var _sk: Skeleton3D
var _mesh: MeshInstance3D
var _ap: AnimationPlayer
var _ap_name := ""
var _mats: Array = []
var _plate_mats: Dictionary = {}
var _mole: MoleSkin                         ## odpryski na płytach Łupacza (SPEC `wounds.plates`)
var _shell := 7                             ## maska całych płyt z ostatniego stanu
var _shell_lost := false                    ## w tej klatce pękła płyta: kula, która ją rozbiła, nie rysuje żadnej innej
var _mole_sp := 0                           ## stan Łupacza (`sp`) z tej klatki; `_ball_sp` i `_burrow_clip` ustawia dopiero poza, już po trafieniach
var _breaks := PackedInt32Array()           ## numery kształtów siatki `break1..7` (rig_lupacz.py `break_shapes`); puste — model bez nich
var _break_w := PackedFloat32Array()        ## udział każdego kształtu teraz; indeks = maska rozbitych płyt, 0 — pancerz cały
var _break_snap := true                     ## pierwszy stan i wyjście spod ziemi: kształt od razu, bez przejścia
var _back_lamp: OmniLight3D                  ## SPEC `back_lamp`: lampa górnicza na skorupie Łupacza (pod węzłem bez skali — zasięg w metrach)
var _back_glow: MeshInstance3D               ## żarzący się klosz w miejscu lampy
var _back_bone := -1
var _back_on := true                         ## płyta zadu cała (maska `shell`)
var _back_rear := 0.0                         ## sin kąta tułowia od bioder do klatki: 0 na czterech łapach
var _back_up := 0.0                          ## 0..1: leży na grzbiecie z brzuchem do góry (wygładzone)
var _back_dark := 0.0                        ## 0..1: ile brakuje blasku lampy (światło własne ciała, `_back_sil`)
var _back_chest := -1
var _back_lift := Vector3.ZERO                ## m: o tyle światło lampy odsuwa się od klosza, żeby oświetlić brzuch
var _back_level := -1.0                      ## 0..1: ile świeci lampa; −1 — jeszcze nieustalone (budowa modelu, restart): stan płyty od razu
var _back_t := 0.0             ## numer płyty skorupy → materiał jej powierzchni (Łupacz, rig_lupacz.py wariant „shell”)
var _b := {}                               ## nazwa kości (bez przedrostka) → indeks
var _leg_len := {}
var _arm_len := {}
var _x0 := 0.0                             ## oś ciała (m, układ modelu)
var _scale := 1.0
var _t := 0.0
var life_seed := -1                         ## ziarno warstwy spoczynku (view3d: z nazwy węzła wroga); −1 = rodzaj + numer egzemplarza
## (dx px od osi ciała, limit px) → wolne miejsce nad stopami w tej kolumnie (enemy.gd `headroom_at`); view3d ustawia je każdemu wrogowi
## z modelem. Pusty — ręce bez ograniczenia i bez schylania (narzędzia, testy).
var ceiling := Callable()
## (dir ±1, h0, h1 px nad stopami, limit px) → px od osi ciała do pierwszej litej kolumny w tym pasie wysokości (enemy.gd `wall_at`). Pusty — dłonie,
## głowa i tasak bez cofania sprzed ściany.
var wall := Callable()
## (c, r) → zajętość kafla mapy (level.gd `cell_shape`: 1 lity, grubość pomostu w kaflach, 0 powietrze). Tylko Stalker (SPEC `phase`):
## z niej krawędź przenikania (`_phase_update`). Pusty — bez efektu.
var cells := Callable()
var body_half := 8.0                         ## px: pół szerokości ciała ruchu (view3d z enemy_defs `size`) — prześwit nad całym ciałem
var _sq_room := INF                          ## px: wygładzony prześwit nad drogą ciała (`_squeeze_room`); INF — bez stropu
var _sq_wall := 0.0                          ## 0…1: schylony pod stropem przed ścianą (`_squeeze_pose`) — tasak ustawia się pionowo (`death_blade.wall_dir`)
var _sq_v := 0.0                             ## px/s: prędkość schodzenia `_sq_room` (SPEC `squeeze_ease`)
var _sq_fb := 0.0                            ## m modelu: poprawka obniżenia ze sprzężenia zwrotnego (wierzch otoczki skóry kontra prześwit)
var squeeze_low := 0.0                       ## m modelu: bieżące obniżenie wierzchu (skłon + przysiad; testy)
var squeeze_top := NAN                       ## px: wierzch otoczki skóry w ostatniej klatce schylania (NAN — nie schyla się)
var duck_px := 0.0                           ## px: bieżące schylenie Stalkera pod skałą (`_duck_amount`; testy)
var _duck_v := 0.0                           ## px/s: prędkość sprężyny schylenia
var _duck_top := NAN                         ## px nad stopami: wierzch głowy i barków bez schylenia (wygładzony pomiar z otoczki)
var _duck_near := false                      ## skała niższa niż on nad drogą ciała: wtedy mierzy wierzch głowy
var _phase_img: Image
var _phase_tex: ImageTexture
var phase_on := false                        ## Stalker: w oknie wokół niego jest przeszkoda — shader liczy krawędź przenikania
var phase_grid := Vector4.ZERO               ## px: lewy górny róg okna (x, y), kolumny, wiersze (jak uniform `phase_grid`)
var phase_core := Vector2.ZERO               ## px: rdzeń ciała (uniform `phase_core`)
var phase_gate := -1                         ## wiersz okna przekraczanej powierzchni (uniform `phase_gate`), −1: brak
var _phase_gate_set := -1
static var _life_count := 0                  ## licznik egzemplarzy bez ziarna (deterministyczne ziarno w narzędziach i testach)
var _life: IdleLife                          ## oddech, ciężar i tiki w spoczynku (IDLE_PLAN.md warstwa A)
var _face := 1.0                             ## −1..1: zwrot w trakcie obrotu (SPEC „turn": Mimik), jak Char3D._face
var _cam_c := 1.0                            ## −1..1: strona kamery względem modelu (znak zwrotu tułowia ku kamerze)
## Zwrot w miejscu dwunożnego (ENEMY_POLISH_PLAN.md E7, jak char3d.gd A3a): przez TURN_TIME stopy stoją w świecie tam, gdzie stały przy
## zwrocie (obracają się z ciałem na pięcie i palcach), potem wracają do pozy postoju krokiem w miejscu — najpierw ta dalej od swojego celu
## (TURN_STEP_T na stopę, uniesienie TURN_LIFT m modelu). Do 1.7.861 zwrot zrywał kotwice stóp i podeszwy kręciły się razem z ciałem.
const TURN_STEP_T := 0.12
const TURN_LIFT := 0.05
var _turn_on := false
var _turn_tail := 0.0                        ## s od końca obrotu (dostawianie stóp)
var _turn_w := 0.0                           ## udział stóp zwrotu w celu stopy (wygasa, gdy wróg ruszy)
var _turn_air := {}                          ## strona → m nad ziemią w chwili zwrotu (Ślepiec zatrzymany w pół kroku)
var _turn_age := 0.0                         ## s od zwrotu
var _turn_feet := {}                         ## strona → stopa w świecie z chwili zwrotu (kotwica podpory)
var _turn_gap := {}                          ## strona → odległość przytrzymanej stopy od celu pod koniec obrotu
var _turn_first := "Right"                   ## stopa dostawiana jako pierwsza
## Zwrot ciężkiego wroga (przegląd Kapłana 2026-12-18, E4; SPEC `turn_time` s obrotu, `turn_lead` — część obrotu, po której rusza pierwsza
## stopa, `turn_step` s kroku stopy, `turn_windup` — zwrot z krokami także w zapowiedzi). Kapłan 3,6 m obracał się o 180° w 0,16 s jak
## postać gracza, a stopy kręciły się z ciałem albo stały skrzyżowane do końca obrotu. Teraz: głowa prowadzi (TURN_HEAD czasu obrotu), barki
## za nią (TURN_CHEST), biodra na końcu, stopy przestawiają się w trakcie.
const TURN_HEAD := 0.55
const TURN_CHEST := 0.8
const TURN_HEAD_MAX := 1.1                   ## rad: najdalej o tyle głowa wyprzedza biodra
var _face_head := 1.0                        ## −1..1 jak `_face`, dla głowy (wyprzedza)
var _face_chest := 1.0                       ## …dla barków
var _face_goal := 1.0                        ## zwrot, do którego obraca się ciało (±1)
## Ciężar przy ruszaniu i hamowaniu (E7, SPEC `heft` — mnożnik; wzorem char3d.gd A4): zmiana prędkości z okna `GaitSpeed` napina sprężynę
## pochylenia — przy ruszaniu z postoju tułów idzie w przód, przy hamowaniu odchyla się w tył i po zatrzymaniu wraca z lekkim wybiegiem.
const HEFT_LEAN := Vector2(5.0, 8.0)         ## °: pełne pochylenie przy ruszaniu (x) i odchylenie przy hamowaniu (y)
const HEFT_ACC := 700.0                      ## px/s² zmiany prędkości dającej pełne pochylenie (okno 0,1 s: postój → marsz ok. 600)
const HEFT_SPRING := Vector2(12.0, 0.45)     ## częstość (rad/s), tłumienie (< 1: wybieg po zatrzymaniu)
var _heft_speed := NAN                       ## px/s: prędkość z poprzedniej klatki
var _heft_push := 0.0                        ## −1..1: bieżące ruszanie (+) / hamowanie (−), opada w ok. 0,15 s
var _heft_lean := 0.0                        ## °: pochylenie ze sprężyny (dodatnie — w przód)
var _heft_lean_v := 0.0
var _phase := 0.0
var _drag_to := 0.0                          ## −1/1: strona ciągniętej ofiary (view3d `_drag_to` z player.gd `drag_face`), 0 = nie ciągnie
var _drag_dir := 0.0                         ## −1…1: zwrot ku ofierze, płynnie przez obrót pary (player.gd `_drag_dir`)
var _drag_lock := false                      ## zwrot idzie już za `_drag_dir` (dobiegł do kostek i stanął przodem)
var _reach_was := {}                         ## dłoń → jej miejsce w świecie w poprzedniej klatce sięgania po ofiarę (`_drag_arms`)
var _drag_w := 0.0                           ## 0…1: poza ciągnięcia
var _drag_z := 0.0
var _drag_way := 0.0                         ## px: droga stóp w obrocie pary w tej klatce (w głąb i dookoła) — tyle szybciej drobi
var _yank_t := INF                           ## s od szarpnięcia (ujemne: dopiero chwyta)
var _feast := 0.0                            ## s od porwania, wygładzone między paczkami (`_feast_step`)
var _bend_w := 0.0                           ## 0…1: nachyla się nad ofiarą
var _eat_w := 0.0                            ## 0…1: je, tuż przed końcem czasu
const LET_GO_TURN := 0.45                    ## s: zabity w połowie obrotu z ofiarą kończy go, padając; w tempie zwykłego zwrotu łapy leciały 5 px w klatce
var _let_go := 0.0                           ## −1/1: zwrot, w którym zginął z ofiarą w łapach (pada w tył, od niej); 0 = bez ofiary
var _veil_wait := 0.0                        ## s: ujawniony porwaniem czeka na ofiarę w obrazie
var _drag_feet: Array = []                   ## kostki ofiary w świecie: [dalsza od kamery, bliższa] (view3d.gd `_drag_feet`); puste bez modelu ofiary
var _drag_wall := 0.0                        ## px: odsunięcie ciągnącego od ściany (stopień za plecami), wygładzone
var _drag_sq := 0.0                          ## schylenie z poprzedniej klatki (`_squeeze_amount`; ciągnący schyla się płynnie)
var _drag_wall_t := 0.0                      ## s od ostatniego kontaktu ze ścianą
var _drag_wall_in := 0.0                     ## px: tyle tułowia jest jeszcze w ścianie, zanim się odsunie (testy)
var _drag_wall_v := 0.0                      ## px/s: bieżąca prędkość odsuwania
var _foot_hold := {}                         ## kończyna → podpora przy krawędzi (SPEC `edge_feet`, `_edge_step`): miejsce w świecie (m), faza kroku
var _edge_ask := {}                          ## kończyna → [czy w świecie, x w m]: o które miejsce pyta `ground_probes`
var _edge_n := 0                             ## numer pozy: drugie `_crawler_support` w tej samej pozie nie posuwa podpór
var _edge_x := NAN                           ## m: x ciała w tej pozie …
var _edge_dx := 0.0                          ## … i jego droga od poprzedniej
var _edge_low := 0.0                         ## 0…1: obniżenie bioder w chodzie (EDGE_CROUCH)
var _prev_anim := ""
var _foot_locks: Dictionary = {}
## Krok zamiast przeskoku stopy (przegląd ruchu Kapłana 2026-12-18, E1). Dwunożny nie zrywa już kotwic przy zmianie animacji: stopa w podporze,
## której cel odszedł od kotwicy o STEP_AT długości nogi (ruszanie i zatrzymanie, zapowiedź, kontakt, przeniesienie ciężaru), idzie do celu
## krokiem z uniesieniem w STEP_T s — póki pozę niesie postawa (udział chodu < STEP_GAIT); w chodzie stopę podnosi klip. Druga stopa czeka
## na koniec kroku pierwszej, chyba że jej cel odjechał o STEP_FORCE nogi. Stopa zwolniona z kotwicy (klip ją unosi, kotwica za daleko)
## dochodzi do celu w FOOT_EASE_T s. Do 1.7.890 `pose()` czyścił kotwice przy każdej zmianie animacji, a kotwica puszczała dopiero 0,55 m
## od celu: stopy Kapłana przeskakiwały w jednej klatce o 9–86 cm (ruszanie, zatrzymanie, zapowiedź, kontakt krzyku).
const STEP_T := 0.18
const STEP_AT := 0.12                        ## ułamek długości nogi (Kapłan: 9 cm modelu, ok. 2 px świata)
const STEP_FORCE := 0.35
const STEP_LIFT := 0.08                      ## ułamek długości nogi: uniesienie w połowie kroku (pełne od kroku 0,2 nogi, krótszy — niżej)
const STEP_GAIT := 0.5
const FOOT_EASE_T := 0.12
var _steps := {}                             ## strona → [start w świecie (Vector3), s od początku kroku, długość kroku (m szkieletu), najwyższy mnożnik uniesienia (domyślnie 1)]
var _foot_ease := {}                         ## strona → [odsunięcie od celu (Vector3, m szkieletu), s od zwolnienia]
var _gait_w := 0.0                           ## udział póz chodu (walk + charge) w bieżącej klatce (`_pose_biped`)
var _foot_world := {}                        ## strona → stopa w świecie po IK z ostatniej klatki (stopa w kroku jako podpora zwrotu)
var _still_view := 0.0                       ## s bez drogi w klatkach (`step_px`): sprite trzyma jeszcze „walk” (MOVE_HOLD), a ciało stoi
const TURN_LAND_T := 0.08                    ## s: w tyle stopa zatrzymana w powietrzu staje na ziemi w zwrocie
const STILL_IDLE := 0.05                     ## s: po tylu bez ruchu poza przechodzi w spoczynek (noga nie wisi w powietrzu do końca MOVE_HOLD)
var _last_position := Vector3.ZERO
var _last_flip := false
var ground_profile: Dictionary = {}
var moth_lamp := Vector4.ZERO              ## latarka, na której Ćma siedzi: środek szkła w świecie i siła 0..1 (view3d.gd `_moth_place`)
var moth_lamp_col := Color.WHITE
var _lamp_on := false                      ## shader ma jeszcze zapalone szkło
var wing_deg := 0.0                        ## kąt skrzydeł Ćmy w tej klatce (cień w snopie, moth_shade.gd)
var heed := Vector3.ZERO                   ## z view3d (enemy.gd `view_info["heed"]`): (dx, dy) px do „prawie usłyszanego" hałasu, z = 1 póki śpiący nasłuchuje
## Śledzenie celu głową w walce (przegląd Kapłana 2026-12-18, E5; SPEC `track`: [oczy px nad stopami, cel px nad stopami celu, ° w bok,
## ° w pionie]). `look` z `view_info["look"]` (enemy_priest.gd: `look_at_point` − pozycja, z = 1). Głowa i szyja idą za celem
## z opóźnieniem LOOK_LAG (nie przyklejone do gracza); wysoki Kapłan patrzy w dół na bliskiego gracza. Do 1.7.890 głowa stała prosto,
## a w spoczynku walki kiwała się jak w drzemce (tik `nod`).
const LOOK_LAG := 5.0                      ## 1/s: pościg kierunku głowy za celem
var look := Vector3.ZERO
var _look_rel := Vector2.ZERO
var _look_w := 0.0
## Wzrok Stalkera (SPEC `gaze` = [° odwrócenia za siebie, ° w dół, ° w górę], STALKER_PLAN.md ST4.2): twarz idzie za `look` z serwera —
## w marszu za celem, w zapowiedzi za ofiarą, w szukaniu za sprawdzanym miejscem. Liczona od prawdziwego kierunku twarzy po klipie,
## pochyleniu i skłonie, więc ciało się kołysze, a twarz trzyma cel. Cel za plecami: przez bark od strony kamery. Siła wg stanu `st`
## (stalker.gd St): na kolanach, na krawędzi i w murze 0.
const GAZE_W := {1: 1.0, 2: 1.0, 3: 0.85, 4: 1.0, 5: 0.8, 7: 0.6, 10: 0.8, 11: 1.0, 12: 1.0}
const GAZE_IN := 0.3                       ## s do pełnej siły
const GAZE_LAG := 9.0                      ## 1/s: pościg kierunku twarzy za celem (0,5 s — cel złapany)
const GAZE_SIDE := Vector2(2.0, 14.0)      ## px od głowy w poziomie: bliżej (cel pod nim) nie odwraca się na bok, dalej w pełni
const GAZE_STEEP := 4.0                    ## px: najmniejsza odległość w poziomie do kąta w pionie
const GAZE_FEET := Vector2(10.0, 30.0)     ## px: nasłuchuje źródła pod nogami — wtedy słucha (przekrzywiona głowa), zamiast patrzeć w ziemię
const GAZE_MAX := 1.5                      ## rad: najwięcej, o ile szyja i głowa odchodzą od klipu
const GAZE_NEAR := Vector2(70.0, 45.0)     ## px od ciała do lokalnego gracza: od dalszej do bliższej głowa przestaje się pochylać…
const GAZE_DOWN := 38.0                    ## …° w dół najwyżej tyle z bliska: oczodoły zostają widoczne z boku, spojrzenie „spod czoła”
const GAZE_CAM := Vector2(4.0, 14.0)       ## ° ku kamerze: z daleka i z bliska (twarz trzy czwarte, nie czysty profil)
const GAZE_LAMP := Vector2(0.165, 0.071)   ## m modelu od kości głowy: środek między oczami w zapowiedzi z klipu (światło oczu, SPEC `eye_light`)
var _gaze_w := 0.0
var _gaze_dir := Vector3.ZERO              ## kierunek twarzy w świecie (wygładzony); zero — zaczyna od bieżącego
## Skradanie (ST4.3): czatuje, szuka i odchodzi nisko — ugięte kolana, tułów w przód, szyja wysunięta, ręce zwisają przed nim i ledwie się
## kołyszą, długi krok z własnym tempem (SPEC `tempo_lurk`). Polowanie ma tempo szybsze i szarpane (SPEC `tempo`, `plant`).
const LURK_W := {1: 1.0, 10: 1.0, 11: 1.0, 12: 0.4}
const LURK_IN := 0.4                       ## s przejścia między skradaniem i marszem
const LURK_LEAN := 16.0                    ## ° tułowia w przód
const LURK_DROP := 0.10                    ## m modelu: niżej na kolanach
const LURK_NECK := 20.0                    ## ° szyi w przód (twarz i tak trzyma cel)
const LURK_HANDS := Vector3(0.34, 0.74, 0.30)   ## m modelu: nadgarstki przed ciałem (x od osi, wysokość, rozstaw)
const LURK_SWING := 0.09                   ## m modelu: kołysanie rąk
var _lurk_w := 0.0
const HEED_YAW := 70.0                     ## ° obrotu głowy za hałasem zza pleców (IDLE_PLAN.md A5) — przez stronę kamery, żeby było widać twarz
const HEED_PITCH := 35.0                   ## ° najwyżej w górę / w dół
var _heed_w := 0.0
var _heed_rel := Vector2.ZERO
var _heed_bones := []                      ## [szyja, głowa] (−1 = brak); liczone raz
var _wing_ph := -1.0                       ## faza machania skrzydeł Ćmy [cykle]; < 0 — jeszcze bez fazy z ziarna osobnika
## Ćma na szkle latarki (view3d.gd `_moth_place`): `moth_sit` 0..1 — siedzi (skrzydła przygaszone) albo podlatuje, `moth_up` — od szkła, `moth_fwd` — dokąd idzie.
var moth_sit := 0.0
var moth_up := Vector3.ZERO
var moth_fwd := Vector3.ZERO
var _moth_q := Quaternion.IDENTITY         ## ułożenie ciała w świecie
var _moth_v := Vector3.ZERO                ## wygładzona prędkość modelu [m/s]
var _moth_at := Vector3.INF
var moth_snap := false:                    ## pierwsza poza po przerwie (spoza kadru, po restarcie): od razu właściwa, bez obracania się na oczach gracza
	set(v):
		if v:                                  # prędkość sprzed przerwy ustawiłaby lecącą tyłem do kierunku lotu
			_moth_at = Vector3.INF
			_moth_v = Vector3.ZERO
		moth_snap = v
var _moth_c := 0.0                         ## wysokość środka ciała w ramce [m]
var _moth_w0 := 0.0                         ## kąt skrzydeł w chwili śmierci
var _moth_fall := MOTH_FALL                ## m/s: prędkość opadania tej zabitej
var _moth_lay := Vector3.ZERO              ## zabita: dokąd głową się kładzie (od `_moth_settle`); dotąd wiruje
var _moth_back := 1.0                      ## …i czy na brzuchu (1), czy na grzbiecie (−1)
var _moth_own := PackedFloat32Array()      ## cechy osobnika 0..1 (faza i tempo skrzydeł, poza, drgnięcia); stałe, więc liczone raz
var _motion_name := ""
var _motion_pending := ""
var _motion_weight := 0.0
var _load_w := 0.0                          ## 0…1: przysiad zapowiedzi pełzacza (`_pose_crawler`, SPEC `load_ease`)
var _motion_time := 0.0
var _motion_wind_clock := 0.0
var _motion_remaining := NAN
var _motion_duration := 0.0
var _burrow_time := -1.0
var _swipe_recovery := 0.0
var _grab_hold := false                      ## Łupacz chwyta spod ziemi (enemy_mole.gd `view_extra`): wynurzony do łopatek
var _dig_dir := Vector2.ZERO                 ## Łupacz kopie tunel: oś z symulacji (enemy_mole.gd `view_extra` „dig_dir”; ZERO — bez kierunku)
var _dig_age := 99.0                         ## s od ostatniego ciosu pazura („dig_stroke”)
var _dig_n := 0                              ## licznik ciosów (reszta z 16): który z dwóch grabnięć klipu `dig` trafia w cios
var _dig_every := EnemyDefs.Mole.DIG_EVERY     ## s między ciosami (enemy_mole.gd DIG_EVERY)
var _dig_pitch := 0.0                        ## rad: wygładzony przechył do osi tunelu
var _dig_shown := false                      ## w poprzedniej klatce kopał (przechył z ciągłego kierunku) — nowy tunel zaczyna bez wygładzania
var _cling := false                          ## trzyma się ściany stromego tunelu bez kopania (enemy_mole.gd Dig.CLING): wzdłuż osi tunelu, klip cling
var _strike := Vector2.ZERO                  ## kierunek ciosu względem zwrotu modelu (enemy_mole.gd `strike_dir`; ZERO — nie bije)
var _strike_gap := INF                       ## px od bryły do ciała gracza
var _strike_out := 0.0                       ## px wypadu w tym ciosie
var _surf := Vector2.ZERO                    ## styczna powierzchni pod ciałem w wyrobisku (enemy_mole.gd `surf_dir`; ZERO — poza strefą)
var _dig_floor := -1.0                       ## px od środka ciała do ściany tunelu pod brzuchem (enemy_mole.gd `dig_floor`; −1 — brak)
var _dig_sink := 0.0                         ## px: wygładzone zsunięcie modelu ku ścianie pod brzuchem
const GRAB_LOWER := 9.5                      ## px: o tyle model siedzi w dołku przy chwycie
const GRAB_PITCH := 30.0                     ## °: i o tyle zadziera przód, więc nad grunt wychodzą łeb i łapy
var _ball_sp := 0                            ## Łupacz (L4): faza kuli w poprzedniej klatce — początek zwijania i leżenia liczony od zmiany
var _ball_t0 := 0.0
var _ball_ang := 0.0                         ## rad: obrót kłębka wg przebytej drogi
var _ball_x := NAN
var _roll_exit := Transform3D.IDENTITY
var _roll_exit_age := INF
const BELLY_TIP := 0.18                      ## s przewrotu na grzbiet po zderzeniu
const BELLY_WOBBLE := 0.12                   ## rad: kołysanie leżącego na kopule
## Śmierć Łupacza (przegląd animacji śmierci 2026-12-15): dotąd szedł zapasową ścieżką czworonoga (`_pose_quad`, pisaną pod Trzoska) —
## przewrót na bok o 82°, skóra 25 cm pod podłogą, a zabity w skośnym tunelu w jednej klatce wracał do poziomu (do 66°).
## Teraz pada jak po zderzeniu kuli (`_pose_ball`, SP_BELLY): przewraca się na kopułę skorupy, łapy młócą coraz wolniej i zamierają.
## Leży w układzie gruntu z chwili śmierci (oś tunelu albo zbocze pod ciałem), a podparcie mierzy otoczka skóry w tym układzie.
## Zabity zwinięty w kłębek zostaje kłębkiem, zabity na grzbiecie — na grzbiecie.
const BURROW_DEATH_TIP := Vector2(0.06, 0.42)  ## część upadku: przewrót na grzbiet od / do
const BURROW_DEATH_FLAIL := Vector2(0.30, 0.90) ## część upadku: łapy zwalniają od / zamierają w
const BURROW_DEATH_JERK := Vector3(0.45, 0.75, 0.55)  ## rad szarpnięcia od kuli: grzbiet, barki, łeb
var _bdeath_mode := ""                       ## "stand" / "back" (padł na grzbiecie, SP_BELLY) / "ball" (zwinięty: SP_CURL, SP_ROLL)
var _bdeath_frame := Transform3D.IDENTITY    ## układ gruntu (przechył tunelu albo zbocza) z chwili śmierci
var _bdeath_clip_t := 0.0                    ## s klipu `belly_up` / `curl` w upadku (zegar zwalnia razem z łapami)
var _bdeath_lift := 0.0                      ## m podparcia wzdłuż osi y układu gruntu (otoczka skóry)
var _motion_values: Dictionary = {}
## Przejście między gestami (przegląd Kapłana 2026-12-18, E2): nowy gest, który zaczyna się, zanim poprzedni wrócił do postawy (leczenie po
## krzyku, zapowiedź w trakcie powrotu po geście, kontakt innego gestu niż zapowiedź), wychodzi z bieżącej pozy — przez XF_T s poza mieszana
## jest z migawką ostatniej klatki (`_last_p`). Do 1.7.890 dłonie Kapłana skakały wtedy o 70–118 cm w jednej klatce.
const XF_T := 0.15
const MOTION_HANDOFF := 0.15                ## s klipu kontaktu, po których nowa zapowiedź przejmuje pozę (wcześniej: spóźniony stan `winding` klienta)
var _xf_from := {}                          ## migawka pozy (jak `_last_p`); pusta — bez przejścia
var _xf_t := XF_T
var _xf_len := XF_T                         ## s bieżącego przejścia (po zejściu pod deski dłuższe)
var _motion_drawn := ""                     ## gest próbkowany w poprzedniej klatce (zmiana nazwy przy niezerowej wadze → przejście)
## Pobudka z pozy snu (przegląd Kapłana 2026-12-18, E3; SPEC `wake`: `dur` s wstawania, `eyes` jasność oczu we śnie). Do 1.7.890 klęczący
## stawał w 0,25 s (wagi BLEND_RATE), jakby go poderwało. Teraz: oczy i głowa, przyklęk (prawa stopa przed kolano, dłoń na kolanie),
## odepchnięcie i dostawienie lewej nogi; symulacja trzyma go w miejscu `wake_alert` s. Ruch albo zapowiedź w trakcie — reszta ×WAKE_RUSH.
const WAKE_RUSH := 2.5
var _wake_t := INF                          ## s od przebudzenia (INF: nie wstaje)
var _wake_start := false                    ## przebudzenie w tej klatce: start z pozy snu, bez starych wag i kotwic
var _eye_open := 1.0                        ## 0 we śnie → 1 po przebudzeniu (SPEC `wake.eyes`)
var _throw_boulder := false                 ## Wołek (WOLEK_PLAN.md W5): zapowiedź rzutu głazem — tymczasowy kamień w prawej dłoni
var _throw_crate_rel := Vector2.ZERO        ## kierunek skrzyni w zapowiedzi rzutu (px względem Wołka), gdy skrzynia nie jest unoszona
var _throw_rock: Node3D                     ## lokalny model `rock_b.glb` w prawej dłoni Wołka podczas zapowiedzi rzutu głazem
var _throw_rock_scale := 1.0
var _contact_frame := false
var _grounded_hint := -1
var _target_world_y := NAN
var _prey := INF                             ## px (ze znakiem) do gracza przed nim (SPEC `claw_stop`)
var _landing_t := 10.0
var _landing_strength := 0.0
var _q_limbs: Dictionary = {}
var _chin := -1                                ## Ślepiec: ruchoma żuchwa (tools/rig_jaw.py)
var _blind: BlindMotion = null                ## Ślepiec: nasłuch, zapowiedź szarży i pobudka (SPEC `hears`, blind_motion.gd)
var _wolf: WolfMotion = null                  ## Trzosek: masa, trafienia, pysk, uszy i ogon (wolf_motion.gd)
var _leech_phase := 1                        ## Pijawka: faza walki z kontraktu widoku (rozdarcia na skórze, leech_skin.gd)
var _leech: LeechMotion = null                ## Pijawka: krzywa kręgosłupa, szczęki i ogon (leech_motion.gd)
var _sole_points: Dictionary = {}
var _sole_samples: Dictionary = {}
var _ground_cache: Dictionary = {}
var _ceil_cache: Dictionary = {}        ## kesz sond `ceiling` na klatkę `pose()` (półkolumny 8 px, zawsze z limitem ≥ CEIL_PROBE)
var _wall_cache: Dictionary = {}        ## kesz sond `wall` na klatkę `pose()` (dokładne pasy, zawsze z limitem ≥ 64 px)
static var _sole_cache: Dictionary = {}         ## `_skin_key` → [`_sole_points`, `_sole_samples`]
## `_sole_samples` w zwartych tablicach (skin_hull.gd `Flat`), „`_skin_key`/łapa” → raz na sesję (`_sole_depth`).
static var _sole_flat_cache: Dictionary = {}
var _hull: Array = []                        ## próbki otoczki skóry (śmierć: ciało nie wchodzi w podłogę)
var _skin_flat: SkinHull.Flat                ## `_hull` w zwartych tablicach (`_skin_in`)
var _hull_key := ""                          ## klucz pamięci otoczki (`_prepare_hull`): rodzaj, model, pominięte siatki, krok
var _floor_cand := PackedInt32Array()         ## indeksy próbek `_hull` przy gruncie z ostatniego pełnego przebiegu (_floor_penetration)
var _floor_t := 0.0                           ## s do następnego pełnego przebiegu otoczki w _floor_penetration
var _floor_seen := -1.0                       ## `_t` ostatniego wywołania _floor_penetration (przerwa = kandydaci nieaktualni)
## Ścieżka modelu → PackedScene trzymana przez sesję: egzemplarze nie trzymają sceny, więc każdy wróg wypuszczony w grze (finał 1.1, gniazda)
## czytał GLB z dysku od nowa.
static var _scene_cache: Dictionary = {}
var _vein_face := 0.0                        ## Żyła w hali (VEIN_PLAN.md §18a): −1…1 → obrót bryły wokół pionu (`VeinMotion.FACE_YAW`)
var _vein_rig: VeinMotion = null             ## Żyła: sterownik własnego szkieletu (vein_motion.gd, Zyla-AAA.md Etap 2–3)
var _vein_info: Dictionary = {}              ## Żyła: ostatni kontrakt `view_info()` przekazany do `_vein_rig`
var _burn_on := false                        ## gniazdo płonie (nest.gd `view_info` „burn”, każdy peer)
var _char_amt := 0.0                         ## 0..1: zwęglenie gniazda (nest.gd „char”)
var _nest_beat := -1.0                       ## faza pulsu gniazda 0..1 (nest.gd „beat”); −1: model bez symulacji (portret, test) bije własnym zegarem
var _nest_calm := 1.0                        ## 0 przy „Reduce Effects”: gniazdo nie pulsuje
## Gniazdo v2 (ANIM_QUALITY_PLAN.md A6i): pory świecą maską żaru (`eye_glow`) i oddychają z pulsem, w trafieniu rozbłyskują; płonące — szczeliny
## żarzą się i migoczą, a zwęglone po zgaśnięciu tli się słabo
const NEST_GLOW_PULSE := 0.45                ## ± jasności porów z pulsem
## Obrót gniazda [°] według miejsca na mapie: wszystkie pokazują kamerze stronę z porami, każde trochę inaczej (z tyłu porów prawie nie ma)
const NEST_YAW := [0.0, -14.0, -30.0, -50.0]
const NEST_RATE := 2.2                       ## rad/s pulsu modelu bez symulacji (= nest.gd PULSE_RATE)
const NEST_BEAT := 0.6                       ## siła tętna mięsa (Żyła w drugiej fazie: 0,6)
const NEST_HIT_GLOW := 3.5                   ## dodatkowa jasność porów w szczycie trafienia
const NEST_EMBER := Vector2(1.4, 0.22)       ## żar szczelin: płonące, zwęglone po zgaśnięciu
const NEST_BURST_AT := 0.28                  ## s od śmierci do pęknięcia (= nest.gd BURST_AT: wtedy bryzg kwasu, błysk i kałuża)
var _blade: Array = []                       ## SPEC `death_blade`: [kość dłoni, oś ostrza, jego szerokość] w przestrzeni kości
var _held_bones := {}                        ## dłoń z bronią i kości pod nią (palce, `RightGrip`): kręcą się razem z `_blade_fix`
var _blade_fix := Basis.IDENTITY             ## stały obrót lokalny dłoni z bronią do kierunku `death_blade.rest_dir` (`_aim_blade`)

## Zdarzenia efektów (SPEC `steps`, `breath_fx`; raport Wolek-AAA S1/V3), czytane przez view3d `take_fx`: postawienie stopy to zmiana
## ⌊faza kroku / π⌋ — w chodzie (`_heavy_gait`) i w szarży stopa staje co pół cyklu, a fazę liczy przebyta droga, więc krok słychać dokładnie
## z ruchem przy każdym FPS i u obserwatora sieciowego. Bez kroków: w locie, w ogłuszeniu (stan 4), w poślizgu (5 — ten ma własny zgrzyt) i we śnie.
## Para: w spoczynku przy wydechu (zawinięcie fazy oddechu `IdleLife`), w marszu co 4. krok, w zadyszce po szarży co 2. krok albo co PANT_GAP s.
## Wilk (bez `steps`) dostaje zadyszkę od galopu dłuższego niż RUN_PANT.x s — dyszy w biegu i jeszcze RUN_PANT.y s po nim; jedzący nie paruje.
## SPEC `steps.contact` (Ślepiec, raport Slepiec-AAA S2): krok to chwila, w której uniesiona stopa staje na kotwicy, nie pół cyklu fazy. W biegu stopa stoi
## tylko przez 0,36 cyklu, więc z fazy tupał, gdy była jeszcze w powietrzu. Poza kadrem stopy nie są liczone (`skip_skeleton`), więc tam krok idzie z fazy.
const LAND_UP := 0.03                        ## m świata: tyle musi się unieść, żeby postawienie było krokiem
var _landed := 0
var _landed_y := {}                          ## strona → wysokość ostatniego postawienia
var _landed_up := {}
func _landings() -> int:
	for side: String in ["Right", "Left"]:
		var down := _foot_locks.has(side)
		if not down:
			if _foot_world.has(side) and absf((_foot_world[side] as Vector3).y - float(_landed_y.get(side, -INF))) > LAND_UP:
				_landed_up[side] = true
			continue
		if _landed_up.get(side, false):
			_landed_up[side] = false
			_landed += 1
		_landed_y[side] = (_foot_locks[side] as Vector3).y
	return _landed

func _fx_step(delta: float, anim: String, moving: bool) -> void:
	_pant_t = PANT_T if _sp == 2 and _wolf == null else maxf(0.0, _pant_t - delta)
	if _wolf != null:
		_run_t = minf(_run_t + delta, RUN_PANT.x + 1.0) if moving and _gallop_w > 0.5 else maxf(0.0, _run_t - delta * 2.0)
		if _run_t > RUN_PANT.x:
			_pant_t = RUN_PANT.y
	if low_hp > 0.5 and not _dead and anim != "sleep":
		_pant_t = maxf(_pant_t, 0.3)                  # rany (V1): przy niskim zdrowiu zadyszka trwa — para co drugi krok i na postoju
	var breath := bool(_spec.get("breath_fx", false))
	var stepped := false
	if _act != null:
		_climb_cues()
	if _spec.has("react"):
		_smash_cues()
		_cower_cues()
		_sniff_cues()
		_rub_cue(delta, moving)
	if _spec.get("burrow_clips", false):
		_paw_falls(anim, moving)
	elif _spec.has("steps"):
		_drag_cue(anim, moving)
		# galop (A1): dwa zdarzenia na cykl — para dłoni i para stóp (GALLOP_CONTACTS); chód i trucht — postawienie stopy co pół cyklu
		var gallop := _spec.has("gallop") and _sp == 2
		var n := floori(_phase / PI)
		if gallop:
			var c := floori(_phase / TAU)
			n = 2 * c + (1 if _phase / TAU - float(c) >= float(GALLOP_CONTACTS[1]) else 0)
		var landing: bool = (_spec["steps"] as Dictionary).get("contact", false) and not skip_skeleton
		if landing:
			n = _landings()
		if landing != _step_landing:
			_step_landing = landing
			_step_seen = false
		if gallop != _step_gallop:
			_step_gallop = gallop
			_step_seen = false                        # inna rachuba kroków: bez zdarzenia z samej zmiany licznika
		if _step_seen and n != _step_n and moving and not _airborne and _sp != 4 and _sp != 5 and anim != "sleep" and _tread > 0.0 and not _disguised:
			stepped = true
			_step_count += 1
			var hand := gallop and n % 2 == 0
			var ev := {"ev": "step", "charge": _sp == 2 and not (_spec["steps"] as Dictionary).get("calm", false) or _blind != null and anim == "run", "hand": hand, "light": n & 1 == 1, "tread": _tread}
			if gallop:
				ev["dx"] = _limb_dx(["RightHand", "LeftHand"] if hand else ["RightFoot", "LeftFoot"])
			elif (_spec["steps"] as Dictionary).has("voice"):
				ev["dx"] = _limb_dx(["RightFoot" if n & 1 == 1 else "LeftFoot"])
				ev["seen"] = _veil_sh if _veiled else 1.0
			if _drag_w > 0.5:
				ev["haul"] = _drag_to
			_push_fx(ev)
			if _spec.has("plant"):
				plant_kick(float((_spec["plant"] as Array)[3]) if hand else 1.0 - _lurk_w)      # skradający się Stalker stawia stopy miękko
		_step_seen = true
		_step_n = n
	_paw_cues(anim)
	if _spec.has("death_blade"):
		_chop_cue()
	if not breath or _life == null or _qeat > 0.5:
		return
	if _spec.get("burrow_clips", false):
		_burrow_breath(delta, anim)
		return
	var k := float(_spec["breath_fx"])
	_roar_puffs(k)
	var bp := _life.breath_phase()
	var exhale := bp < _breath_prev - PI
	_breath_prev = bp
	if stepped:
		if _step_count % (2 if _pant_t > 0.0 else 4) == 0:
			_push_fx({"ev": "breath", "k": (1.4 if _pant_t > 0.0 else 0.8) * k})
	elif not moving or _sp == 4 or _sp == 5 or (_wolf != null and _pant_t > 0.0):
		if _pant_t > 0.0:
			_pant_puff_t -= delta
			if _pant_puff_t <= 0.0:
				_pant_puff_t = PANT_GAP
				_push_fx({"ev": "breath", "k": 1.3 * k})
		elif exhale:
			_push_fx({"ev": "breath", "k": (0.45 if anim == "sleep" else 0.65) * k})

## Kroki Łupacza: chwile postawienia łap w klipach chodu (ułamek cyklu, pomiar z `lupacz.glb`). Tylko na powierzchni: w kopaniu, kuli, chwycie,
## wynurzeniu, zamachu i locie cisza. Fazę liczy przebyta droga, więc krok idzie z łapą także poza kadrem i u obserwatora sieciowego.
const PAW_FALLS := {
	"walk": [[0.25, "Forepaw.R"], [0.475, "Hindpaw.L"], [0.75, "Forepaw.L"], [0.975, "Hindpaw.R"]],
	"trot": [[0.025, "Forepaw.R"], [0.475, "Hindpaw.R"], [0.525, "Forepaw.L"], [0.975, "Hindpaw.L"]],
	"bound": [[0.0, "Hindpaw.R"], [0.075, "Hindpaw.L"], [0.40, "Forepaw.R"], [0.50, "Forepaw.L"]],
}
var _paw_at := -1.0                           ## ułamek cyklu z poprzedniej klatki; −1: nie szedł
func _paw_falls(anim: String, moving: bool) -> void:
	# na stromym zboczu wykopu trzyma się pazurami, choć fizyka mówi „w powietrzu” (enemy_mole.gd `_claws`); w locie i spadku skały pod nim nie ma
	var clings := absf(_surf.y) >= EnemyDefs.Mole.CLING_DIR and _dig_floor >= 0.0 and _dig_floor <= EnemyDefs.Mole.TUN_R + EnemyDefs.Mole.FLOOR_PROBE
	var walks := moving and (anim == "walk" or anim == "run") and _sp == 0 and not _dead and not (_airborne and (_roll_drop or not clings)) and not _grab_hold and _burrow_time < 0.0 \
			and _clip != "attack" and _swipe_recovery <= 0.0 and not is_finite(_motion_remaining) and _landing_t >= 0.16
	var now := fposmod(_phase / TAU, 1.0)
	var was := _paw_at
	_paw_at = now if walks else -1.0
	if not walks or was < 0.0 or was == now or fposmod(now - was, 1.0) > 0.5:
		return
	for fall: Array in PAW_FALLS[_burrow_gait]:
		if fposmod(float(fall[0]) - was, 1.0) <= fposmod(now - was, 1.0) and float(fall[0]) != was:
			var paw := _sk.find_bone(String(fall[1]))
			var dx := ((_sk.global_transform * _gp(paw)).origin.x - global_position.x) / PX if is_inside_tree() else 0.0
			_push_fx({"ev": "step", "charge": _burrow_gait == "bound", "light": String(fall[1]).begins_with("Hind"), "tread": 1.0, "dx": dx, "paw": String(fall[1])})

## Para z pyska Łupacza: tylko rannego (`low_hp`), w marszu i na postoju tak samo, im słabszy, tym częściej. Zwinięty, pod ziemią, w skale,
## w chwycie i we śnie nie paruje.
const BURROW_PUFF := Vector2(1.6, 0.6)            ## s między obłoczkami: tuż pod progiem i przy najmniejszym zdrowiu
func _burrow_breath(delta: float, anim: String) -> void:
	if low_hp <= 0.0 or anim == "sleep" or _burrow_time >= 0.0 or (_sp != 0 and _sp != EnemyDefs.Mole.SP_BELLY):
		_pant_puff_t = 0.3
		return
	_pant_puff_t -= delta
	if _pant_puff_t <= 0.0:
		_pant_puff_t = lerpf(BURROW_PUFF.x, BURROW_PUFF.y, low_hp)
		_push_fx({"ev": "breath", "k": lerpf(0.9, 1.5, low_hp) * float(_spec["breath_fx"])})

## Szurnięcie ciągniętej stopy (Stalker, ST2.2): raz na cykl, gdy faza mija `steps.drag` — tylko w marszu z głośnością `tread`.
func _drag_cue(anim: String, moving: bool) -> void:
	var at := float((_spec["steps"] as Dictionary).get("drag", -1.0))
	if at < 0.0:
		return
	var n := floori(_phase / TAU - at)
	if _step_seen and n != _drag_n and moving and not _airborne and anim != "sleep" and _tread > 0.0:
		_push_fx({"ev": "drag", "tread": _tread, "dx": _limb_dx(["RightFoot"])})
	_drag_n = n

## Zdarzenia zapowiedzi szarży (A2, PAW_CUES): prychnięcie (para z nozdrzy) i grzebnięcia prawą stopą (grudki, zgrzyt) — raz na próg postępu.
func _paw_cues(anim: String) -> void:
	var prog := _motion_time / maxf(Motion.contact("charge_paw"), 0.001) if anim == "windup" and _motion_name == "charge_paw" and not _dead else -1.0
	if prog >= 0.0 and _paw_prev >= 0.0 and prog > _paw_prev:
		for cue in PAW_CUES:
			if _paw_prev < float(cue[0]) and prog >= float(cue[0]):
				if cue[1] == "snort":
					_push_fx({"ev": "breath", "k": 1.8})
				else:
					_push_fx({"ev": "paw", "dx": _limb_dx(["RightFoot"])})
	_paw_prev = prog

## Para w ryku (ROAR_PUFFS, raport Rzeznik-AAA V4): gęste obłoki, gdy głowa idzie w przód z krzykiem — z zegara gestu, raz na próg.
func _roar_puffs(k: float) -> void:
	var t := _clip_t if _clip == "attack" and ROAR_PUFFS.has(_motion_name) else -1.0
	if t >= 0.0:
		for at: float in ROAR_PUFFS[_motion_name]:
			if _roar_prev < at and t >= at:
				# strona z modelu: ryk zaczyna się razem z odwróceniem, a głowa dochodzi dopiero po ćwierci gestu
				_push_fx({"ev": "breath", "k": ROAR_PUFF_K * k, "jet": 1.0, "dir": 1.0 if _face >= 0.0 else -1.0})
	_roar_prev = t

## Ostrze tasaka dochodzi do gruntu po ciosie `cleave` (CHOP_T): raz na cios, w miejscu najniższego punktu ostrza (px od osi).
func _chop_cue() -> void:
	var t := _clip_t if _clip == "attack" and _motion_name == "cleave" and not _airborne else -1.0
	if t >= CHOP_T and _chop_prev >= 0.0 and _chop_prev < CHOP_T:
		_push_fx({"ev": "chop", "dx": _blade_low_dx(), "dir": 1.0 if _face >= 0.0 else -1.0})     # zwrot ciosu: ciało mogło już się odwrócić
	_chop_prev = t

func _blade_low_dx() -> float:
	if _blade.size() < 4 or _skipped or not is_inside_tree():
		return 20.0 * (1.0 if _face >= 0.0 else -1.0)      # szkielet stoi poza kadrem: zasięg ciosu z klipu
	var hand := _sk.global_transform * _gp(int(_blade[0]))
	var low := Vector3(0.0, INF, 0.0)
	for pt in _blade[3]:
		var q := hand * (pt as Vector3)
		if q.y < low.y:
			low = q
	return (low.x - global_position.x) / PX

## Średnie przesunięcie kości `bones` od osi wroga wzdłuż świata (px, z ostatniej pozy) — miejsce pyłu i dźwięku kontaktu w galopie.
func _limb_dx(bones: Array) -> float:
	if _sk == null or not is_inside_tree():
		return 0.0
	var x := 0.0
	for bone in bones:
		x += (_sk.global_transform * _gp(_b[bone]).origin).x
	return (x / float(bones.size()) - global_position.x) / PX

func _push_fx(ev: Dictionary) -> void:
	if _fx.size() >= FX_MAX:
		_fx.pop_front()
	_fx.append(ev)

## Zdarzenia efektów od ostatniego wywołania (view3d po `pose`): kroki i para z nozdrzy. Lista się czyści.
func take_fx() -> Array:
	var out := _fx
	_fx = []
	return out

## Czy z pyska zwisa ślina (SPEC `spit_fx`, view3d): wilk stoi w postawie bojowej albo właśnie składa się do ugryzienia.
func drools() -> bool:
	return not _dead and _spec.has("spit_fx") and _qeat < 0.1 and (_prev_anim == "windup" or _qguard > 0.6 and _qw < 0.25)

## Pysk w świecie 3D (m): środek między oczami, trochę niżej i przed nimi w stronę zwrotu modelu; bez oczu — nad modelem. Czworonóg ma długi
## pysk, więc u niego to jego koniec. SPEC `mouth`: rozwarta paszcza [przód, góra] m modelu od kości głowy w spoczynku, obracana z głową (Rzeźnik).
func mouth_world() -> Vector3:
	if _wolf != null and is_inside_tree():
		var tip := muzzle_world()
		if tip != Vector3.INF:
			return tip
	var fwd := 1.0 if _face >= 0.0 else -1.0
	if _spec.has("mouth") and _sk != null and is_inside_tree():
		var m: Array = _spec["mouth"]
		if _spec.get("burrow_clips", false):
			var head := _sk.find_bone("Head")
			return _sk.global_transform * (_gp(head) * (_sk.get_bone_global_rest(head).affine_inverse() * (_sk.get_bone_global_rest(head).origin + Vector3(float(m[0]), float(m[1]), 0.0))))
		var rest := _sk.get_bone_global_rest(_eye_bone)
		return _sk.global_transform * (_gp(_eye_bone) * (rest.affine_inverse() * (rest.origin + _eye_fwd * float(m[0]) + Vector3.UP * float(m[1]))))
	if _eyes.size() >= 2 and is_inside_tree():
		var mid: Vector3 = ((_eyes[0] as Node3D).global_position + (_eyes[1] as Node3D).global_position) * 0.5
		return mid + Vector3(fwd * 0.07, -0.07, 0.0) * _scale
	return global_position + Vector3(fwd * 0.2, 1.0, 0.0) * _scale

## Punkt skóry z SPEC `wet_fx` w świecie 3D, z bieżącej pozy: `at` — kość (bez przedrostka) i punkt w jej układzie. Osie wyniku to osie kości
## (u palców stopy oś Y patrzy w przód stopy).
func skin_at(at: Array) -> Transform3D:
	var n := String(at[0])
	if not _b.has(n):
		_b[n] = maxi(_sk.find_bone(n), _sk.find_bone(PRE + n))
	var xf := _sk.global_transform * _gp(_b[n])
	return Transform3D(xf.basis, xf * Vector3(float(at[1]), float(at[2]), float(at[3])))

## Na ile widać samo ciało (0..1): Stalkera zasłania mrok (`_veil_step`), pozostali są widoczni zawsze.
func shown() -> float:
	return _veil if _veiled else 1.0

## Pijawka: o ile metrów od jej miejsca w symulacji ciało wychodzi z wody (świat, w poziomie); bez szkieletu 0.
func water_foot() -> float:
	return (_sk.global_transform * _leech.foot).x - _sk.global_position.x if _leech != null else 0.0

## Pijawka: zabita wali się na taflę (true) czy tonie z samym łbem nad wodą (view3d.gd `_leech_fall`).
func leech_falls() -> bool:
	return _leech != null and _leech.falls()

## Pijawka: oś ciała w świecie od ogona do paszczy (promienie: `LeechMotion.BODY_R`); bez szkieletu pusta.
func body_axis() -> PackedVector3Array:
	return _sk.global_transform * _leech.axis if _leech != null else PackedVector3Array()

## Migawka zapowiedzi z symulacji. Zegar modelu nie rozstrzyga trafień.
func motion_context(info: Dictionary) -> void:
	_fury = bool(info.get("fury", false))
	if _wolf != null:
		_wolf.info(info)
	if _blind != null:
		_blind.info(info)
	if _spec.has("claw_gore"):
		_body_state(info)
	if _vein_rig != null:
		if int(info.get("state", 0)) == 0 and int(_vein_info.get("state", 0)) == 1:
			_vein_rig.reset()                      # restart misji: żywa wraca do snu bez `revive`
			_pins.clear(_mats)
			_wound_due = {}
		_vein_info = info
	if _leech != null:
		_leech.info(info)
		_leech_phase = int(info.get("phase", 1))
		if _pins is LeechSkin:
			if bool(info.get("asleep", false)):
				(_pins as LeechSkin).rest(_mats)
			elif bool(info.get("hidden", false)):
				(_pins as LeechSkin).sink(_mats, _leech_phase)
	if _spec.has("track") or _spec.has("gaze"):
		look = info.get("look", Vector3.ZERO)
	if _spec.get("ceiling_grip", false):
		_stir_on = bool(info.get("stir", false))
		_letgo_on = bool(info.get("letgo", false))
		_climb_on = bool(info.get("climb", false))
		_hop_on = bool(info.get("hop", false))
		_shine_target = float(info.get("shine", 0.0))
	if not _plate_mats.is_empty():
		_shell_lost = _shell & ~int(info.get("shell", 7)) != 0
		plates_now(info)
	if _spec.get("burrow_clips", false):
		_burrow_time = float(info.get("burrow_time", -1.0))
		_swipe_recovery = float(info.get("swipe_recovery", 0.0))
		_grab_hold = bool(info.get("grab_hold", false))
		var state := int(info.get("sp", 0))
		_mole_sp = state
		if _grab_warned and state == 0:
			_grab_miss = 0.16
		_grab_warned = state == EnemyDefs.Mole.SP_GWARN
		_dig_dir = info.get("dig_dir", Vector2.ZERO)
		_dig_age = float(info.get("dig_stroke", 99.0))
		_dig_n = int(info.get("dig_n", 0))
		_dig_every = float(info.get("dig_every", EnemyDefs.Mole.DIG_EVERY))
		_dig_floor = float(info.get("dig_floor", -1.0))
		_cling = bool(info.get("cling", false))
		_surf = info.get("surf", Vector2.ZERO)
		_strike = info.get("strike", Vector2.ZERO)
		_strike_gap = float(info.get("clash_gap", INF))
	if _spec.has("react"):
		_react_info(info)
	_vein_face = float(info.get("face", 0.0))
	_eye_a = clampf(float(info.get("eye_a", 1.0)), 0.0, 1.0)
	_tread = clampf(float(info.get("tread", 1.0)), 0.0, 1.0)
	if _veiled:
		_shadow_a = float(info.get("shadow_a", -1.0))
		_veil_to = info.get("veil_to", Vector2.ZERO)
		if (int(info.get("st", -1)) == STALKER_DORMANT or _spec.has("veil") and int(info.get("sp", 0)) == 2) and not visible:
			_veil = 0.0                            # śpi poza światem: pobudka wyłania go od zera, nie z odsłonięcia sprzed snu (`ghost_fade`)
			_veil_sh = 0.0
			_veil_wait = 0.0
	_drag_to = float(info.get("drag_to", 0.0))
	_drag_dir = float(info.get("drag_dir", _drag_to))
	_yank_t = float(info.get("yank_t", INF))
	if _drag_to != 0.0 and info.has("prey_t"):
		_feast_step(float(info["prey_t"]))
	_drag_feet = info.get("drag_feet", [])
	if edge_feet() and int(info.get("sp", 0)) == 2 and _drag_w > 0.0:
		_drag_forget()
	if _spec.has("variants"):
		_cry_info(info)
	_rest_ok = bool(info.get("rest", false))
	_feed_on = bool(info.get("feed", false))
	_fed = bool(info.get("fed", false))
	_burn_on = bool(info.get("burn", false))
	_char_amt = float(info.get("char", 0.0))
	_nest_beat = float(info.get("beat", -1.0))
	_nest_calm = 0.0 if bool(info.get("calm", false)) else 1.0
	_disguised = bool(info.get("disguised", false))
	if _disguised and not _disguise_seen:
		_disguise_w = 1.0
	_disguise_seen = true
	_since_reveal = float(info.get("since_reveal", -1.0))
	if _disguised:
		_late_due = {}                         # restart, zanim dołączający zobaczył dawne rany: już ich nie ma
	if _disguised and (_gear_dropped or not _worn.is_empty() or _human and _pins != null and _pins.count() > 0 and bool(info.get("alive", true))):
		_morph_reset()                         # restart misji: znów udaje, a ukryty model nie liczy pozy, w której by posprzątał
	if info.has("hold_to"):
		_hold_to = info["hold_to"]
	_unarmed = bool(info.get("from_corpse", false))
	if _unarmed and not _disguised:
		_disguise_w = 0.0                      # przebranie skończyło się na ciele, które wstało (corpse3d.gd `rise`)
	_lit_target = float(info.get("lit", 0.0)) if _disguised else 0.0
	_beam_back = float(info.get("lit_dx", 0.0)) * _face < 0.0
	_grounded_hint = int(bool(info["grounded"])) if info.has("grounded") else -1
	if _spec.get("climbs", false):
		_climb_info(info)
	_target_world_y = -float(info.get("target_y", NAN)) * PX
	_prey = float(info.get("prey", INF))
	_just_reset = false
	_fresh = maxf(0.0, _fresh - get_process_delta_time())      # tutaj, a nie w `pose`: poza kadrem poza się nie liczy, a trafienia tak
	if info.has("resets") and int(info["resets"]) != _resets:
		if _resets >= 0 and not _dead:                     # pierwsza wartość to tylko stan zastany (dołączający), martwego podnosi `revive`
			_drop_shout()
			_just_reset = true
			_fresh = WOUND_FRESH
			if _pins != null:                              # nowa próba misji: ciało bez ran z poprzedniej
				_clear_pins()
				_set_hp_frac(1.0)
		_resets = int(info["resets"])
	if info.has("washes"):
		_wash_info(info)
	_motion_remaining = float(info.get("windup_remaining", NAN)) if bool(info.get("winding", false)) else NAN
	_motion_duration = float(info.get("windup_duration", 0.0))
	_shouting = bool(info.get("shield", false))
	_channel_hurt = float(info.get("channel_hurt", 0.0))
	_heal_left = float(info.get("heal_left", 0.0))
	if bool(info.get("winding", false)):
		_motion_pending = String(info.get("motion_action", Motion.action(kind)))
	_throw_boulder = bool(info.get("throw_boulder", false)) and bool(info.get("winding", false))
	_throw_crate_rel = info.get("throw_crate_rel", Vector2.ZERO) as Vector2 if bool(info.get("winding", false)) else Vector2.ZERO

## Restart misji u Trzoska, Skoczka, Wołka i Rzeźnika: żywy nie przechodzi przez `revive`, więc rany i krew z pyska schodzą tutaj.
func _wash_info(info: Dictionary) -> void:
	var n := int(info["washes"])
	if _washes >= 0 and n != _washes and not _dead:        # martwego czyści `revive`; pierwszy odczyt to licznik zastany przez dołączającego, a nie restart
		_clear_pins()
		_clear_wounds()
		_clean_maw()
		_hit_seen = maxi(_hit_seen, int(info.get("hit_seq", -1)))      # trafienia sprzed restartu nie ranią już czystego ciała
		_back_level = -1.0                                 # Łupacz: lampa i grzbiet od razu zgodne z całą skorupą
		_break_snap = true
		_back_lift = Vector3.ZERO
	_washes = n

## Restart misji w środku zapowiedzi albo krzyku: żywy model nie dogrywa ich, tylko od razu czuwa.
func _drop_shout() -> void:
	_clip = ""
	_motion_name = ""
	_motion_pending = ""
	_motion_wind_clock = 0.0
	_motion_weight = 0.0
	_motion_values.clear()
	_motion_drawn = ""
	_xf_from.clear()
	_calm_hands()
	_calm_ears()

## Uszy, oczy i nasłuch od spokoju.
func _calm_ears() -> void:
	_shouting = false
	_hark_perk = 0.0
	_hark_fold = 0.0
	_hark_flash = 0.0
	_ear_at.fill(Vector2.ZERO)
	_lamp_w = 0.0
	_heed_w = 0.0
	heed = Vector3.ZERO

func clip_duration(clip: String) -> float:
	if clip == "attack" and _spec.get("burrow_clips", false):
		return EnemyDefs.Mole.RECOVERY
	return Motion.recovery(_motion_name) if clip == "attack" and _motion_name != "" else float(CLIP_DUR.get(clip, 0.42))

func motion_phase() -> String:
	if _spec.get("burrow_clips", false) and not _dead:
		if _clip == "attack":
			return "contact" if _clip_t <= 0.0001 else "recovery"
		if _swipe_recovery > 0.0:
			return "recovery"
		return "anticipation" if is_finite(_motion_remaining) else "idle"
	if _dead or _motion_weight < 0.001: return "idle"
	if _clip == "attack": return "contact" if _clip_t <= 0.0001 else "recovery"
	return "anticipation" if _prev_anim == "windup" else "cancelled"

func _advance_motion(delta: float, anim: String) -> void:
	var active := false
	if _sp == 4 and not _dead and _clip == "attack" and _motion_name in GESTURES and _motion_name != "shake":
		# wejście w ogłuszenie / zachwianie (sp=4) natychmiast przerywa gest alertu (np. `butcher_roar`), żeby nie nadpisywał pozy `stun`
		_start_blend()
		_clip = ""
		_motion_weight = 0.0
		_motion_values.clear()
		_motion_drawn = ""
	if anim == "windup" and not _dead and _clip == "attack" and is_finite(_motion_remaining) and _clip_t > MOTION_HANDOFF \
			and not _spec.get("burrow_clips", false) and not _spec.has("shout") and not (_motion_name == "summon_break" and _motion_pending == "summon"):
		# (przerwane wezwanie: zdarzenie wyprzedza u klienta stan, który jeszcze mówi o tym samym geście)
		# (`shout`: przerwa między krzykami jest dłuższa niż klip, więc zapowiedź w jego trakcie to zawsze spóźniona paczka stanu — krzyk trwa)
		# nowa zapowiedź w trakcie powrotu po geście (E2): powrót ustępuje jej z przejściem — do 1.7.890 zapowiedź pazura po krzyku
		# chowała się w powrocie klipu krzyku i cios przychodził bez widocznego zamachu
		_clip = ""
		_motion_wind_clock = 0.0
		_start_blend()
	if _spec.has("shout") and anim == "windup" and not _dead and _clip != "attack" and _shouting and not is_finite(_motion_remaining):
		_start_blend()
		_clip = "attack"
		_clip_t = float(_spec["shout"][0])
		_motion_name = Motion.action(kind)
		_motion_weight = 1.0 if clips_on else 0.0
	if _spec.has("shout") and _shouting and _clip == "attack":
		_clip_t = minf(_clip_t, float(_spec["shout"][1]))              # wydech dopiero po opadnięciu pola, także przy opóźnionych paczkach
	if anim == "windup" and not _dead and _clip != "attack":             # klip trafienia leży na wierzchu: przy serii trafień zapowiedź nadal musi być widoczna
		_motion_wind_clock += delta
		_motion_name = _motion_pending if _motion_pending != "" else Motion.action(kind)
		var contact := Motion.contact(_motion_name)
		_motion_time = contact * clampf(1.0 - _motion_remaining / maxf(_motion_duration, 0.001), 0.0, 0.999) if is_finite(_motion_remaining) else minf(_motion_wind_clock, contact * 0.999)
		active = _motion_name != ""
	elif _clip == "attack" and not _dead:
		_motion_time = Motion.contact(_motion_name) + _clip_t
		active = _motion_name != ""
	else:
		_motion_wind_clock = 0.0
	if active and _motion_drawn != "" and _motion_name != _motion_drawn and _motion_weight > 0.01:
		_start_blend()                                                 # inny gest, zanim poprzedni wygasł
	# SPEC `gesture_in` s: wolniejsze wejście gestu — złożone dłonie Kapłana (`clasp`) leżą ok. 1 m od pozy startowej gestu i przy 12/s
	# dłoń przeskakiwała 34 cm w pierwszej klatce zapowiedzi; wygaszanie zostaje 12/s
	var rate := 1.0 / float(_spec["gesture_in"]) if active and _spec.has("gesture_in") else 12.0
	_motion_weight = move_toward(_motion_weight, 1.0 if active and clips_on else 0.0, delta * rate)
	_motion_values = Motion.sample(_motion_name, _motion_time) if _motion_weight > 0.001 else {}
	if _motion_name == "cleave" and not _motion_values.is_empty():
		_cleave_low(delta)
		_cleave_wall(delta)
	_motion_drawn = _motion_name if _motion_weight > 0.001 else ""

## Zamach tasakiem pod niskim stropem: kanały klipu `cleave` przechodzą w `cleave_low`, a ciaśniej w `cleave_tight`, według najmniejszego
## prześwitu w zasięgu tasaka (CLEAVE_SPAN). Kładka niższa niż CLEAVE_TIGHT za plecami się nie liczy (tasak znad głowy idzie nad nią), a przed
## nim tak: gracz stoi pod nią, a ostrze znad głowy wbijało się w jej brzeg i ręka cofała się w kontakcie. Na początku zapowiedzi od razu, potem płynnie (wchodzi pod kładkę w trakcie zamachu).
func _cleave_low(delta: float) -> void:
	var want := Vector2.ZERO
	if ceiling.is_valid() and is_inside_tree():
		var fw := 1.0 if _face >= 0.0 else -1.0
		var room := CLEAVE_ROOM.y
		var dx := CLEAVE_SPAN.x
		while dx <= CLEAVE_SPAN.y:
			var r := _ceil_at(dx * fw, CLEAVE_ROOM.y)
			if r > (CLEAVE_STEP if dx > -body_half else CLEAVE_TIGHT.x):
				room = minf(room, r)
			dx += CLEAVE_PROBE
		want = Vector2(1.0 - smoothstep(CLEAVE_ROOM.x, CLEAVE_ROOM.y, room), 1.0 - smoothstep(CLEAVE_TIGHT.x, CLEAVE_TIGHT.y, room))
	_low_w = want if _motion_drawn != "cleave" else _low_w.move_toward(want, delta * 6.0)
	for v in [["cleave_low", _low_w.x], ["cleave_tight", _low_w.y]]:
		if float(v[1]) <= 0.001:
			continue
		var pose := Motion.sample(String(v[0]), _motion_time)
		for channel in pose:
			_motion_values[channel] = lerp(_motion_values[channel], pose[channel], float(v[1]))

## Zamach tasakiem przed murem (gracz przyparty do ściany): ostrze sięga w zamachu do CLEAVE_REACH.x px, a w gruncie i pod kładką do CLEAVE_REACH.y. Ile z tego
## wypada za ścianą, o tyle tułów (najwyżej CLEAVE_LEAN px) i dłonie cofają się płynnie jeszcze przed kontaktem. Sama ochrona `_arm_off_wall`
## cofała rękę w jednej klatce, a łokieć przeskakiwał o 14 px.
func _cleave_wall(delta: float) -> void:
	if not wall.is_valid() or not is_inside_tree():
		return
	var hit := Motion.contact("cleave")
	var fw := 1.0 if _face >= 0.0 else -1.0
	var rise := CLEAVE_RISE * sin(PI * _cleave_rise()) * _sq_wall
	var reach := lerpf(CLEAVE_REACH.x, CLEAVE_REACH.y, maxf(_low_w.y, smoothstep(hit - 0.01, hit + CHOP_T, _motion_time))) + rise
	var need := maxf(reach - _wall_at(fw, CLEAVE_STEP, SQUEEZE_WALL, CLEAVE_REACH.x), 0.0) * smoothstep(hit - 0.16, hit - 0.03, _motion_time)
	# stopień niższy niż dłoń: ostrze mija go w zamachu górą, dopiero na dole trafia w jego bok
	need = maxf(need, maxf(CLEAVE_REACH.y + rise - _wall_at(fw, 2.0, CLEAVE_STEP, CLEAVE_REACH.x), 0.0) * smoothstep(hit - 0.12, hit - 0.01, _motion_time))
	# ściana pojawia się albo znika (wskakuje na stopień, odwraca się): najwyżej CLEAVE_LET px/s; w obrocie sonda zmienia stronę, więc waży |_face|
	need *= absf(_face)
	need = move_toward(_cleave_need, need, CLEAVE_LET * delta) if _motion_drawn == "cleave" else need
	_cleave_need = need
	if need <= 0.0:
		return
	var unit := PX / _scale / _sk.get_bone_global_rest(_b["Hips"]).origin.y       # px → jednostki klipu (wysokość bioder)
	_motion_values["shift"] = float(_motion_values["shift"]) - minf(need, CLEAVE_LEAN) * unit
	for hand in ["hR", "hL"]:
		_motion_values[hand] = (_motion_values[hand] as Vector3) - Vector3(need * unit, 0.0, 0.0)

## Przejście z bieżącej pozy (E2): od tej klatki przez XF_T s poza mieszana z migawką ostatniej.
func _start_blend(dur := XF_T) -> void:
	if _last_p.is_empty() or _skipped or _dead or not _is_biped():
		return
	_xf_from = _last_p.duplicate()
	for key in _sq_add:                                       # przysiad pod kładką dolicza `_squeeze_pose` także do mieszanej pozy: dwa razy to skok głowy o 13 px
		_xf_from[key] = float(_xf_from[key]) - float(_sq_add[key])
	_xf_t = 0.0
	_xf_len = dur

static func _blend_from(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var o := b.duplicate()
	for key in b:
		if a.has(key) and typeof(a[key]) == typeof(b[key]) and (b[key] is float or b[key] is Vector3):
			o[key] = lerp(a[key], b[key], k)
	return o

func _authored_biped(p: Dictionary) -> Dictionary:
	var out := p.duplicate()
	var height := _sk.get_bone_global_rest(_b["Hips"]).origin.y
	for channel in _motion_values:
		var key: String = "hk" if channel == "head" else String(channel)
		if not out.has(key): continue
		var value = _motion_values[channel]
		if key in ["hR", "hL"]: value = Vector3(_x0, 0, 0) + (value as Vector3) * height
		elif key in ["drop", "fR", "fL", "shift", "sway"]: value *= height
		# Rzeźnik po ciosie od razu rusza za graczem: w marszu stopy oddają wykrok krokom chodu, inaczej sunąłby na nieruchomych nogach
		var w := _motion_weight * (1.0 - _gait_w) if (_motion_name == "cleave" or _spec.has("run_through")) and key in ["fR", "fL"] else _motion_weight
		out[key] = lerp(out[key], value, w)
	if kind == "stalker" and _motion_name == "grab":
		var progress := _motion_time / maxf(Motion.contact("grab"), 0.001)
		var reach := smoothstep(0.68, 0.99, progress)
		if progress > 1.0: reach *= 1.0 - smoothstep(0.35, 1.0, (progress - 1.0) * Motion.contact("grab") / Motion.recovery("grab"))
		reach *= _motion_weight
		var world_y := _target_world_y if is_finite(_target_world_y) else global_position.y + 1.2
		var target := _sk.global_transform.affine_inverse() * Vector3(global_position.x, world_y, global_position.z)
		var lower := 0.0
		for hand in ["hR", "hL"]:
			var goal: Vector3 = out[hand]
			lower = maxf(lower, maxf(goal.y - target.y, 0.0) * 0.28)
			goal.y = lerpf(goal.y, target.y, reach)
			goal.x = lerpf(goal.x, _x0 + height * 0.50, reach)
			out[hand] = goal
		out["drop"] = float(out["drop"]) + minf(lower, height * 0.28) * reach
		out["lean"] = float(out["lean"]) + 6.0 * reach
	if kind == "wolek" and _motion_name == "throw" and _throw_crate_rel != Vector2.ZERO and _motion_time < Motion.contact("throw"):
		var prog := _motion_time / maxf(Motion.contact("throw"), 0.001)
		var reach_w := smoothstep(0.05, 0.28, prog) * (1.0 - smoothstep(0.45, 0.75, prog)) * _motion_weight
		var rel_x := clampf(_throw_crate_rel.x * (1.0 if _face >= 0.0 else -1.0) / 36.0, -0.35, 0.45)
		var rel_y := clampf(-_throw_crate_rel.y / 36.0, -0.25, 0.35)
		for hand in ["hR", "hL"]:
			var goal: Vector3 = out[hand]
			goal.x += rel_x * height * 0.45 * reach_w
			goal.y += rel_y * height * 0.40 * reach_w
			out[hand] = goal
	return out

## Punkty próbkowania podłoża; widok pyta fizykę 2D, model nie uruchamia fizyki 3D.
func ground_probes() -> Dictionary:
	var points := {}
	if _sk == null or _is_non_mixamo(): return points
	if _spec.get("quad", false):
		for key in _q_limbs:
			points[key] = _sk.global_transform * _gp(_q_limbs[key][4]).origin
		return points
	for side in ["Right", "Left"]:
		points[side] = _sk.global_transform * _gp(_b[side + "Foot"]).origin
		if _spec.get("crawler", false):
			points[side + "Hand"] = _sk.global_transform * _gp(_b[side + "Hand"]).origin
	for key in _edge_ask:
		if points.has(key):
			var ask: Array = _edge_ask[key]                            # gdzie kończyna stałaby bez poprawki, a w kroku — gdzie stanie
			points[key].x = float(ask[1]) + (0.0 if ask[0] else global_position.x)
	return points

## Stopy przy krawędzi stają na gruncie (SPEC `edge_feet`; view3d.gd `_edge_foot`).
func edge_feet() -> bool:
	return bool(_spec.get("edge_feet", false))

func _ground_y(side: String) -> float:
	if _ground_cache.has(side): return float(_ground_cache[side])
	var rest := _sk.get_bone_global_rest(_b[side + "Foot"])
	if not _sole_points.has(side):
		return rest.origin.y + float((ground_profile.get(side, {}) as Dictionary).get("height", 0.0)) / _scale
	var point := _sk.global_transform * rest.origin
	point.y = _sole_floor(side, rest.basis)
	var height := (_sk.global_transform.affine_inverse() * point).y
	_ground_cache[side] = height
	return height

## Klucz tego, co zależy od siatki albo szkieletu (podeszwy, przeliczone klipy): rodzaj, a u Mimika, który chodzi w modelach graczy, plik modelu.
## Wspólny klucz dawał każdemu strojowi stopy i krok tego, który stanął na mapie pierwszy: po mężczyźnie kobieta biegła z ciałem 10 cm obok.
func _skin_key() -> String:
	return _model.scene_file_path if data_role(kind) != "" else kind

## Rzeczywiste punkty skóry łapy, względem kości podporowej; uwzględniają inverse bind,
## także przesunięcie bind pose Trzoska. Obliczane raz na model, nie na klatkę.
func _prepare_soles() -> void:
	var of := _skin_key()
	if _sole_cache.has(of):
		_sole_points = _sole_cache[of][0]
		_sole_samples = _sole_cache[of][1]
		return
	var anchors := {}
	if _spec.get("quad", false):
		for key in _q_limbs: anchors[key] = _q_limbs[key][3]
	elif not _spec.get("crawler", false) and _b.has("RightFoot"):
		for side in ["Right", "Left"]: anchors[side] = _b[side + "Foot"]
	if anchors.is_empty(): return
	var clouds := {}
	var skin_clouds := {}
	var to_anchor := {}
	for key in anchors:
		clouds[key] = []
		skin_clouds[key] = []
		to_anchor[key] = _sk.get_bone_global_rest(anchors[key]).affine_inverse()
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.skin == null or mi.mesh == null: continue
		var xf := _transform_under(_sk, _model).affine_inverse() * _transform_under(mi, _model)
		# Kość wiązania, jej poza i stopa, do której należy — raz na wiązanie. Większość wierzchołków (tułów, ręce, głowa) odpada na pierwszym
		# spojrzeniu; liczenie każdego z nich kosztowało 0,1–0,3 s na rodzaj przy każdym wczytaniu mapy.
		var bind_bone := PackedInt32Array()
		var bind_rest: Array[Transform3D] = []
		var bind_keys: Array[Array] = []
		var on_foot := PackedByteArray()
		for bind in mi.skin.get_bind_count():
			var bone := mi.skin.get_bind_bone(bind)
			if bone < 0: bone = _sk.find_bone(mi.skin.get_bind_name(bind))
			bind_bone.append(bone)
			bind_rest.append(_sk.get_bone_global_rest(bone) * mi.skin.get_bind_pose(bind) if bone >= 0 else Transform3D.IDENTITY)
			var name := String(_sk.get_bone_name(bone)) if bone >= 0 else ""
			bind_keys.append(anchors.keys().filter(func(key: String) -> bool:
				return name.begins_with(key) and (name.ends_with("Limb_3") or name.ends_with("Limb_4")) if _spec.get("quad", false) else key in name and ("Foot" in name or "Toe" in name)))
			on_foot.append(int(not bind_keys[bind].is_empty()))
		if not on_foot.has(1): continue
		for surface in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_BONES] == null: continue
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / vertices.size()
			for vertex in vertices.size():
				var first := vertex * per
				var support := {}
				for index in range(first, first + per):
					if on_foot[bones[index]] == 0 or weights[index] < 0.0001: continue
					for key in bind_keys[bones[index]]: support[key] = float(support.get(key, 0.0)) + weights[index]
				if support.is_empty() or support.values().max() < 0.4: continue
				var at := xf * vertices[vertex]
				var point := Vector3.ZERO
				var skin_sample := []
				for index in range(first, first + per):
					var bind := bones[index]
					if weights[index] < 0.0001 or bind_bone[bind] < 0: continue
					point += bind_rest[bind] * at * weights[index]
					skin_sample.append([bind_bone[bind], mi.skin.get_bind_pose(bind) * at, weights[index]])
				for key in support:
					if support[key] >= 0.4:
						clouds[key].append(to_anchor[key] * point)
						skin_clouds[key].append(skin_sample)
	# Otoczka z 26 skrajnych punktów zachowuje palce i piętę bez kosztu całej siatki.
	for key in clouds:
		if (clouds[key] as Array).is_empty(): continue
		var cloud := PackedVector3Array(clouds[key])
		var points := []
		var samples := []
		var selected := []
		for x in [-1.0, 0.0, 1.0]:
			for y in [-1.0, 0.0, 1.0]:
				for z in [-1.0, 0.0, 1.0]:
					var direction := Vector3(x, y, z)
					if direction == Vector3.ZERO: continue
					var best_index := 0
					var best_dot := cloud[0].dot(direction)
					for index in cloud.size():
						var dot := cloud[index].dot(direction)
						if dot > best_dot:
							best_dot = dot
							best_index = index
					var best := cloud[best_index]
					if not best in points:
						points.append(best)
						samples.append(skin_clouds[key][best_index])
						selected.append(best_index)
		# Dolna powierzchnia zawiera też punkty o mieszanych wagach piszczeli i palców.
		# Po zgięciu nogi skrajny punkt skóry nie musi być skrajnym punktem rest pose.
		var bottom := range(cloud.size())
		var rest_basis := _sk.get_bone_global_rest(anchors[key]).basis
		var heights := PackedFloat32Array()
		for point in cloud: heights.append((rest_basis * point).y)
		bottom.sort_custom(func(a: int, b: int) -> bool: return heights[a] < heights[b])
		# Gęste UV dają wiele kopii tego samego punktu. Limit dotyczy
		# pozycji geometrycznych, aby 64 próbki obejmowały całą podeszwę.
		var bottom_positions: Dictionary = {}
		for index in bottom:
			var position_key := Vector3i((cloud[index] * 100000.0).round())
			if bottom_positions.has(position_key): continue
			bottom_positions[position_key] = true
			if not index in selected:
				samples.append(skin_clouds[key][index])
				selected.append(index)
			if bottom_positions.size() >= 64: break
		if bool(_spec.get("body_motion", false)):
			# Mieszane wagi mogą obniżyć środek podeszwy, a nie jej punkt
			# najniższy w rest pose. Próba na siatce 8x8 pokrywa piętę i palce.
			var low := Vector2(INF, INF)
			var high := Vector2(-INF, -INF)
			var projected: Array[Vector3] = []
			for point in cloud:
				var pos := rest_basis * point
				projected.append(pos)
				low = low.min(Vector2(pos.x, pos.z))
				high = high.max(Vector2(pos.x, pos.z))
			var span := (high - low).max(Vector2(0.0001, 0.0001))
			var grid: Dictionary = {}
			for index in projected.size():
				var pos := projected[index]
				var at := Vector2i(clampi(int((pos.x - low.x) / span.x * 8.0), 0, 7), clampi(int((pos.z - low.y) / span.y * 8.0), 0, 7))
				if not grid.has(at) or pos.y < projected[int(grid[at])].y: grid[at] = index
			for index in grid.values():
				if not int(index) in selected:
					samples.append(skin_clouds[key][int(index)])
		_sole_points[key] = points
		_sole_samples[key] = samples
	_sole_cache[of] = [_sole_points, _sole_samples]

func _sole_floor(key: String, foot_basis: Basis) -> float:
	var offset := 0.0
	var first := true
	var basis := _sk.global_transform.basis * foot_basis
	for point in _sole_points.get(key, []):
		var height := (basis * (point as Vector3)).y
		if first or height < offset: offset = height
		first = false
	return global_position.y + float((ground_profile.get(key, {}) as Dictionary).get("height", 0.0)) - offset + 0.003

## Mała próbka faktycznie skinned wierzchołków wykrywa wpływ piszczeli/palców,
## którego nie opisuje sztywna otoczka kości stopy. Nie modyfikujemy wag ani długości kości.
func _sole_penetration(key: String) -> float:
	return clampf(_sole_depth(key), 0.0, 0.12)

## m w świecie, ze znakiem: dodatnie — podeszwa pod gruntem, ujemne — nad nim.
func _sole_depth(key: String) -> float:
	if (_sole_samples.get(key, []) as Array).is_empty(): return 0.0
	var ck := _skin_key() + "/" + key
	var skin: SkinHull.Flat = _sole_flat_cache.get(ck)
	if skin == null:
		skin = SkinHull.Flat.new(_sole_samples[key])
		_sole_flat_cache[ck] = skin
	var lowest := skin.aim(_sk, _sk.global_transform).lowest()
	return global_position.y + float((ground_profile.get(key, {}) as Dictionary).get("height", 0.0)) + 0.003 - lowest

## Kości-liście postaci gracza (ANIM_QUALITY_PLAN.md A5: skręt rąk, sprężyny ekwipunku) → rodzic. Nie mają własnej otoczki: ich wagi liczą się
## do rodzica jak przed podziałem wag, więc główna kość próbki i zestaw skrajnych punktów są te same co bez nich (zwłoki leżą jak dawniej).
func _hull_owner_map() -> Dictionary:
	return SkinHull.owner_map(_sk)

## Główna kość próbki otoczki (największa waga, liście doliczone do rodzica).
func _hull_main(sample: Array, owner_of: Dictionary) -> int:
	return SkinHull.main_of(sample, owner_of)

## Co który wierzchołek siatki bierze otoczka skóry. 2 wystarcza gęstym siatkom wrogów; zwłoki (corpse3d.gd) biorą każdy — przy co drugim
## skrajne punkty zależały od kolejności wierzchołków po imporcie (łatka GLB z wagami kości skrętu ją zmieniła), a z nimi ułożenie ciała.
var hull_stride := 2

## Otoczka całej skóry (skin_hull.gd `build`): dla każdej kości skrajne punkty jej wierzchołków w 50 kierunkach (rogi, pięści, garb),
## jak próbki podeszwy. Liczona raz na rodzaj przy budowie modelu (SPEC `death_floor`, ok. 40 ms); koszt w klatce upadku to kilkaset punktów,
## nie cała siatka.
func _prepare_hull() -> void:
	_floor_cand.clear()
	_hull_key = kind + model_path + ",".join(hull_skip) + "/%d" % hull_stride
	var file := String(_spec.get("hull", "")) if model_path == "" and hull_skip.is_empty() else ""
	_hull = SkinHull.from_file(file, _sk, _hull_key) if file != "" else []
	if _hull.is_empty():
		_hull = SkinHull.build(_model, _sk, hull_skip, hull_stride, _hull_key)
	_skin_flat = SkinHull.flat(_hull)
	SkinHull.mains_for(_hull_key, _hull, _sk)
	if _spec.has("tail"):
		_mark_tail()

## Otoczka w zwartych tablicach (skin_hull.gd `Flat`) z pozami kości w układzie `to` (szkielet → układ, w którym liczymy).
func _skin_in(to: Transform3D) -> SkinHull.Flat:
	if _skin_flat == null or not is_same(_skin_flat.hull, _hull):      # Łupacz po pęknięciu płyty ma inną otoczkę (`_break_hull`)
		_skin_flat = SkinHull.flat(_hull)
	return _skin_flat.aim(_sk, to)

## Główne kości próbek `_hull` z pamięci na model (skin_hull.gd `mains_for`) — nie liczone od nowa w klatce śmierci.
func _hull_mains() -> PackedInt32Array:
	if _hull.is_empty():
		_prepare_hull()
	return SkinHull.mains_for(_hull_key, _hull, _sk)

## Broń przypięta do dłoni (SPEC `death_blade`): oś od rękojeści do czubka i szerokość ostrza w przestrzeni kości dłoni. Oś: od kości dłoni
## do najdalszego wierzchołka broni; szerokość: ku wierzchołkowi najdalszemu od tej osi (krawędź albo grzbiet). Tasak v1 wisiał ostrzem
## w dół (oś = od najwyższego do najniższego wierzchołka), v2 trzymany w pazurach sterczy w przód — kierunek z geometrii działa dla obu.
func _prepare_blade() -> void:
	var arrays := _mesh.mesh.surface_get_arrays(int(_spec["death_blade"]["surface"]))
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var bone := _mesh.skin.get_bind_bone(bones[0])
	if bone < 0: bone = _sk.find_bone(_mesh.skin.get_bind_name(bones[0]))
	var bind := _mesh.skin.get_bind_pose(bones[0])
	var grip := bind.affine_inverse().origin                      # kość dłoni w przestrzeni siatki
	var tip := vertices[0]
	for v in vertices:
		if v.distance_squared_to(grip) > tip.distance_squared_to(grip): tip = v
	var along := (tip - grip).normalized()
	var side := Vector3.ZERO
	for v in vertices:
		var off := (v - grip) - along * (v - grip).dot(along)
		if off.length_squared() > side.length_squared(): side = off
	var axis := (bind.basis * along).normalized()
	var width := bind.basis * side
	# [3]: skrajne wierzchołki broni w 26 kierunkach (przestrzeń kości) — czubek, krawędź i grzbiet ostrza dla `_clamp_blade`
	var xf := _transform_under(_sk, _model).affine_inverse() * _transform_under(_mesh, _model)
	# raz na model: dla każdego Rzeźnika od nowa zatrzymywało grę na ok. 40 ms
	var key := kind + model_path
	var extreme := {}
	for v in (vertices if not _blade_points.has(key) else PackedVector3Array()):
		var q := bind * (xf * v)
		for x in [-1.0, 0.0, 1.0]:
			for y in [-1.0, 0.0, 1.0]:
				for z in [-1.0, 0.0, 1.0]:
					var d := Vector3(x, y, z)
					if d != Vector3.ZERO and (not extreme.has(d) or q.dot(d) > (extreme[d] as Vector3).dot(d)):
						extreme[d] = q
	var pts: Array[Vector3] = []
	for q in extreme.values():
		if not pts.has(q):
			pts.append(q)
	if _blade_points.has(key):
		pts.assign(_blade_points[key])
	else:
		_blade_points[key] = pts.duplicate()
	_blade = [bone, axis, (width - axis * width.dot(axis)).normalized(), pts]
	_blade_len = (tip - grip).length()
	if (_spec["death_blade"] as Dictionary).has("rest_lean"):
		_mark_weapon_skin(bind * xf, vertices)
		_mark_blade_edge(bind * xf, vertices, arrays[Mesh.ARRAY_INDEX])
	_held_bones = {}
	var held: Array[int] = [bone]
	while not held.is_empty():
		var next: int = held.pop_back()
		_held_bones[next] = true
		held.append_array(_sk.get_bone_children(next))
	var spec_blade: Dictionary = _spec["death_blade"]
	if spec_blade.has("rest_dir"):
		var hb := _sk.get_bone_global_rest(bone).basis.orthonormalized()
		var want := Vector3(float(spec_blade["rest_dir"][0]), float(spec_blade["rest_dir"][1]), float(spec_blade["rest_dir"][2])).normalized()
		var turn := Basis(Quaternion((hb * axis).normalized(), want))
		_blade_fix = hb.inverse() * turn * hb

## SPEC `tail` [x, y] (m modelu w spoczynku): skóra dalej za plecami niż x i niżej niż y to wiszący ogon. Zwłoki leżące na grzbiecie nie opierają się
## na nim jak na kołku (Żerca wisiał 1,5 px nad ziemią): sztywny ogon wchodzi pod nimi w grunt, jak broń w dłoni zwłok nie podpiera ciała (`_weapon_skin`).
func _mark_tail() -> void:
	if not _weapon_cache.has(_hull_key):
		var marks := PackedByteArray()
		marks.resize(_hull.size())
		for i in _hull.size():
			var at := Vector3.ZERO
			for influence: Array in _hull[i]:
				at += _sk.get_bone_global_rest(influence[0]) * (influence[1] as Vector3) * float(influence[2])
			marks[i] = int(at.x < float(_spec["tail"][0]) and at.y < float(_spec["tail"][1]))
		_weapon_cache[_hull_key] = [marks, {}]
	_weapon_skin = _weapon_cache[_hull_key][0]

## Próbki otoczki `_hull`, które są bronią, a nie skórą (`_weapon_skin`): wierzchołki powierzchni broni w przestrzeni kości dłoni.
func _mark_weapon_skin(to_bone: Transform3D, vertices: PackedVector3Array) -> void:
	if _hull.is_empty():
		_prepare_hull()
	if not _weapon_cache.has(_hull_key):
		var own := {}
		for v in vertices:
			own[(to_bone * v).snapped(Vector3.ONE * 0.0001)] = true
		var marks := PackedByteArray()
		var found := {}
		marks.resize(_hull.size())
		for i in _hull.size():
			var sample: Array = _hull[i]
			if sample.size() == 1 and int(sample[0][0]) == int(_blade[0]) and own.has((sample[0][1] as Vector3).snapped(Vector3.ONE * 0.0001)):
				marks[i] = 1
				found[(sample[0][1] as Vector3).snapped(Vector3.ONE * 0.0001)] = true
		_weapon_cache[_hull_key] = [marks, found]
	_weapon_skin = _weapon_cache[_hull_key][0]
	_weapon_points = _weapon_cache[_hull_key][1]

## `_rest_points`: skrajne punkty broni (`_blade[3]`) i oba brzegi ostrza co BLADE_EDGE — same końce nie widzą rogu skały ani ciała pod środkiem.
func _mark_blade_edge(to_bone: Transform3D, vertices: PackedVector3Array, index: PackedInt32Array) -> void:
	var own: Array = _weapon_cache[_hull_key]
	if own.size() < 3:
		var axis: Vector3 = _blade[1]
		var width: Vector3 = _blade[2]
		var out := PackedVector3Array(_blade[3])
		var last := INF
		for pt: Vector3 in _blade[3]:
			last = minf(last, -pt.dot(axis))
		var rows := floori((-last - BLADE_FROM) / BLADE_EDGE)
		var low := []
		var high := []
		low.resize(rows + 1)
		high.resize(rows + 1)
		for i in range(0, index.size(), 3):
			for k in 3:
				var a := to_bone * vertices[index[i + k]]
				var b := to_bone * vertices[index[i + (k + 1) % 3]]
				if a.dot(axis) > b.dot(axis):
					continue                               # każda krawędź jest w dwóch trójkątach, raz w każdą stronę
				for j in range(maxi(ceili((a.dot(axis) - BLADE_FROM) / BLADE_EDGE), 0), mini(floori((b.dot(axis) - BLADE_FROM) / BLADE_EDGE), rows) + 1):
					var q := a.lerp(b, clampf((BLADE_FROM + j * BLADE_EDGE - a.dot(axis)) / maxf((b - a).dot(axis), 0.0001), 0.0, 1.0))
					if low[j] == null or q.dot(width) < (low[j] as Vector3).dot(width):
						low[j] = q
					if high[j] == null or q.dot(width) > (high[j] as Vector3).dot(width):
						high[j] = q
		for q in low + high:
			if q != null:
				out.append(q)
		own.append(out)
	_rest_points = own[2]

## Klipy i ruch `cleave` (kąty `wristR`) ułożono pod tasak, którego oś w pozie spoczynkowej szła w kierunku `death_blade.rest_dir`
## (przestrzeń szkieletu: +x przód, +y góra, +z kamera). Rękojeść na osi pięści (`rig_trellis.py --attach`, 1.7.811) obróciła ostrze
## względem dłoni o ok. 30° — na końcu ciosu celowało w górę, a zamach unosił je słabiej. Dłoń z bronią dostaje stały obrót lokalny
## (najkrótszy od osi ostrza w spoczynku do `rest_dir`) we wszystkich stanach, przed `_face_blade` i `_lay_blade`: ostrze idzie
## względem przedramienia jak przy starym chwycie, a pięść zgina się w nadgarstku.
func _aim_blade() -> void:
	if _blade.is_empty() or _blade_fix == Basis.IDENTITY: return
	var hand: int = _blade[0]
	_set_global_basis(hand, _gp(hand).basis * _blade_fix)

## Obrót dłoni tak, by oś ostrza celowała w `d` (układ wroga: +x przód, +y góra, +z strona kamery) przy zachowaniu płazu ku kamerze
## (używane w `stun_dir`, raport Rzeznik-AAA A4: w ogłuszeniu ostrze zwisa ciężko przy kolanie, zamiast leżeć płasko bokiem jak we śnie).
func _aim_blade_dir(weight: float, d: Array) -> void:
	if _blade.is_empty() or weight <= 0.001:
		return
	var hand: int = _blade[0]
	_set_global_basis(hand, _blade_toward(_gp(hand).basis.orthonormalized(), weight, d))

## Obrót dłoni `basis` (układ szkieletu) z ostrzem skierowanym w `d` z wagą `weight` (`_aim_blade_dir`).
func _blade_toward(basis: Basis, weight: float, d: Array) -> Basis:
	var to_skeleton := _transform_under(_sk, self).basis.orthonormalized().inverse()
	var want := (to_skeleton * Vector3(float(d[0]), float(d[1]), float(d[2]))).normalized()
	var cur := (basis * (_blade[1] as Vector3)).normalized()
	if cur.angle_to(want) < 0.001:
		return basis
	return basis.slerp((Basis(Quaternion(cur, want)) * basis).orthonormalized(), weight)

## Waga `wall_dir` (ostrze pionowo przed murem na końcu niskiego korytarza): klip ją wyłącza, a powrót po ciosie tasakiem unosi ostrze przez
## całe 0,4 s — samo wygaszenie klipu obracało je o 90° w 5 klatek.
func _wall_aim() -> float:
	return _sq_wall * _wall_w

## Raz na klatkę: klip i stany z własnym kierunkiem ostrza (`stun_dir`, `charge_dir`, `skid_dir`) przejmują je od `wall_dir` i oddają płynnie
## (WALL_RATE). Bez tego w ogłuszeniu i poślizgu dwa kierunki ciągną tasak w przeciwne strony: `_ease_blade` nie da mu przeskoczyć, ale krąży.
func _wall_step() -> void:
	if not (_spec.get("death_blade", {}) as Dictionary).has("wall_dir"):
		return
	var sum := 0.0
	for n in _w:
		sum += float(_w[n])
	var own := (float(_w.get("stun", 0.0)) + float(_w.get("charge", 0.0)) + float(_w.get("skid", 0.0))) / maxf(sum, 0.0001)
	var want := (1.0 - own) * maxf(1.0 - _motion_weight, _cleave_rise() if _motion_name == "cleave" else 0.0)
	_wall_w = move_toward(_wall_w, want, WALL_RATE * _pose_dt) if _blade_was != Vector3.ZERO else want

## 0..1: ostrze po ciosie wraca w górę (`_wall_aim`).
func _cleave_rise() -> float:
	var hit := Motion.contact("cleave")
	return smoothstep(hit + 0.25, hit + 0.65, _motion_time)

## Przekształcenie dłoni z bronią z pozy po IK do pozy rysowanej (`_aim_blade`, przed ścianą w niskim korytarzu też `wall_dir`):
## ściana i strop mierzą broń i palce tam, gdzie będą widoczne.
func _blade_aim() -> Transform3D:
	var hp := _gp(int(_blade[0]))
	var basis := hp.basis * _blade_fix
	var w := _wall_aim()
	if w > 0.001:
		basis = _blade_toward(basis.orthonormalized(), w, _spec["death_blade"]["wall_dir"])
	return Transform3D(basis, hp.origin) * hp.affine_inverse()

## Dłoń obraca broń tak, by leżała płasko (szerokością poziomo) w kierunku `dir` (układ wroga: +x przód, +z strona kamery) —
## w przewrocie nie podpiera zwłok ostrzem (`death_blade.dir`), we śnie leży przed przykucniętym zamiast wbijać się w podłogę (`sleep_dir`).
func _lay_blade(weight: float, d: Array) -> void:
	if _blade.is_empty() or weight <= 0.0: return
	var to_skeleton := _transform_under(_sk, self).basis.orthonormalized().inverse()
	var axis := (to_skeleton * Vector3(float(d[0]), float(d[1]), float(d[2]))).normalized()
	var width := (to_skeleton * Vector3.UP).cross(axis).normalized()
	var bone_axis: Vector3 = _blade[1]
	var bone_width: Vector3 = _blade[2]
	var target := Basis(axis, width, axis.cross(width)) * Basis(bone_axis, bone_width, bone_axis.cross(bone_width)).inverse()
	var hand: int = _blade[0]
	_set_global_basis(hand, _gp(hand).basis.orthonormalized().slerp(target, weight))

## Zwłoki: broń w dłoni kładzie się na gruncie płazem do kamery, oparta górną krawędzią o ciało (SPEC `death_blade.rest_lean`, stopnie od pionu;
## raport Rzeznik-AAA A7). Fizyka rąk obracała dłoń po `_lay_blade`, więc tasak leżał kantem do kamery i przechodził przez twarz. Oś idzie w przód
## i lekko od ciała, a w dół tyle, żeby ostrze dotknęło gruntu. Pięść obrócona na rękojeści potrzebuje więcej miejsca pod nadgarstkiem niż w fizyce:
## unosi go IK ręki (najniższy punkt pięści na gruncie), a nie całe ciało (`_hull_lowest_in`).
func _rest_blade() -> void:
	if _blade.size() < 4 or not (_spec["death_blade"] as Dictionary).has("rest_lean"):
		return
	var weight := smoothstep(REST_BLADE.x, REST_BLADE.y, _dead_t / _death_dur())
	var hand: int = _blade[0]
	var xf := _transform_under(_sk, self)
	var turn := xf.basis.orthonormalized()
	var size := xf.basis.x.length()
	var at := xf * _gp(hand).origin
	var basis := _gp(hand).basis.orthonormalized()
	var axis: Vector3 = _blade[1]
	var width: Vector3 = _blade[2]
	var local := Basis(axis, width, axis.cross(width)).inverse()
	if _rest_side == 0.0 and weight > 0.0:        # strona raz na śmierć: ruch dłoni w fizyce przerzucałby ostrze w pół układania
		_rest_side = 1.0 if at.z >= (xf * _gp(_b["Hips"]).origin).z else -1.0
	var out := _rest_side
	var lean := deg_to_rad(float(_spec["death_blade"]["rest_lean"]))
	var over: RefCounted = _ragdoll if _ragdoll != null and _ragdoll.valid() else null     # podpora: uskok, brzeg kałuży, inne zwłoki
	var side := String(_spec["grip"])
	var from := xf * _gp(_b[side + "Arm"]).origin
	var reach := (float(_arm_len[side][0]) + float(_arm_len[side][1])) * size
	if _rest_fist.is_empty():
		_rest_fist = _fist_points(hand)
	var yaw := REST_BLADE_YAW                     # przed murem ostrze skręca wzdłuż niego: tyle, żeby czubek się zmieścił
	var room := INF
	# dłoń bywa na wysokości wierzchu stopnia i drga: raz wybrane „na stopniu” albo „przed nim” zmienia się dopiero po wyraźnym ruchu
	# (u ciała ze spóźnioną fizyką upadek zaczyna się od niej)
	var keep := REST_BLADE_KEEP.x if _dead_t - (_rag_t0 if over != null else 0.0) < REST_BLADE.y * _death_dur() else REST_BLADE_KEEP.y
	_rest_over = clampf(_rest_over, at.y - keep, at.y + keep) if is_finite(_rest_over) else at.y + REST_BLADE_KEEP.x
	if over != null:
		var span := size * _blade_len
		# na stopień, w którym tkwi, tylko gdy ręka tam sięga; inaczej w przód, za jego koniec (`fore`)
		var top: float = over.sunk_top(at, span)
		if weight > 0.0 and is_finite(top) and Vector3(at.x, top + REST_BLADE_OVER, at.z).distance_to(from) > reach and is_finite(over.way_out(at)):
			_rest_past = true
		# bark leży już na stopniu, a dłoń zwisa przed jego licem: ręka nie cofnie broni od lica, więc kładzie ją na wierzchu
		var hung_on: float = over.hung_top(at, from) if weight > 0.0 else -INF
		if is_finite(hung_on) and Vector3(at.x, hung_on + REST_BLADE_OVER, at.z).distance_to(from) < reach:
			top = maxf(top, hung_on)
		_rest_over = minf(_rest_over, at.y + REST_BLADE_KEEP.x) if _rest_past else maxf(_rest_over, top + 0.01)
		over.prop(at, span + 0.1, _rest_over)
		room = over.room_ahead(Vector3(at.x, _rest_over, at.z), span + 0.1)
		yaw = maxf(yaw, acos(clampf((room - 0.05) / span, 0.0, 1.0)))
		# …ale nie dalej niż do krawędzi gruntu od strony kamery i do tylnej ściany: resztę odsuwa od muru ręka (`back`)
		var deep := (REST_BLADE_DEPTH.y if out == signf(_face_goal) else -REST_BLADE_DEPTH.x) - 0.05 - at.z * out
		yaw = minf(yaw, asin(clampf(deep / span, 0.0, 1.0)))
	# płaz skręca razem z osią: bez tego przy murze (oś w głąb) normalna i oś się zrównywały i ostrze przerzucało się na drugą stronę. Zwrot
	# płazu stały: rękojeść z łańcuszkiem w dół (z chwilowego obrotu dłoni po szarży i we śnie sterczała metr nad ziemią)
	var front := -Vector3(-sin(yaw) * cos(lean) * out, sin(lean) * out, cos(yaw) * cos(lean))
	var best := Basis.IDENTITY
	var air := 0.0                                # m: tyle ostrze w najlepszym ułożeniu wisi nad podporą
	var high := minf(_rest_pitch + REST_BLADE_STEP, REST_BLADE_PITCH.x)      # w ruchu tuż nad ułożeniem z poprzedniej klatki
	var step := -REST_BLADE_STEP
	var placed := false
	var keeps := is_finite(_rest_pitch)          # najpierw ułożenie z poprzedniej klatki: szukanie od nowa mijało co drugą klatkę wąską podporę
	# podpora pod bronią liczy się tam, dokąd ręka ją odsunęła w poprzedniej klatce. Odsunięta dłoń bywa poza zasięgiem ręki, a wtedy IK trzyma
	# ją wyżej: ostrze pochyla się z tej wysokości
	var shift := _rest_shift
	var held := at + shift - from
	var hung := at + shift + Vector3(0.0, maxf((from + held.limit_length(reach)).y - at.y, 0.0), 0.0)
	while weight > 0.0 and step < -0.003:         # w dół krokami do pierwszego pod gruntem, potem połowienie ostatniego kroku
		var pitch := _rest_pitch if keeps else high + (step if placed else 0.0)
		var dir := Vector3(cos(pitch) * cos(yaw), sin(pitch), cos(pitch) * sin(yaw) * out)
		var normal := (front - dir * dir.dot(front)).normalized()
		var target := Basis(dir, normal.cross(dir), normal) * local
		var up := 0.0
		for pt in _rest_fist:
			var q := hung + target * pt * size
			var prop: float = over.support_y(q, _rest_over) if over != null else 0.0
			up = maxf(up, prop + 0.003 - q.y)
		var low := INF
		for pt in _rest_points:
			var q := hung + target * pt * size
			var prop: float = over.support_y(q, _rest_over) if over != null else 0.0
			var gap := q.y - prop
			if pt.dot(axis) < BLADE_FROM:          # rękojeść z łańcuszkiem wisi pod dłonią: unosi ją jak pięść, a nie zatrzymuje ostrza w pionie
				up = maxf(up, 0.003 - gap)
			else:
				low = minf(low, gap)
		if keeps:
			keeps = false
			if low + up > -0.005 and low + up < 0.02:
				high = pitch
				best = target
				air = low + up
				break
			continue
		if low + up < 0.01 or pitch < REST_BLADE_PITCH.y:
			if placed:
				step *= 0.5
				continue
			if high < REST_BLADE_PITCH.x:
				high = REST_BLADE_PITCH.x             # dłoń opadła o więcej niż krok: od góry
				continue
		placed = true
		high = pitch
		best = target
		air = low + up
	var lay := turn * basis
	if weight > 0.0:
		_rest_pitch = high
		lay = lay.slerp(best.orthonormalized(), weight)
	if _rest_lay.determinant() > 0.5:             # fizyka i ułożenie bywają o pół obrotu od siebie (mur, sen, szarża): dłoń dochodzi, nie przeskakuje
		var was := _rest_lay.get_rotation_quaternion()
		if over != null and over.room_above(at, size * _blade_len) < maxf((was.slerp(lay.get_rotation_quaternion(), 0.5) * axis).y, 0.0) * size * _blade_len:
			# pod niskim stropem ostrze dochodzi dołem: najkrótsza droga przechodziła przez strop
			var flat := (front - Vector3.DOWN * Vector3.DOWN.dot(front)).normalized()
			lay = Basis(Vector3.DOWN, flat.cross(Vector3.DOWN), flat) * local
		var angle := was.angle_to(lay.get_rotation_quaternion())
		_rest_moves = angle > REST_BLADE_TURN * maxf(_pose_dt, 0.0) + REST_BLADE_DONE.y
		lay = _rest_lay.slerp(lay, minf(1.0, REST_BLADE_TURN * maxf(_pose_dt, 0.0) / maxf(angle, 0.0001)))
	_rest_lay = lay
	# dłoń leżących zwłok tak wysoko, że nawet najbardziej pochylone ostrze wisi nad gruntem: ręka powoli opada z bronią,
	# ale zostaje zgięta (wyprostowana przeskakiwała w bok)
	var drop := 0.0
	if weight >= 1.0 and not _rest_moves and over != null and not over.edge and high < REST_BLADE_PITCH.y + 0.02 and air > 0.0:
		var arm := at + shift - from
		var side_way := Vector2(arm.x, arm.z).length()
		drop = clampf(arm.y + sqrt(maxf(reach * reach * 0.9 - side_way * side_way, 0.0)), 0.0, minf(air, REST_BLADE_DROP.x))
	_rest_drop = move_toward(_rest_drop, drop, REST_BLADE_DROP.y * maxf(_pose_dt, 0.0))
	_rest_moves = _rest_moves or (weight >= 1.0 and air - _rest_drop > REST_BLADE_AIR) or absf(_rest_drop - drop) > REST_BLADE_DONE.x
	# w pół obrotu i na szerokość ostrze z pięścią też mieszczą się nad gruntem i przed murem: resztę robi ręka. Nad gruntem od początku upadku
	# (stal nie podpiera ciała, więc w locie schodziła pod niego, w ogłuszeniu o 24 cm), z murem i zwłokami pod spodem dopiero, gdy się kładzie
	var rise := 0.0
	var floor_y := -INF                           # m: najniżej tyle dłoń, żeby broń nie weszła w grunt
	var back := 0.0                               # m: od muru…
	var fore := 0.0                               # …w przód od kafla za dłonią…
	var tip := 0.0                                # m: tyle broń z pięścią sięga przed dłoń
	var past: float = over.way_out(Vector3(at.x, _rest_over, at.z)) if over != null else -INF
	var slip := 0.0                               # …od krawędzi gruntu w głąb…
	var rear := 0.0                               # …albo od tylnej ściany ku kamerze
	var toward := signf(_face_goal)               # znak osi z wroga w stronę kamery
	var fit := minf(weight * 6.0, 1.0)
	var early := minf(_dead_t / REST_BLADE_LIFT, 1.0)
	for points: PackedVector3Array in [_rest_fist, _rest_points]:
		for pt in points:
			var q := at + lay * pt * size
			var under := Vector3(q.x, maxf(q.y, _rest_over), q.z) + shift
			var up: float = (over.ground_y(under) if over != null else 0.0) + 0.003 - q.y
			rise = maxf(rise, up * early)
			tip = maxf(tip, q.x - at.x)
			floor_y = maxf(floor_y, at.y + up * early)
			back = maxf(back, q.x - at.x - room)      # od początku upadku
			if fit > 0.0:
				rise = maxf(rise, ((over.support_y(under, _rest_over) if over != null else 0.0) + 0.003 - q.y) * fit)
				fore = maxf(fore, (past + 0.02 - q.x + at.x) * fit)
				slip = maxf(slip, (q.z * toward + 0.02 - REST_BLADE_DEPTH.y) * fit)
				rear = maxf(rear, (REST_BLADE_DEPTH.x + 0.02 - q.z * toward) * fit)
	if fore > 0.0:                                # za kaflem broń ma tylko tyle miejsca, ile jest do następnego muru
		fore = maxf(fore - maxf(tip - over.room_ahead(Vector3(at.x + fore, _rest_over, at.z), tip), 0.0), 0.0)
	_rest_shift = Vector3(fore if back <= 0.0 else -back, 0.0, (rear if slip <= 0.0 else -slip) * toward)
	var step_max := maxf(_pose_dt, 0.0)
	# mur, stopień i podpora pojawiają się i znikają całym kaflem albo kulą, a prawie prosta ręka w fizyce zgina się raz w jedną, raz w drugą
	# stronę: dłoń i łokieć dochodzą względem barku z ograniczoną prędkością
	var goal := at + _rest_shift + Vector3(0.0, rise - _rest_drop, 0.0) - from
	if _rest_hand == Vector3.INF:                 # pierwsza klatka: od pozy żywego, który trzymał broń w stopniu albo w murze; po upadku od razu na miejscu
		_rest_hand = at - from if weight < 1.0 else goal
	_rest_moves = _rest_moves or goal.distance_to(_rest_hand) > REST_BLADE_HAND * step_max + REST_BLADE_DONE.x
	goal = _rest_hand + (goal - _rest_hand).limit_length(REST_BLADE_HAND * step_max)
	var swing := _rest_hand.angle_to(goal)      # tuż przy barku ten sam ruch dłoni przerzucałby łokieć na drugą stronę
	if swing > REST_BLADE_SWING * step_max:
		goal = _rest_hand.normalized().slerp(goal.normalized(), REST_BLADE_SWING * step_max / swing) * goal.length()
	if goal.length() < REST_BLADE_NEAR:           # dłoń w samym barku: łokieć nie miałby kierunku i przeskakiwał
		goal = goal.normalized() * REST_BLADE_NEAR
	if over != null and over.edge:                # u ciała na krawędzi grunt pod ostrzem przeskakuje o całą ścianę: tu dłoń tylko dochodzi (`rise`)
		floor_y = -INF
	goal.y = maxf(goal.y, floor_y - from.y)
	# prosta ręka nie sięga, a broń weszłaby w grunt: ważniejsza wysokość niż miejsce w poziomie (przed murem i stopniem odwrotnie)
	if goal.length() > reach and back <= 0.0 and goal.y < floor_y - from.y + 0.001 and absf(goal.y) < reach:
		var flat := Vector2(goal.x, goal.z).limit_length(sqrt(reach * reach - goal.y * goal.y))
		goal = Vector3(flat.x, goal.y, flat.y)
	_rest_hand = goal
	var along := goal.normalized()
	var elbow := xf * _gp(_b[side + "ForeArm"]).origin - from
	var bend := elbow - along * elbow.dot(along)
	var off := 0.0
	if _rest_elbow != Vector3.ZERO:
		var was := (_rest_elbow - along * _rest_elbow.dot(along)).normalized()
		off = was.signed_angle_to(bend, along) if bend.length() > 0.03 else 0.0
		bend = was.rotated(along, clampf(off, -REST_BLADE_ELBOW * step_max, REST_BLADE_ELBOW * step_max))
	_rest_elbow = bend.normalized()
	if goal.distance_to(at - from) > 0.001 or absf(off) > REST_BLADE_ELBOW * step_max:
		_two_bone(_b[side + "Arm"], _b[side + "ForeArm"], hand, _arm_len[side][0], _arm_len[side][1],
				xf.affine_inverse() * (from + goal), turn.inverse() * _rest_elbow * _arm_len[side][0])
	_set_global_basis(hand, turn.inverse() * lay)

## Broń zwłok bez pamięci poprzedniej klatki: śmierć i powrót w kadr.
func _rest_anew() -> void:
	_rest_moves = false
	_rest_pitch = INF
	_rest_over = INF
	_rest_shift = Vector3.ZERO
	_rest_drop = 0.0
	_rest_elbow = Vector3.ZERO
	_rest_hand = Vector3.INF
	_rest_lay = REST_NONE

## Pięść na rękojeści: skrajne punkty skóry dłoni i palców (bez broni) w przestrzeni kości dłoni — chwyt nie zmienia się po śmierci.
func _fist_points(hand: int) -> PackedVector3Array:
	var into := _gp(hand).affine_inverse()
	var poses := {}
	var extreme := {}
	for sample: Array in _hand_hull.get(String(_spec["grip"]), []):
		if sample.size() == 1 and _weapon_points.has((sample[0][1] as Vector3).snapped(Vector3.ONE * 0.0001)):
			continue
		var q := into * _hull_point(sample, poses)
		for x in [-1.0, 0.0, 1.0]:
			for y in [-1.0, 0.0, 1.0]:
				for z in [-1.0, 0.0, 1.0]:
					var d := Vector3(x, y, z)
					if d != Vector3.ZERO and (not extreme.has(d) or q.dot(d) > (extreme[d] as Vector3).dot(d)):
						extreme[d] = q
	var out := PackedVector3Array()
	for q: Vector3 in extreme.values():
		if not out.has(q):
			out.append(q)
	return out

## Żywy trzyma broń płazem do kamery (SPEC `death_blade.face`): klipy i IK obracały dłoń tak, że tasak v2 (sterczący z pięści w przód)
## celował w oś kamery i chował się za pięścią albo w ciele. Oś ostrza traci nadmiar składowej z (najwyżej `face`), płaz obraca się
## najkrótszą drogą tak, by jego normalna szła wzdłuż z — kierunek cięcia (oś w płaszczyźnie x–y) zostaje z klipu.
func _face_blade(weight: float) -> void:
	if _blade.is_empty() or weight <= 0.0: return
	var limit := float(_spec["death_blade"].get("face", 0.0))
	if limit <= 0.0: return
	var hand: int = _blade[0]
	var to_enemy := _transform_under(_sk, self).basis.orthonormalized()
	var basis := _gp(hand).basis.orthonormalized()
	var axis := (to_enemy * (basis * (_blade[1] as Vector3))).normalized()
	var width := (to_enemy * (basis * (_blade[2] as Vector3))).normalized()
	_blade_nat = width
	var flat := axis
	if absf(axis.z) > limit:
		var xy := Vector2(axis.x, axis.y)
		xy = xy.normalized() if xy.length() > 0.05 else Vector2(1.0, 0.0)   # na wprost w kamerę: wychyl w przód
		xy *= sqrt(1.0 - limit * limit)
		flat = Vector3(xy.x, xy.y, signf(axis.z) * limit)
	var s := 1.0 if axis.cross(width).z >= 0.0 else -1.0
	var normal := (Vector3.BACK * s - flat * (flat.z * s)).normalized()
	var new_width := normal.cross(flat).normalized()
	var to_skeleton := to_enemy.inverse()
	var target := Basis(to_skeleton * flat, to_skeleton * new_width, to_skeleton * normal) \
			* Basis(_blade[1], _blade[2], (_blade[1] as Vector3).cross(_blade[2])).inverse()
	_set_global_basis(hand, basis.slerp(target.orthonormalized(), weight))

## Przewrót wokół stopy po stronie upadku (pięta przy upadku na plecy), nie wokół punktu między stopami: stopa zostaje w miejscu,
## zamiast ślizgać się po ziemi o ok. 0,5 m. Wysokości to nie zmienia — tę ustala `_hull_penetration`.
func _pivot_on_foot() -> void:
	var to_tilt := _transform_under(_sk, _tilt)
	var pivot := Vector3.ZERO
	var lowest := INF
	for side in ["Right", "Left"]:
		var ankle := to_tilt * _gp(_b[side + "Foot"]).origin
		var y := (_tilt.basis * ankle).y
		if y < lowest:
			lowest = y
			pivot = Vector3(ankle.x, 0.0, 0.0)
	_tilt.position = Vector3(0.0, _tilt.position.y, 0.0) + pivot - _tilt.basis * pivot

## Broń zwłok leży sama (`_rest_blade`) i nie podpiera ciała: bez fizyki (tłum) unosiła je o 0,7 m, a z fizyką podnosiła cel jego pozy.
func _loose_weapon() -> bool:
	return _dead and not _weapon_skin.is_empty()

## O ile (m) najniższy punkt otoczki skóry jest pod gruntem pod stopami; 0, gdy nic nie wchodzi w podłogę.
func _hull_penetration() -> float:
	var lowest := _hull_lowest()
	if not is_finite(lowest): return 0.0
	return maxf(global_position.y + 0.004 - lowest, 0.0)

## To samo co _hull_penetration(), ale na każdą klatkę dla póz trwających sekundami (siedzący Trzosek, zapowiedź pełzacza, leżące
## zwłoki): pełny przebieg otoczki (ok. 1,2 ms przy 600 próbkach) co FLOOR_FULL_EVERY, pomiędzy tylko próbki do FLOOR_BAND nad najniższą.
## tick: pierwsze wywołanie w klatce odlicza czas (drugie, po IK łap, korzysta z tych samych kandydatów); full: pełny przebieg
## w tej klatce (szybki obrót całego ciała — upadek); po przerwie w wywołaniach (inna poza) pełny przebieg sam.
func _floor_penetration(tick: bool, full := false) -> float:
	if _hull.is_empty():
		_prepare_hull()
	if tick:
		_floor_t -= _pose_dt
		if _t - _floor_seen > _pose_dt * 1.5:
			full = true
		_floor_seen = _t
	var skin := _skin_in(_sk.global_transform)
	var lowest := INF
	if full or _floor_cand.is_empty() or _floor_t <= 0.0:
		_floor_t = FLOOR_FULL_EVERY
		var ys := skin.heights(_weapon_skin if _loose_weapon() else PackedByteArray())
		for y in ys:
			lowest = minf(lowest, y)
		_floor_cand.clear()
		for i in ys.size():
			if ys[i] < lowest + FLOOR_BAND: _floor_cand.append(i)
	else:
		lowest = skin.lowest_of(_floor_cand)
	if not is_finite(lowest): return 0.0
	return maxf(global_position.y + 0.004 - lowest, 0.0)

## Punkt otoczki w bieżącej pozie (przestrzeń szkieletu); poses: pamięć `_gp` na jeden przebieg.
func _hull_point(sample: Array, poses: Dictionary) -> Vector3:
	var point := Vector3.ZERO
	for influence in sample:
		var bone: int = influence[0]
		if not poses.has(bone): poses[bone] = _gp(bone)
		point += (poses[bone] as Transform3D) * (influence[1] as Vector3) * float(influence[2])
	return point

## Najniższy punkt otoczki skóry w bieżącej pozie (y w przestrzeni rodzica węzła modelu; INF bez otoczki).
func _hull_lowest() -> float:
	if _hull.is_empty():
		_prepare_hull()
	return _skin_in(_sk.global_transform).lowest(_weapon_skin if _loose_weapon() else PackedByteArray())

## Działa również podczas setup() przed wejściem modelu do drzewa.
static func _transform_under(node: Node3D, ancestor: Node3D) -> Transform3D:
	return SkinHull.transform_under(node, ancestor)
var _eyes: Array = []
var _eye_bone := -1                          ## kość, z którą jadą oczy (SPEC `eye_bone`, domyślnie Head)
var _eye_fwd := Vector3.RIGHT                ## przód i bok modelu w przestrzeni szkieletu (Trzosek ma `yaw` −90°: przód to −Z)
var _eye_side := Vector3.BACK
var _eye_a := 1.0                              ## SPEC `eye_fade` (Stalker): jasność oczu 0..1 z `view_info` (`eye_a`); bez niej pełna
## Wyłanianie się z mroku (VEIL_FRAG, ST2.1). `_veil` goni odsłonięcie z `mod.a` (stalker.gd `_reveal`), więc ciało nie przeskakuje w jednej
## klatce: pobudka przy graczu zaczyna od zera, a po zejściu snopu latarki wraca w mrok w ok. 0,25 s.
const VEIL_IN := 9.0                           ## 1/s: odsłanianie (od zera do całości ok. 0,11 s — snop latarki)
const VEIL_OUT := 4.0                          ## 1/s: powrót w mrok
const VEIL_SKEW := 0.8                         ## skos: o tyle odsłonięcia strona od gracza wyprzedza plecy
const VEIL_HALF := Vector2(1.2, 2.2)           ## m: pół szerokości i pół wysokości ciała (zasięg skosu)
const VEIL_NEAR := 40.0                        ## px: bliżej gracza niż tyle skos wygasa (gracz przechodzi na drugą stronę)
const VEIL_EYES := Vector3(0.35, 0.85, 1.0)    ## oczy świecą przez głowę, która się jeszcze nie domknęła: m ku kamerze i odsłonięcie, przy którym cofają się w oczodoły
var _veiled := false                           ## setup(veiled): ciało wyłania się z mroku z `mod.a` (Stalker)
var _veil := -1.0                              ## 0..1 bieżące odsłonięcie ciała; < 0 — jeszcze nie było klatki
var _veil_sh := -1.0                           ## …i jego cienia (`shadow_a` z `view_info`; bez niego jak ciało)
var _shadow_a := -1.0
var _veil_to := Vector2.ZERO                   ## px: wektor od środka ciała do lokalnego gracza (`veil_to` z `view_info`)
var _body_meshes: Array = []                   ## siatki ciała bez oczu — schowane przy zerowym odsłonięciu, „sam cień”, gdy widać tylko cień
var _body_hidden := false
var _shadow_only := false
## Przebranie Mimika (MIMIC_PLAN.md M1–M2; `view_info` „disguised” i „lit” przez `motion_context`).
const CARRY_R := Vector3(0.05, 1.12, 0.14)   ## m (szkielet, od `_x0`): dłoń na chwycie broni opuszczonej lufą w dół, przy pasie
const CARRY_L := Vector3(0.30, 1.00, 0.00)   ## m: dłoń na łożu, przed biodrem — lufa ok. 25° w dół, nie celuje
const PALM := 0.075                          ## m: od nadgarstka (początek kości dłoni) do środka dłoni
const AVERT_YAW := 55.0                      ## °: w świetle twarz odwrócona od kamery
const AVERT_PITCH := 18.0                    ## °: …i opuszczona
## Zanim odwróci twarz, przebrany patrzy w światło i oczy błyskają: po odwróceniu nie widać ich z kamery, a to sygnał z kodeksu (GDD §7.1).
## Całość mieści się przed demaskacją (enemy_mimic.gd LIGHT_REVEAL_S 1,5 s).
const LOOK_IN := 0.2                         ## s: głowa zwraca się do światła
const LOOK_END := 0.8                        ## s: do tej chwili w nie patrzy
const LOOK_OUT := 0.35                       ## s: odwraca twarz
const LOOK_YAW := 30.0                       ## °: ku kamerze, gdy światło jest przed nim
const LOOK_BACK_YAW := 78.0                  ## °: ku kamerze, przez bark, gdy świeci zza pleców
var _disguised := false
var _disguise_w := 0.0                       ## 0..1 waga przebrania (broń w dłoniach, bez oddechu, oczy tylko w świetle)
var _lit_target := 0.0
var _beam_t := 0.0                           ## s od chwili, gdy snop na niego padł (`light_turn`)
var _beam_back := false                      ## światło zza pleców
var _lit_w := 0.0                            ## 0..1 snop latarki na przebranym (odwraca twarz, połysk oczu, oddech)
var _carry_gun: Node3D                       ## SPEC `carry`: broń w dłoniach przebranego; po demaskacji spada na ziemię
var _hand_light: OmniLight3D                 ## SPEC `hand_light` (Kapłan): światło z dłoni w wezwaniu i leczeniu
var _hand_w := 0.0                           ## 0..1 siła światła dłoni
var _hand_dt := 0.0                          ## krok pozy, w której liczy się światło dłoni (`pose` po powrocie w kadr dostaje dłuższy)
var _hand_cold := false                      ## wezwanie (zimne) albo leczenie (zielone)
var hand_glow: Array = []                    ## [punkt świata, barwa, siła] świecących dłoni w tej klatce (priest_fx.gd)
var _channel_hurt := 0.0                     ## kontrakt widoku: 0..1 — ile do przerwania wezwania
var _heal_left := 0.0                        ## kontrakt widoku: s do końca impulsu leczenia
var _eye_k := 1.0                            ## mnożnik oczu z `gesture_eyes`
var _eye_light: OmniLight3D                  ## SPEC `eye_lamp`: ciepłe światło z pyska w zapowiedzi ciosu
const EYE_LIGHT_RANGE := 2.6                 ## m: pysk, ręce i grunt pod Wołkiem
const EYE_LIGHT_ENERGY := 2.2
const EYE_LIGHT_OFF := 5.0                   ## 1/s: gaśnięcie światła oczu po kontakcie (SPEC `eye_light`, ok. 0,2 s)
## Skoczek puszcza strop (raport Skoczek-AAA V2): błysk oczu w chwili puszczenia zamiast lampy przez cały lot (lot to w symulacji zapowiedź
## lądowania, więc lampa świeciła 0,3–0,6 s i prześwietlała ciało); gaśnie z EYE_LIGHT_OFF, ok. 0,1 s
const DROP_FLASH := 0.6
var _hang_seen := false
## Zwis Skoczka (SPEC `ceiling_grip`, raport Skoczek-AAA etap 1): poruszenie i puszczenie z kontraktu widoku (enemy_ambusher.gd `view_extra`).
const HANG_SAG := 0.05                       ## m szkieletu: spokojny zwis — biodra odchodzą od stropu, łapy trzymają (IK)
const STIR_COIL := 0.06                      ## m: w poruszeniu przyciska się do stropu (ładuje skok)
const LETGO_SWING := 0.16                    ## m: dłonie puściły — tułów zwisa z tylnych łap
const LETGO_REACH := Vector3(0.12, 0.34, 0.0)    ## m szkieletu: dłonie po puszczeniu sięgają w dół (w zwisie oś Y szkieletu patrzy w dół świata)
const REGRIP_DT := 0.2                       ## s na przełożenie jednej łapy w poruszeniu (dłonie i stopy na zmianę)
const REGRIP_LIFT := 0.09                    ## m: łapa odrywa się od stropu (z kamery gry ok. 8 px; 0,035 m dawało 3 px)
const GRIP_FX_DROP := 0.03                   ## m pod licem stropu: miejsce pyłu i okruchów spod odłożonej łapy
const REGRIP_ORDER := [["Right", "arm"], ["Left", "leg"], ["Left", "arm"], ["Right", "leg"]]
const DRIP_EVERY := Vector2(1.6, 3.4)        ## s między kroplami z pyska wiszącego (losowo)
const SHINE_GAIN := 3.0                      ## × jasności oczu w pełnym połysku (V3)
const SHINE_COLOR := Color(0.86, 1.0, 0.66)  ## blady, zielonkawy odblask jak oczy zwierzęcia w latarce
var _stir_on := false
var _letgo_on := false
var _shine_target := 0.0
var _climb_on := false                      ## Skoczek skacze pod strop (enemy_ambusher.gd `climbing`): w locie już do góry nogami
var _drop_fall := false                     ## spada spod stropu (od puszczenia do lądowania): łapy szeroko, pazury w dół (A2)
const DROP_ARMS := 20.0                     ## stopnie: dłonie w locie spod stropu lekko w przód…
const DROP_LEGS := -14.0                    ## …stopy w tył…
const DROP_SPREAD := 28.0                   ## …i wszystkie łapy na boki
var _hop_on := false                        ## odskok po mocnym trafieniu (enemy_ambusher.gd `hopping`, A4): poza odrzutu zamiast pozy doskoku
const HOP_LEAN := 6.0                       ## stopnie: w odskoku tułów odchylony w tył (resztę daje sprężyna ciężkiego trafienia; przy 18° stawał pionowo)…
const HOP_ARMS := 24.0                      ## …przednie łapy w górę…
const HOP_LEGS := 16.0                      ## …tylne pod brzuch
var _stir_w := 0.0
var _letgo_w := 0.0
var _shine_w := 0.0
var _regrip_t := 0.0
var _regrip_n := -1
var _drip_in := 0.0
var _eye_base := Color.BLACK
const EYE_LIT_LAYER := 2048                  ## dodatkowa warstwa siatek Stalkera: świeci na nie tylko światło jego oczu (`eye_light_layers`)
const EYE_FADE_POWER := 6.0                ## moc emisji oczu Stalkera przy `eye_a` = 1 (zapowiedź); dalej 0,18 / 0,06 tej mocy
const BODY_HIDE_A := 0.004                 ## odsłonięcie, poniżej którego ciało Stalkera (albo jego cień) nie jest w ogóle rysowane
## Połysk oka Mimika: płaska plamka na widocznym oku, zawsze przodem do kamery i rysowana GLINT_BIAS m bliżej niej na tej samej linii wzroku (ten sam
## punkt ekranu), żeby nie wcinała się w powiekę. Oko patrzy wzdłuż osi Z węzła (`put_glint`): odwrócone od kamery gaśnie, więc nie prześwieca przez
## skroń ani hełm (do 1.7.1105 plamka była 14 cm bliżej kamery i świeciła z tyłu głowy).
const GLINT_BIAS := 0.03
const GLINT_HALF := 0.036                    ## m: pół boku plamki; jasny środek ok. 1,2 cm jak dawna kulka
const GLINT_OUT := 0.002                     ## m: tyle przed skórą albo szkłem maski
const GLINT_SIDE := 0.5                      ## oko patrzy trochę w bok: składowa boczna kierunku (z profilu widać bliższe, dalszego nie)
const SHINE := Color(0.5, 1.0, 0.66)        ## odblask w snopie, zielonkawy jak u zwierzęcia; bledszy (0,78, 1, 0,82) był na oświetlonej twarzy biały
const GLINT_LIT := 4.0                       ## × jasności środka w snopie: odblask musi być jaśniejszy od oświetlonej twarzy
const GLINT_BARE := 1.4                      ## …i po demaskacji
const GLINT_FACE := Vector2(0.1, 0.4)       ## cosinus kąta oko–kamera: przy pierwszym połysk znika, od drugiego jest pełny
const GLINT_SHADER := "shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform vec4 col : source_color = vec4(0.0);
uniform float bias = 0.03;
uniform float gain = 1.0;
uniform vec2 facing = vec2(0.1, 0.4);
varying float face;
void vertex() {
	vec3 c = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	face = smoothstep(facing.x, facing.y, dot(normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz), normalize(-c)));
	vec3 p = c + vec3(VERTEX.xy * length(MODEL_MATRIX[0].xyz), 0.0);
	POSITION = PROJECTION_MATRIX * vec4(p * (1.0 - bias / max(length(c), 0.3)), 1.0);
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = col.rgb * (smoothstep(0.46, 0.22, d) * gain + 0.35 * pow(max(1.0 - d, 0.0), 2.0));
	ALPHA = col.a * face;
}"
const EYE_SET := 0.006                       ## m: punkt oka tyle pod powierzchnią gałki (`human_eyes`)
const HOLD_GLOW := 0.6                       ## obwódka i światło oczu Mimika w chwycie i przez całą przemianę
const RUN_GLOW := 0.35                       ## …i w pogoni: w ciemności widać dłonie i nogi, nie same oczy; zamach świeci mocniej (HOLD_GLOW)
const LOPE_GLOW_S := 2.4                     ## s od demaskacji: do tej chwili zryw świeci jak przemiana
var _run_glow := 0.0
const FLARE_LEAD := 0.25                     ## s przed ciosem: narasta obwódka (SPEC `flare`)
var _lamp_w := 0.0                           ## 0..1 waga światła z pyska (tylko zapowiedź, nie „zauważył")
var _alert_w := 0.0
## Odsłonięcie ciała i cienia (VEIL_FRAG): `_veil` i `_veil_sh` gonią cel, shader dostaje skos w stronę lokalnego gracza. Ciało bez
## odsłonięcia nie jest rysowane (zostają same oczy, GDD §8.5); gdy widać już cień, siatki rzucają sam cień (SHADOWS_ONLY).
func _veil_step(delta: float, reveal: float) -> void:
	var a := clampf(reveal, 0.0, 1.0)
	var sh := clampf(_shadow_a, a, 1.0) if _shadow_a >= 0.0 else a
	var rate: Array = _spec.get("veil", [VEIL_IN, VEIL_OUT])
	var now: bool = skip_skeleton and _spec.has("veil")               # Żerca ujawniony poza kadrem wchodzi w kadr cały
	if _spec.has("veil"):
		delta = minf(delta, 0.034)                   # ukrytego widok odwiedza co kilka klatek: pierwsza po ujawnieniu nie odsłania od razu trzeciej części ciała
	_veil = a if _veil < 0.0 or now else move_toward(_veil, a, delta * float(rate[0 if a > _veil else 1]))
	_veil_sh = sh if _veil_sh < 0.0 or now else move_toward(_veil_sh, sh, delta * float(rate[0 if sh > _veil_sh else 1]))
	_veil_sh = maxf(_veil_sh, _veil)
	var hidden := _veil_sh < BODY_HIDE_A
	var only := not hidden and _veil < BODY_HIDE_A
	if hidden != _body_hidden or only != _shadow_only:
		_body_hidden = hidden
		_shadow_only = only
		for mi in _body_meshes:
			(mi as MeshInstance3D).visible = not hidden
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if only else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if skip_skeleton or hidden:
		return
	var dir := Vector2(_veil_to.x, -_veil_to.y)
	var skew := VEIL_SKEW * clampf(dir.length() / VEIL_NEAR, 0.0, 1.0)
	dir = dir.normalized() if dir.length() > 0.001 else Vector2.RIGHT
	var at := global_position
	for m in _mats:
		var sm := m as ShaderMaterial
		sm.set_shader_parameter("veil", _veil)
		sm.set_shader_parameter("veil_shadow", _veil_sh)
		sm.set_shader_parameter("veil_from", Vector4(dir.x, dir.y, skew, absf(dir.x) * VEIL_HALF.x + absf(dir.y) * VEIL_HALF.y))
		sm.set_shader_parameter("veil_at", Vector2(at.x, at.y + VEIL_HALF.y))

## Symulacja już go nie pokazuje (zasnął, odszedł w mrok, hala Żyły): model zostaje w ostatniej pozie i miejscu, a ciało, cień i oczy gasną
## w ok. GHOST_T s zamiast zniknąć w jednej klatce (ST2.4). Woła view3d.gd zamiast `pose`; false — nic już nie widać.
const GHOST_T := 0.3
var _eye_shown := 0.0                        ## jasność oczu z ostatniej pozy (`_eye_a` razem z rozbłyskiem)
func fades() -> bool:
	return _veiled

func ghost_fade(delta: float) -> bool:
	if not _veiled or _dead or skip_skeleton:
		return false
	_shadow_a = 0.0
	_veil_step(delta, 0.0)
	_eye_shown = move_toward(_eye_shown, 0.0, delta / GHOST_T)
	_lamp_w = 0.0
	for e in _eyes:
		((e as MeshInstance3D).material_override as StandardMaterial3D).emission_energy_multiplier = EYE_FADE_POWER * _eye_shown
		(e as MeshInstance3D).visible = (e as MeshInstance3D).visible and _eye_shown > 0.003
	if _eye_light != null:
		_eye_light.visible = false
	return not _body_hidden or _eye_shown > 0.003

## Nasłuch Stalkera (ENEMY_POLISH_PLAN.md E7): stoi, gdy nasłuchuje po dotarciu do źródła hałasu (`stalker.gd` LISTEN_TIME 4 s) albo czatuje.
## Odliczanie `_listen` żyje tylko na serwerze, ale widoczny Stalker nie śpi, a sprite daje „idle”, gdy przez 0,1 s się nie ruszył — więc
## nasłuch wynika z samej animacji, bez nowego pola w sieci. Głowa przekrzywia się powoli ku jednemu barkowi, trzyma i przechodzi ku drugiemu
## (LISTEN_PERIOD), wydłużone pazury się rozchylają i drżą (LISTEN_TREMBLE).
const LISTEN_PERIOD := 4.0                   ## s: pełny cykl przekrzywienia (jeden bark, przytrzymanie, drugi bark)
const LISTEN_ROLL := 20.0                    ## °: przechył głowy ku barkowi
const LISTEN_PITCH := 7.0                    ## °: głowa w przód przy przechyle (ucho ku źródłu)
const LISTEN_TREMBLE := 0.06                 ## rad: drżenie członów pazurów (ok. 3,5 Hz, każdy palec we własnej fazie)
var _listen_w := 0.0                         ## 0..1 waga pozy nasłuchu Stalkera (test_enemy_motion.gd `stalker_listen`)
## Reakcje Stalkera (STALKER_PLAN.md ST1, SPEC `react`; decyzja D1 a — opór, nie ból). Zdarzenia z rosnących liczników kontraktu widoku (ST0.2):
## każdy peer gra je u siebie, a pierwszą wartość (nowy model, dołączający klient) przyjmuje bez reakcji, jak `hit_seq`.
## - `st` wchodzi w COWER (ST3.5) → gest `cower` (1,8 s; GESTURES — bez obwódki): pada na kolana, a kolano i pazury uderzają o ziemię
##   (`_cower_cues`); wyjście z COWER przed końcem klipu oddaje ciało ruchowi z przejściem. Poza nasłuchu gaśnie;
## - SNIFF i przystanki w SEARCH (ST3.3–ST3.4) → `_sniff_w`: pochyla się i węszy krótkimi wdechami z głową ku `look`;
## - `bait_seq` +1 → gest `bait` (dłonie do skroni, ok. 0,47 s);
## - `lit_seq` +1 → szarpnięcie głowy ku źródłu światła (`look`) i odchylenie, oczy na pełnej jasności przez LIT_FLASH s;
## - `slow` (spowolnienie po kuli, 1,2 s) → poza naparcia `_press_w`: głowa w dół, przedramię przed twarzą, tułów w przód; po pojedynczej
##   kuli PRESS_SLOW jej siły, pełna dopiero z kubełkiem równowagi w połowie (`pressed`, ST3.5) — widać, że ogień zaraz rzuci go na kolana.
## W zapowiedzi i w ciosie reakcje działają najwyżej z połową siły (HIT_WINDUP_K), a gest oddaje miejsce zapowiedzi: nic jej nie zasłania.
## Trafienia (`hit_seq`) to zwykła sprężyna HIT_SPRING_KINDS ze słabym `hit_amp` i rany SPEC `wounds`, które się zasklepiają (`heal`).
## - `smash_seq` +1 → cios w barykadę (ST2.6): gest SMASH_CLIPS[`smash_move`], strony na przemian z parzystości licznika. Licznik rośnie
##   SMASH_LEAD = 0,35 s przed ciosem serwera i tyle trwa zamach w klipie; `smash_age` dosuwa zegar gestu, gdy paczka przyszła później.
const STALKER_LISTEN := 3                    ## stalker.gd St.LISTEN (test_enemy_motion.gd sprawdza zgodność)…
const STALKER_COWER := 6                     ## …St.COWER…
const STALKER_SMASH := 7                     ## …i St.SMASH
const SMASH_CLIPS := ["rend", "rend_both", "ram"]   ## gest wg stalker.gd Smash: pazury, oburęczny na koniec, bark w drzwi metalowe
const SMASH_SWING := 0.20                    ## s gestu: świst zamachu…
const SMASH_HIT := 0.35                      ## …i uderzenie (stalker.gd SMASH_LEAD)
const SMASH_Y := 26.0                        ## px nad podłogą: wysokość ciosu (jak `pos` trafienia w stalker.gd `_smash_tick`)
const SMASH_NEAR := 24.0                     ## px: bliżej środka barykady przyjmuje postawę (`_smash_w`): rozkrok, a przy deskach pazury w drewnie
const SMASH_IN := 0.22                       ## s wejścia i wyjścia z tej postawy
const SMASH_FEET := Vector3(-0.22, 0.22, 0.12)   ## ułamki wysokości bioder: prawa stopa w tył, lewa w przód, ugięcie kolan
const SMASH_HANDS := Vector3(0.28, 1.06, 0.34)   ## …i dłonie na deskach między ciosami (jak klucz 0.0 klipu `rend`)
const SMASH_LEAN := Vector2(19.0, 17.0)      ## ° pochylenia między ciosami: na deskach, przed drzwiami (klucz 0.0). Przejście ma 48 px, on 54
const SMASH_BACK := 0.05                     ## ułamek wysokości bioder: biodra cofnięte, żeby głowa nie wchodziła w deski
const SMASH_CLAW := 0.35                     ## zgięcie palców na deskach (kanał `claw` tego samego klucza)
const STALKER_DORMANT := 0                   ## …i St.DORMANT: śpi poza światem (ST2.1)
const STALKER_SEARCH := 11                   ## …i St.SEARCH
const STALKER_SNIFF := 12                    ## …i St.SNIFF
const COWERS := ["cower", "cower_l"]         ## klęka kolanem od strony kamery: zwrócony w prawo, w lewo
const COWER_OUT := 0.22                      ## s przejścia, gdy serwer każe mu wstać przed końcem klipu (paczka doszła później niż początek)
const COWER_CUES := [[0.32, "land", 0.20, 0.75], [0.385, "claw", 0.42, 0.8]]   ## [s gestu, zdarzenie EnemyFx.climb, x od osi w ułamkach wysokości bioder, siła]
const COWER_SHAKE := Vector3(1.3, 0.008, 12.0)   ## drżenie z napięcia: ° tułowia, ułamek wysokości bioder (dłoń), Hz
const SNIFF_IN := 0.28                       ## s wejścia i wyjścia z węszenia
const SNIFF_LEAN := 36.0                     ## °: w przód nad obwąchiwanego (twarz z 48 px nad podłogą schodzi do ok. 37)…
const SNIFF_DROP := 0.14                     ## …ułamek wysokości bioder: kolana…
const SNIFF_NECK := 14.0                     ## …° szyi w przód…
const SNIFF_HANDS := Vector3(-0.20, 0.06, 0.16)   ## …i dłonie: w tył, w górę i na boki, żeby go nie dotknąć
const SNIFF_SEARCH := 0.55                   ## siła tej pozy na przystanku w szukaniu
const SNIFF_PULSE := Vector3(0.24, 3.0, 1.6)   ## s jednego wdechu, ile wdechów w serii, s od serii do serii (przystanek mieści jedną)
const SNIFF_LAG := 0.14                      ## s od początku pochylania do pierwszego wdechu: twarz jest już w połowie drogi
const SNIFF_NOD := 5.0                       ## °: głowa podrywa się w każdym wdechu…
const SNIFF_SHRUG := 0.09                    ## …a barki idą w górę (rad)
## Wdech w nasłuchu (ST6.1): gdy głowa mija pion między jednym barkiem a drugim, wciąga powietrze nosem; między wdechami słucha w ciszy.
const SCENT_T := 0.62                        ## s wdechu (dźwięk `stalker_sniff_air`)
const SCENT_NOD := 5.0                       ## °: broda idzie w górę…
const SCENT_SHRUG := 0.07                    ## …i barki (rad)
## Przeciskanie (ST6.1): nad idącym jest lita skała niższa niż on, więc trze o nią grzbietem, schylony (ST4.1). Sprawdzane wysokości (px nad
## stopami, od najniższej): głowa schylonego — nadproże na 2 kafle, które przenika — i czubek wyprostowanego, czyli strop na 3 kafle.
const RUB_AT := [41.0, 50.0]
const RUB_GAP := 2.0                         ## s: najwyżej tak często słychać tarcie o skałę…
const RUB_LONG := [3.4, 5.2, 4.2]            ## …a w długim przejściu co tyle, po kolei: nierówno, żeby nie tykało
const LIT_JERK_T := 0.4                      ## s szarpnięcia na światło
const LIT_FLASH := 0.4                       ## s oczu na pełnej jasności po przestawieniu celu na świecącego
const PRESS_IN := 0.18                       ## s wejścia i wyjścia pozy naparcia
const PRESS_SLOW := 0.65                     ## siła pozy po pojedynczej kuli (pełna z `pressed`)
const PRESS_GUARD := Vector3(0.40, 1.50, 0.16)   ## ułamki wysokości bioder: przedramię przed twarzą (barki 1,37 H, oczy ok. 1,57 H)
const PRESS_LEAN := 6.0                      ## °: tułów w przód pod ogniem
const PRESS_HEAD := 16.0                     ## °: głowa w dół (broda do piersi)
const LIT_LEAN := 9.0                        ## °: odchylenie od światła w szczycie szarpnięcia
const LIT_PITCH_MAX := 35.0                  ## °: najwięcej, o ile głowa celuje w źródło w pionie
const LIT_BACK_YAW := 55.0                   ## °: źródło za plecami — głowa przez bark ku kamerze
const COWER_SHRUG := 0.22                    ## rad: barki ku głowie na kolanach
var _st_seen := -1
var _lit_seen := -1
var _bait_seen := -1
var _smash_seen := -1
var _smash_prev := -1.0                      ## zegar ciosu w barykadę z poprzedniej klatki (`_smash_cues`)
var _smash_look := 0.0                       ## px od osi ciała do środka barykady (`look` w stanie SMASH)
var _smash_w := 0.0                          ## 0..1: postawa pod barykadą
var _smash_ram := false                      ## drzwi metalowe: rozpycha barkiem, bez dłoni na licu
var _st_now := -1
var _lit_t := INF                            ## s od szarpnięcia na światło
var _lit_dir := Vector2.ZERO                 ## px od stóp do źródła światła (`look` z serwera)
var _press_on := false
var _press_full := false                     ## kubełek równowagi co najmniej w połowie (`pressed`)
var _press_w := 0.0
var _press_side := 1.0                       ## strzelec względem twarzy: +1 z przodu, −1 z tyłu (`hit_from`)
var _heals := false                          ## SPEC `wounds.heal` > 0: rany się zasklepiają
var lit_jerks := 0                           ## reakcje w obrazie (testy): światło, zatrzymanie, wabik
var cowers := 0
var bait_flinches := 0
var _cower_prev := -1.0                      ## zegar gestu `cower` z poprzedniej klatki (`_cower_cues`)
var _sniff_w := 0.0                          ## 0..1: poza węszenia (na przystanku w szukaniu do SNIFF_SEARCH)
var _sniff_t := 0.0                          ## s od początku węszenia (`_sniff_pulse`)
var _sniff_n := -1                           ## która seria wdechów w tym pochyleniu już zabrzmiała (`_sniff_cues`)
var _scent_w := 0.0                          ## 0..1: nasłuchuje w źródle hałasu (LISTEN), więc między przechyleniami głowy wciąga powietrze
var _scent_n := 0                            ## który wdech nasłuchu już zabrzmiał
var _rub_t := INF                            ## s od ostatniego tarcia o skałę (`_rub_cue`)
var _rub_n := 0                              ## które to tarcie (RUB_LONG)
var _rub_new := true                         ## od ostatniego tarcia wyszedł spod skały
var smashes := 0                             ## ciosy w barykadę
var _fury := false                          ## Pijawka w furii (`view_info`): pulsująca obwódka (`_pose_deform`)
var _flare := 0.0                            ## bieżąca siła obwódki (testy, zrzuty)
## Przemiana Mimika po demaskacji (MIMIC_PLAN.md M7, SPEC `morph`): czas od demaskacji z symulacji (`since_reveal`) → waga przemiany.
## Przedramiona wydłużają się (skala kości), głowa skręca się za daleko w szarpnięciu, plecak spada i zostaje na ziemi, mundur szarzeje,
## skóra blednie z żyłami (HUMAN_ROT), oczy rosną i jaśnieją; chód `lope` — pochylony, ręce nisko.
const MORPH_AT := Vector2(0.10, 0.85)        ## s od demaskacji: początek i koniec przemiany wyglądu
const MORPH_ARM := 0.42                      ## przyrost długości przedramion (×1,42)
const MORPH_HUNCH := Vector3(16.0, 20.0, 18.0) ## °: garb — zgięcie Spine1, Spine2 i szyi w przód; głowa odgięta o ich sumę
const MORPH_BACK := 0.13                     ## m: biodra cofnięte pod garbem, więc wysunięta głowa zostaje nad stopami, w strefie trafień
const SKULL_MIN := 16.3                      ## px nad stopami: najniżej środek czaszki po przemianie (krytyk od 15,84)
const SKULL_TOP := 1.2                       ## px od kości głowy do środka czaszki
const SKULL_TURN := 50.0                     ## °: najwięcej, ile prostuje się grzbiet
const MORPH_NECK := 0.7                      ## przyrost długości szyi
const MORPH_FINGER := 0.55                   ## przyrost długości palców
const MORPH_TALON := Vector3(-8.0, 46.0, 38.0)      ## °: zgięcie kolejnych członów palca — szpony, a nie otwarta dłoń człowieka (uniesiona wyglądała jak powitanie)
const TALON_HOLD := 1.35                     ## … mocniej na ofierze
const TALON_THUMB := 0.45                    ## … kciuk słabiej
var _fingers: Array = []                     ## [kość, oś zgięcia do wnętrza dłoni w układzie kości, człon 1–3, siła]
const MORPH_HEAD := Vector3(0.04, 0.62, 78.0) ## s: początek i koniec skrętu głowy, ° skrętu w szczycie
const MORPH_EYE := 0.25                      ## przyrost średnicy oczu (0,8 zlewało oba w jedną plamę 8 × 7 cm na pół twarzy)
const GEAR_DROP_AT := 0.18                   ## s od demaskacji: plecak spada z pleców
const GEAR_DROP_S := 60.0                    ## s leżenia plecaka na ziemi
const DROP_GEAR := ["backpack", "gear", "medbag", "airtank", "harness"]   ## sprzęt na plecach, który spada (plecak, tobół i stelaż albo butla kombinezonu, torba górnika)
const MORPH_KEEP := ["backpack", "chest_rig", "gear", "canteen", "medbag", "pouch_L", "pouch_R", "airtank", "harness", "low-poly", "eyebrow001"]   ## bez nakładki przemiany
## Model gracza (SPEC `human`: Mimik, zwłoki) — materiał palety postaci gracza (`Char3D.palette_material`, z `grime`) z doklejonymi sygnałami
## wroga: `mod` (błysk trafienia, wyblakły strój zwłok), `sil` (chłodna sylwetka w ciemności jak w SHADER) i `flare` (ciepła obwódka przed ciosem).
## Przebrany ma `sil` i `flare` = 0, więc rysuje się piksel w piksel jak kolega w tym samym stroju (ENEMY_POLISH_PLAN.md E2); po demaskacji
## `sil` rośnie z `1 − _disguise_w`. Przemianę (`decay` stroju, `amount` skóry) prowadzą te same materiały.
## Skóra po przemianie (`amount` 0..1): sinoblada, w plamach opadowych, z rozgałęzionymi żyłami, które prześwitują sinym cieniem, i wilgotna. W materiale skóry,
## a nie w nakładce: rana leży na niej, a nie pod nią, i odpada jeden przebieg rysowania.
const HUMAN_ROT := """	float rot = amount * (is_skin ? 1.0 : neck_mask);
	if (rot > 0.001) {
		float lum = dot(c, vec3(0.3, 0.59, 0.11));
		vec2 warp = vec2(bn(UV * 11.0 + 3.0), bn(UV * 11.0 + 41.0)) - 0.5;
		float livor = smoothstep(0.42, 0.72, bn(UV * 8.0 + warp * 2.0) * 0.7 + bn(UV * 27.0 + 5.0) * 0.3);
		vec3 dead = mix(lum * vec3(0.66, 0.72, 0.66), lum * vec3(0.40, 0.31, 0.38), livor * 0.8);
		vec2 q = UV * 17.0 + warp * 3.4;
		float thick = abs(bn(q) * 0.72 + bn(q * 2.7 + 9.0) * 0.28 - 0.5);
		float thin = abs(bn(q * 2.6 + 21.0) * 0.75 + bn(q * 6.1) * 0.25 - 0.5);
		dead = mix(dead, lum * vec3(0.24, 0.22, 0.34), max((1.0 - smoothstep(0.0, 0.10, thick)) * 0.75, (1.0 - smoothstep(0.0, 0.07, thin)) * 0.35));
		dead = mix(dead, vec3(0.030, 0.012, 0.030), max((1.0 - smoothstep(0.008, 0.030, thick)) * 0.85, (1.0 - smoothstep(0.004, 0.022, thin)) * 0.45));
		c = mix(c, dead, rot);
		wet = max(wet, 0.45 * rot);
	}
"""
const HUMAN_UNIFORMS := "uniform float decay = 0.0;\nuniform vec4 mod = vec4(1.0);\nuniform float sil = 0.0;\nuniform float flare = 0.0;\nuniform float amount = 0.0;\nuniform bool pin_bag_on = false;\nuniform mat4 pin_bag;\nvarying float wy;"
const HUMAN_FRAG := HUMAN_ROT + "\tc = mix(c, vec3(dot(c, vec3(0.21, 0.72, 0.07))) * 0.48, decay * 0.82 * (1.0 - neck_mask));\n\tALBEDO = c;\n\tALBEDO *= clamp(mod.rgb, 0.0, 1.0);\n\tEMISSION = max(mod.rgb - vec3(1.0), vec3(0.0)) * 0.28 + c * vec3(0.55, 0.70, 1.0) * sil" \
		+ "\n\t\t\t+ vec3(1.0, 0.42, 0.12) * flare * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);"
const HUMAN_SKIN := ["body", "outfit"]       ## siatki modelu gracza, na których są rany; reszta to sprzęt, włosy i szkło
const HUMAN_FACE := ["low-poly", "eyebrow001", "eyebrow006", "eyelashes01", "eyelashes02", "mouth", "visor_glass", "helmet_strap", "braid", "punkduck_stethoscope"]      ## cienkie albo na twarzy: rana siada też obok nich
const HUMAN_COVER := 0.03                    ## m modelu: skóra i strój bliżej sprzętu niż 1–2 takie kratki są pod nim, więc rana tam nie siada
const HUMAN_SIL := 0.06                      ## `sil` zdemaskowanego Mimika (jak domyślne `sil` w SHADER)
static var _human_shaders: Array = []        ## [strój i skóra, karty brwi i rzęs] — wspólne dla wszystkich modeli `human`
var _human := false
var _hold_to := Vector2(INF, INF)            ## px od Mimika do tego, kogo trzyma albo zaraz chwyci (view_info `hold_to`); INF = nikt
var _hold_at := Vector2.ZERO                 ## ostatni skończony `_hold_to` — dłonie wracają stamtąd płynnie
var _hold_w := 0.0                           ## 0..1 waga sięgania do ofiary
var _hold_new := true                        ## model nie liczył jeszcze żadnej klatki
var _hold_face := 0.0                        ## 0..1: ile z tego sięga, zanim się ku niej odwróci
var _hold_goal: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      ## miejsce prawej i lewej dłoni na ofierze (układ szkieletu)
var _hold_k := {}                            ## strona → ile razy dłuższe ramię i przedramię w tej chwili chwytu (`_hold_arms`)
var _hold_idle := 0.0                        ## s trzymania bez klipu ciosu (dołączający nie dostał jego zdarzenia)
var _unarmed := false                        ## leżał (zwłoki, powalony): wstaje bez broni (view_info `from_corpse`)
var _human_eyes: Array = []                  ## [lewe, prawe] przód gałki względem kości głowy w spoczynku (`human_eyes`)
static var _eyes_of := {}                    ## model → pomiar `human_eyes`
var _glint_at: Array = []                    ## [lewe, prawe] widoczne oko względem kości głowy w spoczynku (`glint_points`)
static var _glints_of := {}                  ## model → pomiar `glint_points`
var _disguise_seen := false                  ## pierwszy kontekst z `disguised` — przebranie od razu pełne (bez sylwetki i pustych dłoni przy pojawieniu się)
var _since_reveal := -1.0                    ## s od demaskacji (view_info `since_reveal`); < 0 = udaje
var _morph_w := 0.0                          ## 0..1 waga przemiany (wygląd i chód)
var _morph_mats: Array = []                  ## skóra po przemianie (`amount`)
var _cloth_mats: Array[ShaderMaterial] = []   ## barwa stroju w materiale palety
var _gear_drop: Node3D                       ## plecak leżący na ziemi po przemianie
var _gear_dropped := false
var _gun_drop: Node3D                        ## broń, która wypadła z rąk

## Klipy jednorazowe i śmierć (modele z `"clips": true` w SPEC): trafienie, atak, śmierć; poza bazowa przechodzi płynnie (wagi), klip leży na wierzchu.
const CLIP_DUR := {"hit": 0.32, "attack": 0.42}
const DEATH_DUR := {"biped": 1.15, "quad": 0.85}
## Kierunek upadku dwunożnych, które z profilu SPEC `death` padają na plecy (`_death_flips`): trafiony z tyłu albo w biegu na
## strzelającego szybciej niż DEATH_RUN_PX (rozpęd) pada twarzą w przód. Dotąd każdy osobnik padał zawsze w tę samą stronę i tak samo,
## niezależnie od tego, skąd przyszła kula. Padający w przód z profilu (Wołek, Rzeźnik) zostają przy nim — ciężki Wołek na plecach
## siedział na garbie — i dostają tylko szarpnięcie od strony kuli.
const DEATH_RUN_PX := 55.0                 ## px/s do przodu w chwili śmierci: powyżej trafiony z przodu pada w przód
## Upadek twarzą w przód rodzaju, który z profilu pada na plecy (klucze jak w SPEC `death`): proste nogi i rozrzucone ręce jak u Rzeźnika —
## przewrócony klęk z profilu zostawiał ludzkie sylwetki z biodrami w górze. Czas upadku zostaje z profilu.
const DEATH_PRONE := {"dir": -1.0, "lean": 0.0, "tilt": 84.0, "hands": [0.2, 1.0, 0.9], "feet": [-0.10, -0.25], "shift": 0.10, "straighten": 1.0}
const DEATH_JITTER := Vector3(3.0, 5.0, 0.1)  ## rozrzut osobnika: pochylenie ±3°, przewrót ±5° (najwyżej 90°), czas upadku ±10 %
## Wejście w śmierć (przegląd animacji śmierci 2026-12-15): w klatce `die()` gasły naraz podparcie kończyn pełzaczy i łap, kotwice stóp,
## sprężyna trafienia, ułożenie tasaka, oddech i nasłuch — kości skakały o 0,15–0,73 m w jednej klatce (Żerca, Skoczek, Rzeźnik w marszu).
## Poza kości, przechył i obrót modelu z chwili śmierci przechodzą w pozę upadku przez DEATH_BLEND s (`_blend_death_entry`).
const DEATH_BLEND := 0.15
## Zwłoki spadają na grunt (przegląd 2026-12-15): martwy wróg 2D zostaje w miejscu śmierci (enemy.gd `_phys_tick` kończy tik przed grawitacją),
## więc Skoczek zabity pod sufitem, w zrzucie albo w skoku leżał w powietrzu. view3d.gd mierzy promieniem drogę do gruntu pod stopami
## (`die`, `drop`), a model spada z grawitacją symulacji (enemy.gd GRAVITY); leżenie i zapadanie liczą się od lądowania.
const CORPSE_G := 900.0 * PX                ## m/s²
## Żerca ciągnie porwanego (przegląd animacji 2026-12-08, P4): ofiara leży za nim względem drogi, stopami do niego (player.gd `drag_face`),
## więc Żerca odwraca się ku niej, idzie tyłem, pochylony nisko nad nią, i trzyma ją łapami za kostki uniesionych nóg (char3d.gd `drag_lift`).
## Dotąd szedł przodem jak zwykle, a ofiara leżała w nim. Z barków na 1,9 m łapy (1,2 m) nie sięgają gruntu nawet w głębokim pochyleniu.
const DRAG_REACH_M := 0.68                 ## m od osi Żercy do kostek ofiary: player.gd DRAG_GAP_PX (12 px = 0,98 m) minus 0,30 m od pozycji leżącego do jego uniesionych kostek
const DRAG_WRIST := Vector3(-0.09, 0.09, 0.05)   ## m od kostki do nadgarstka: ku łydce (−x), w górę, na zewnątrz; pazury schodzą po boku nogi
const EDGE_FOOT_V := 4.0                     ## m/s: przesuwanie stopy, która nie stoi (lot, krok), na jej miejsce
const EDGE_CROUCH := 0.20                    ## m: biodra niżej w chodzie bez ofiary: noga na końcu podpory była za krótka i ciągnęła stopę ok. 12 cm
const EDGE_LAND_K := 1.15                    ## zapas zwykłej drogi stopy w ostatniej klatce kroku (`_edge_land`); dalej od miejsca lądowania robi krok poprawkowy
const EDGE_STEP_T := 0.16                    ## s: krok poprawkowy podpartej stopy …
const EDGE_STEP_LIFT := 0.09                 ## … m: jego wysokość …
const EDGE_STEP_TOL := [0.08, 0.2]           ## … m: i o ile stopa może stać od swojego miejsca bez niego [w postoju, w chodzie]
const DRAG_STOOP := 60.0                   ## stopnie na metr: mocniejsze pochylenie, gdy kostki leżą niżej niż DRAG_HANDS_Y …
const DRAG_STOOP_MAX := 26.0               ## … i jego granica
const DRAG_HOP_LIFT := 0.16                ## m szkieletu: podkurczenie nóg w skoku na stopień z ofiarą
const DRAG_WALL_IN := 150.0                ## px/s: najszybsze odsuwanie pleców od ściany …
const DRAG_WALL_OUT := 60.0                ## … i powrót,
const DRAG_WALL_K := 30.0                  ## 1/s: prędkość odsuwania na px brakującej drogi …
const DRAG_WALL_ACC := 3000.0              ## … px/s²: i jej narastanie: bez niego biodra ruszały od razu pełną prędkością (5 px w klatce przy 30 kl./s)
const DRAG_WALL_HOLD := 0.1                ## s po ostatnim kontakcie
const DRAG_SQUEEZE_V := 2.6                ## m/s: najszybsze schylanie ciągnącego (całe w SQUEEZE_LEAD)
const DRAG_REACH_K := 0.97                  ## część długości ręki, powyżej której ciało zsuwa się ku kostkom …
const DRAG_REACH_MAX := 0.35               ## … najwyżej o tyle m naraz (dwa przejścia)
const DRAG_PALM := 20.0                    ## stopnie: dłoń pochylona palcami w dół, na nogę
const DRAG_CLAW := 1.15                    ## rad: zgięcie pazurów na kostce
const DRAG_HANDS_Y := 0.45                 ## m nad gruntem: kostki uniesionych nóg (char3d.gd DRAG_LEG_LIFT)
const DRAG_LEAN := 35.0                    ## stopnie: tułów pochylony nad ofiarą
const DRAG_DROP := 0.28                    ## m: biodra niżej, na ugiętych nogach
const DRAG_TUG := 0.035                    ## m: szarpnięcie bioder w tył co krok
const HOLD_FOLLOW := 130.0                 ## px/s: najszybsze przejście dłoni do innego miejsca w trakcie chwytu
const HOLD_LEAD := 0.34                    ## s przed kontaktem, w których dłonie idą ku ofierze (`_hold_step`)
const HOLD_RUSH := 12.0                     ## 1/s: najszybsze sięganie, gdy do kontaktu zostało mało czasu (`_hold_pace`)
const HOLD_TURNED := 0.04                   ## s przed kontaktem, w których Mimik stoi już przodem do ofiary
const HOLD_TURN_MAX := 34.0                 ## 1/s: najszybszy obrót ku niej (pół obrotu w 0,06 s)
const HOLD_BODY := 0.24                    ## m od środka ofiary, w których kończą się nadgarstki (palce na jej tułowiu)
const HOLD_DIE := 0.3                      ## s po śmierci w chwycie: wydłużone ręce wracają do długości po przemianie
const HOLD_SKEW := 0.17                      ## m: o tyle prawa dłoń trzyma wyżej, a lewa niżej
const HOLD_FORE := 1.8                       ## najwięcej razy wydłuża się samo przedramię (ponad MORPH_ARM), zanim zacznie się ramię
const HOLD_SLACK := 0.13                     ## o tyle dłuższe niż droga do ofiary, żeby łokieć został zgięty
const HOLD_ELBOW := [Vector3(-0.2, 0.6, 0.8), Vector3(-0.2, -0.8, -0.5)]      ## łokcie w chwycie: prawy w górę i na bok, lewy w dół
const HOLD_SIDES := ["Right", "Left"]
const HOLD_ARM := 3.0                      ## najwięcej razy wydłużają się ręce sięgające dalekiej ofiary (`_hold_arms`)
const HOLD_AT := 0.12                      ## s po kontakcie, w których zastyga poza trzymania (`hold_sp`: chwyt Mimika)
## Ćma nie spada jak kamień: lekkie ciało z rozłożonymi skrzydłami prawie od razu łapie stałą prędkość (m/s, s dochodzenia do niej).
const MOTH_FALL := 1.7
const MOTH_FALL_TAU := 0.22
const MOTH_FALL_VARY := Vector2(0.75, 1.3)   ## …razy tyle u każdej: zabity rój rozsypuje się w dół, nie spada jedną grudą
const CORPSE_HOLD := 0.35                  ## s leżenia po upadku
const CORPSE_SINK := 0.45                  ## s zapadania się w ziemię, potem model znika
const CRAWLER_DEATH_ROLL := 170.0          ## stopnie: martwy pełzacz z poziomym tułowiem (Skoczek) przewraca się przez bok na grzbiet
const CRAWLER_DEATH_BACK := 108.0          ## stopnie: wyprostowany pełzacz (SPEC `death_fall` „back”, Żerca) pada w tył na plecy…
const CRAWLER_DEATH_NECK := Vector3(12.0, 26.0, 8.0)   ## stopnie w tył: grzbiet, szyja i głowa padającego na plecy — zgarbiony leżał z czaszką sterczącą w górę, jakby siedział
const CRAWLER_DEATH_TWIST := 18.0          ## …z lekkim skrętem na bok, żeby w kamerze z boku nie leżał płasko w profilu
const FLOOR_FULL_EVERY := 0.15             ## s: pełny przebieg otoczki skóry w _floor_penetration (między nimi tylko próbki przy gruncie)
const FLOOR_BAND := 0.15                   ## m: próbki do tylu nad najniższą zostają kandydatami do następnego pełnego przebiegu
const BLEND_RATE := 9.0                    ## 1/s: tempo przechodzenia między pozami bazowymi
## Reakcja na trafienie z kodu (ANIM_QUALITY_PLAN.md A6): dwunożni bez klipu trafienia — sprężyna drugiego rzędu jak u graczy (char3d.gd A1,
## te same HIT_OMEGA i HIT_ZETA). Kolejne trafienia dodają się do trwającego ruchu, więc dwa trafienia w jednym błysku to dwa szarpnięcia.
## Wołek i czworonogi zostają przy klipie „hit” (CLIP_DUR); Stalker nie reaguje wcale — jest nieśmiertelny i nie podaje `hit_seq` ani błysku.
## Łupacz (A6h) ma tę samą sprężynę, ale nakładaną na pozę z własnych klipów (`_burrow_hit`) — klipu trafienia nie ma, a `_pose_burrower`
## nie pokazywał żadnej reakcji.
## Gesty z `trigger("attack", nazwa)`, które nie są ciosem (ryk Wołka przy „zauważył cię”, otrząśnięcie po ogłuszeniu): bez obwódki zapowiedzi
## i z przejściem z bieżącej pozy (`_start_blend`), a nie skokiem do pierwszej klatki gestu.
## Gesty bez obwódki i z wejściem z bieżącej pozy: ryk i otrząśnięcie Wołka, klęknięcie i wabik Stalkera (ST3.5, ST1.4) oraz jego ciosy
## w barykadę (ST2.6) — żaden nie zapowiada ciosu w gracza.
const GESTURES := ["roar", "butcher_roar", "shake", "cower", "cower_l", "bait", "rend", "rend_l", "rend_both", "ram", "ram_l"]
## Zapowiedzi, które w kontakcie oddają ciało pozie ruchu z przejściem (`_start_blend`) zamiast grać powrót klipu: `charge_paw` → galop (A2), `charge_butcher` → szarża Rzeźnika.
const RELEASES := ["charge_paw", "charge_butcher"]
## Chwile zapowiedzi `charge_paw` (ułamek zapowiedzi → zdarzenie efektu, `_fx_step`): prychnięcie parą przy odchyleniu i dwa grzebnięcia stopą.
const PAW_CUES := [[0.14, "snort"], [0.56, "paw"], [0.78, "paw"]]
## Gesty z krzykiem (s klipu): chwile gęstych obłoków pary z rozwartej paszczy (`_roar_puffs`, tylko z `breath_fx`) i mnożnik ich siły.
const ROAR_PUFFS := {"butcher_roar": [0.20, 0.30, 0.40, 0.50]}
const ROAR_PUFF_K := 1.4
const DRIP_MAX := 1.3                      ## SPEC `wounds.skinned`: najdłuższa strużka po pogłębieniach (× `drip[1]`, w promieniach świeżej rany)
## Cios tasakiem (Rzeźnik, raport Rzeznik-AAA etap 3): s po kontakcie, gdy ostrze dochodzi do gruntu — zdarzenie `chop` (iskry, rysa, huk) idzie
## z zegara klipu, w klatce, w której widać uderzenie. Prześwit (px), poniżej którego zamach zmienia wariant (x — w całości, y — jeszcze wcale):
## CLEAVE_ROOM — zza barku (`cleave_low`) zamiast znad głowy, CLEAVE_TIGHT — przy żebrach (`cleave_tight`, pod kładką 2 kafle nad podłogą).
const CHOP_T := 0.06
## Broń zwłok (`_rest_blade`): część czasu upadku, w której kładzie się na gruncie, i granice pochylenia.
const REST_BLADE := Vector2(0.45, 0.95)
const REST_BLADE_HAND := 14.0                     ## m/s: najszybszy ruch dłoni z bronią zwłok względem barku
const REST_BLADE_SWING := 16.0                    ## rad/s: najszybszy obrót ręki (osi bark–dłoń) z bronią zwłok
const REST_BLADE_ELBOW := 10.0                    ## rad/s: najszybszy obrót łokcia wokół osi bark–dłoń
const REST_BLADE_OVER := 0.45                     ## m: tyle dłoń nad stopniem, gdy broń na nim leży
const REST_BLADE_NEAR := 0.2                      ## m: najbliżej barku dłoń z bronią zwłok (w fizyce złożona ręka: 0,22)
const REST_BLADE_YAW := 0.22                      ## rad: wychylenie osi od ciała
const REST_BLADE_PITCH := Vector2(0.9, -1.3)      ## rad: od najwyższego do najniższego pochylenia osi
const REST_BLADE_TURN := 14.0                     ## rad/s: najszybszy obrót dłoni z bronią zwłok
const REST_BLADE_STEP := 0.18                     ## rad: krok szukania pochylenia
const REST_BLADE_DEPTH := Vector2(-2.4, 0.8)      ## m od wroga w głąb sceny (tasak i ciało szerokiego Rzeźnika): lico tylnej ściany (płyta 0,3 m) i krawędź gruntu (Level3D DEPTH_BACK, DEPTH_FRONT, view3d ENEMY_Z)
const REST_BLADE_LIFT := 0.05                     ## s od śmierci, po których ręka w pełni trzyma tasak nad gruntem
const REST_BLADE_KEEP := Vector2(0.05, 0.95)      ## m: o tyle dłoń musi minąć wierzch stopnia, żeby broń przeszła z niego na grunt albo z powrotem (w upadku, w leżeniu)
const REST_BLADE_AIR := 0.1                       ## m: wyżej nad podporą broń jeszcze nie leży (`_death_rest`)
const REST_BLADE_DROP := Vector2(0.6, 1.0)        ## m, m/s: najwyżej tyle i tak szybko opada dłoń zwłok z ostrzem, które wisi nad gruntem
const REST_BLADE_DONE := Vector2(0.02, 0.04)     ## m, rad: bliżej celu dłoń z bronią już leży (`_death_rest`)
const REST_BLADE_WAIT := 2.0                     ## s po upadku: najdłużej tyle zwłoki czekają na broń
const BLADE_EDGE := 0.06                    ## m modelu: odstęp punktów brzegu ostrza (`_mark_blade_edge`)
const BLADE_FROM := 0.22                    ## m modelu od kości dłoni wzdłuż broni: dalej jest już samo ostrze (skóra dłoni sięga 0,216)
const CLEAVE_ROOM := Vector2(50.0, 58.0)
const CLEAVE_TIGHT := Vector2(42.0, 44.0)
const CLEAVE_STEP := 20.0                    ## px: niższy „prześwit” kolumny to ściana (0) albo stopień (ok. 13), nie strop — przy murze zamach dalej idzie znad głowy
const CLEAVE_SPAN := Vector2(-20.0, 26.0)    ## px wzdłuż zwrotu: tam sięga tasak w zamachu (za plecami i przed nim)
const CLEAVE_REACH := Vector2(24.8, 21.5)    ## px: najdalszy zasięg ostrza w zamachu i po uderzeniu w grunt (`_cleave_wall`)
const CLEAVE_RISE := 3.0                     ## px: o tyle dalej sięga ostrze, gdy po ciosie wraca przed murem w górę przez poziom (`_cleave_rise`)
const CLEAVE_LET := 120.0                    ## px/s (`_cleave_wall`)
const CLEAVE_LEAN := 9.0                     ## px: tyle przed murem cofa się tułów, resztę same dłonie
const CLEAVE_PROBE := 7.5                    ## px: co ile próbka prześwitu w CLEAVE_SPAN (węziej niż kafel; próbka −12,5 px to tylny brzeg ciała)
const FX_MAX := 8                            ## najwięcej zdarzeń efektów (`take_fx`) czekających na widok — dalej najstarsze przepadają
const PANT_T := 3.0                          ## s zadyszki po szarży: para z nozdrzy co drugi krok, a w miejscu co PANT_GAP
const RUN_PANT := Vector2(0.9, 2.2)          ## s galopu, po których wilk się zadyszał, i jak długo dyszy po zatrzymaniu
const PANT_GAP := 0.55                       ## s między obłoczkami pary w zadyszce na stojąco (ogłuszony, hamuje, czeka)
const HIT_SPRING_KINDS := ["wolek", "skoczek", "zerca", "slepiec", "podsluchacz", "kaplan", "rzeznik", "mimik", "lupacz", "stalker", "trzosek"]
## Szczyt pojedynczego trafienia (× `clip_amp`): tułów (°, od źródła), ugięcie (m), ręce (m, dłonie odrzucone od źródła i w górę), biodra (m, od źródła)
const HIT_REACT := Vector4(13.0, 0.04, 0.15, 0.035)
const HIT_MAX := Vector4(22.0, 0.09, 0.26, 0.06)    ## limity serii trafień
const WALK_SINK := 0.09                          ## to samo dla SPEC `stand`, gdy druga stopa jest w powietrzu
const LOCK_SINK := 0.035                         ## m modelu: najwięcej, o ile kotwica stopy może obniżyć biodra ponad wolną stopę (`_apply_biped`);
                                                 ## przy 0,03 prawa stopa Kapłana pod koniec podpory wymagała 0,0301 — kotwica puszczała klatkę przed
                                                 ## oderwaniem i łapała stopę klipu 0,15 m dalej, po ziemi (1.7.877)
const HIP_RISE := 1.0                            ## m modelu/s: biodra wracają z obniżenia do zasięgu nóg płynnie (zerwana kotwica — bez podskoku)
var _hip_lower := 0.0
var _pose_dt := 1.0 / 60.0
const HIT_WINDUP_K := 0.5                  ## w zapowiedzi i w ciosie najwyżej połowa siły: reakcja nie zasłania zapowiedzi
const HIT_HEAD := 1                        ## bity `hit_zone` (enemy.gd HIT_HEAD / HIT_HEAVY / HIT_FIELD)
const HIT_HEAVY := 2
const HIT_PLATE := 8                       ## Łupacz (enemy.gd): cała płyta i miękkie miejsce ×1,5
const HIT_BELLY := 16
const HIT_PLATE_K := 0.35                  ## kula w płytę ledwie nim rusza, w brzuch kuli go mocniej
const HIT_BELLY_K := 1.7
const HIT_FIELD := 4
const HEAD_OMEGA := 19.0                   ## 1/s: sprężyna głowy szybsza od tułowia (to samo tłumienie Char3D.HIT_ZETA) — szarpnięcie, nie skłon
const HEAD_MAX := Vector2(0.75, 0.4)       ## rad: limity serii trafień w głowę (odchylenie, skręt)
const HIT_STEP_PHASE := Vector2(0.27, 0.6) ## ułamki czasu kroku ratunkowego (`heavy[2]`): stopa doszła, zaczyna wracać
const HIT_STEP_LIFT := 0.06                ## ułamek długości nogi: uniesienie stopy w kroku ratunkowym
## Rany na skórze (raport Wolek-AAA V1, SPEC `wounds`): punkt trafienia z serwera (`hit_at`, px względem stóp) → najbliższy kamerze punkt skóry
## (próbki wierzchołków przy kościach w bieżącej pozie) → jego UV; shader rysuje tam ranę z mokrym, ciemnym brzegiem. Bez nowych tekstur.
## Trafienie obok istniejącej rany ją pogłębia i poszerza; ponad WOUND_MAX nowa rana zastępuje najstarszą. Z rany krew spływa w dół
## ciała w bieżącej pozie (kierunek w UV z sąsiednich próbek skóry, `_drip_dir`), strużka rośnie przez ok. 1–2 s.
const WOUND_MAX := 12
const WOUND_STEP := 5                      ## co który wierzchołek siatki jest próbką skóry (SPEC `wounds.step`: gęściej)
const WOUND_LAT := 0.35                    ## m świata: najdalej w poprzek promienia od kamery, z którego bierzemy punkt skóry
const WOUND_FLEX := 0.6                    ## m świata: tak daleko od promienia szukamy skóry niesionej przez kilka kości (`flexed`), zanim policzymy jej prawdziwe miejsce
const WOUND_FIRM := 0.9                    ## od tej wagi najcięższej kości próbkę niesie ona sama
const WOUND_REACH := 0.7                   ## m: jak WOUND_LAT, ale dla ciała modelu z `wounds.spare` — kula przy ręce leci dalej, w tułów
const WOUND_CLEAR := 0.15                  ## m: tyle od skóry `wounds.apart` (uszy) w spoczynku, żeby rana przy nasadzie ucha nie malowała się na nim
const WOUND_VEIL := 0.06                   ## m: ucho bliżej niż tyle od linii do kamery zasłania ranę na głowie
const WOUND_FACE := 0.3                    ## waga odległości od promienia na głowie: ważniejsze, żeby rana była po stronie kamery (skroń, policzek) niż pod szczęką
const WOUND_TEMPLE := Vector3(0.07, 0.13, 0.03)      ## strzał w głowę rani skroń: od–do m od oka i co najmniej tyle nad nim (dalej i niżej jest małżowina)
const WOUND_HEAD_REACH := 2.0              ## m: jak WOUND_REACH dla strefy głowy — pod niskim stropem łeb jest daleko przed punktem trafienia
const WOUND_SOFT := 10                     ## co który wierzchołek jest próbką skóry z pełnymi wagami (`_skin_spot`)
const WOUND_FRESH := 0.15                  ## s po restarcie bez nowych ran: trafienie sprzed niego dochodzi do klienta z następną paczką
const WOUND_IN := 0.6                      ## punkt trafienia przesunięty ku osi ciała (kula trafia brzeg prostokąta strefy, skóra jest bliżej osi)
const WOUND_FN := """
uniform vec4 wounds[12];          // xy: UV środka rany, z: promień w UV, w: siła 0..1 (rany Wołka, V1)
uniform int wound_n = 0;
uniform float wound_grow = 1.0;   // mnożnik promieni: rośnie, gdy spada zdrowie
uniform vec4 wound_dir[12];       // xy: kierunek spływu krwi w UV (w dół ciała), z: długość strużki teraz, w: docelowa (promienie rany)
uniform vec3 wound_bruise = vec3(0.52, 0.16, 0.14);   // mnożnik albedo wokół rany (siniak); Stalker: przyciemnienie bez czerwieni (ST1.1)
uniform vec3 wound_run = vec3(0.13, 0.010, 0.008);    // strużka; Stalker: czarna maź
uniform vec3 wound_core = vec3(0.075, 0.006, 0.005);  // otwarta rana
"""
const WOUND_FRAG := """
	if (wound_n > 0) {
		// otwarta rana: ciemna czerwień z poszarpanym brzegiem; wokół krew i siniak; całość mokra (niska chropowatość przez gore_k)
		float wk = 0.0;
		float wb = 0.0;
		float dk = 0.0;
		for (int i = 0; i < wound_n; i++) {
			vec4 w = wounds[i];
			vec2 q = (UV - w.xy) / max(w.z * wound_grow, 1.0e-4);
			float r = length(q);
			r += 0.26 * sin(UV.x * 900.0 + w.x * 311.0) * sin(UV.y * 830.0 - w.y * 257.0);
			wk = max(wk, (1.0 - smoothstep(0.30, 0.52, r)) * w.w);
			wb = max(wb, (1.0 - smoothstep(0.45, 1.25, r)) * w.w);
			vec4 wd = wound_dir[i];
			if (wd.z > 0.05) {
				// strużka: wężyk wzdłuż kierunku spływu, cieńsza ku dołowi, z kroplą na końcu
				float a = dot(q, wd.xy);
				float c = dot(q, vec2(-wd.y, wd.x)) - 0.09 * sin(a * 6.0 + w.x * 517.0);
				float wid = mix(0.19, 0.07, clamp(a / max(wd.w, 0.1), 0.0, 1.0));
				float run = (1.0 - smoothstep(wid * 0.5, wid, abs(c))) * smoothstep(0.1, 0.35, a) * (1.0 - smoothstep(wd.z - 0.15, wd.z, a));
				float bead = 1.0 - smoothstep(0.08, 0.14, length(vec2(a - wd.z + 0.1, c)));
				dk = max(dk, max(run, bead * step(0.5, wd.z)) * w.w);
			}
		}
		ALBEDO = mix(ALBEDO, ALBEDO * wound_bruise, wb * 0.8);
		ALBEDO = mix(ALBEDO, wound_run, dk * 0.9);
		ALBEDO = mix(ALBEDO, wound_core, wk * 0.95);
		EMISSION *= 1.0 - 0.8 * max(wb, dk);
		gore_k = max(gore_k, max(max(wk, dk), wb * 0.55));
	}
"""
static var _wound_cache := {}              ## rodzaj → {binds: [[kość, bind pose, próbki (m siatki), UV], ...], uv_m: UV na metr siatki}
## Czarna maź Stalkera (ST1.1, SPEC `wounds.goo`): kolory shadera zamiast krwi Wołka; mokrość daje to samo `gore_k`.
const GOO_BRUISE := Vector3(0.42, 0.42, 0.46)
const GOO_RUN := Vector3(0.010, 0.010, 0.013)
const GOO_CORE := Vector3(0.004, 0.004, 0.006)
const WOUND_SHRINK := 0.45                 ## zasklepiona rana (SPEC `wounds.heal`) ściąga brzeg do tej części promienia, zanim zniknie
var _wounds: Array[Vector4] = []
var _wound_full: Array[Vector4] = []       ## rana w chwili otwarcia (zasklepianie `_heal_step` liczy od niej), te same indeksy co `_wounds`
var _wound_age: Array[float] = []          ## s od otwarcia albo pogłębienia rany
var _wound_run0: Array[float] = []         ## docelowa długość strużki w chwili otwarcia (promienie rany)
var _wound_dirs: Array[Vector4] = []       ## spływ krwi z ran (shader `wound_dir`), te same indeksy co `_wounds`
var _drip_grow := false                    ## któraś strużka jeszcze rośnie
var _wound_ring := 0
var wounds_added := 0                      ## rany dodane (testy)
var last_wound_uv := Vector2(-1.0, -1.0)   ## UV ostatniej rany (testy)
var _hp_frac := 1.0                        ## zdrowie z kontraktu widoku (`hp_frac`)
var low_hp := 0.0                          ## 0..1: zadyszka przy niskim zdrowiu (SPEC `wounds.low`)
var _pins: BodyWounds                      ## rany przypięte do kości (SPEC `wounds.pinned`: Trzosek, Skoczek, Rzeźnik)
var _pins_late := -10                       ## klatka, w której miejsca ran policzyły się ostatnio już po sprężynach (`_pins_sprung`)
var _pin_skin: Array = []                  ## SPEC `wounds.skinned`: próbki skóry (`_skin_sample`) pod ranami z `_pins`, w tej samej kolejności
var _wound_mats: Array = []                ## materiały ciała, na których widać rany: `_mats` bez broni (`death_blade.surface`)
const HIT_BURST := 3                       ## najwięcej reakcji z jednego skoku `hit_seq` (zaległe paczki, wejście w kadr)

var _tilt: Node3D                          ## przechył całego ciała (upadek) wokół stóp
var _w := {}                               ## wagi póz bazowych (idle / walk / windup / sleep)
var _clip := ""
var _clip_t := 0.0
var _shouting := false                       ## krzyk w polu ochronnym (`shield` z kontraktu widoku, Podsłuchacz)
var _fresh := 0.0                             ## s: tuż po restarcie misji żywy nie dostaje ran (`WOUND_FRESH`)
var _just_reset := false                     ## restart w tej klatce: krzyk zgłoszony razem z nim jest sprzed restartu i nie zaczyna klipu
var _washes := -1                            ## ostatni widziany licznik `washes` (Trzosek, Skoczek, Wołek, Rzeźnik, Żerca); −1 — jeszcze żaden
var _resets := -1                            ## ostatni widziany licznik restartów (`resets` z kontraktu widoku); −1 — jeszcze żaden
var _squeeze_by := Vector3.ZERO              ## przesunięcie dłoni pod niskim stropem z ostatniej klatki (`_squeeze_pose`)
var _hr_x := Vector4.ZERO                  ## sprężyna reakcji (HIT_SPRING_KINDS): tułów (°, + w tył), ugięcie (m), ręce (m, + w tył), biodra (m, + w tył)
var _hr_v := Vector4.ZERO
var _pl_x := 0.0                           ## rad: opad klatki po postawieniu stopy (SPEC `plant`, A4)
var _pl_v := 0.0
var plant_kicks := 0                       ## postawienia stopy, które poruszyły klatką (testy)
var _hr_cap := 1.0                         ## mnożnik limitów HIT_MAX (ciężkie trafienie: `hit_zones.heavy[0]`), wraca do 1 po wygaśnięciu
var _hd_x := Vector2.ZERO                  ## sprężyna głowy (strefa głowy, A6): odchylenie (rad, + od przodu w tył) i skręt (rad)
var _hd_v := Vector2.ZERO
var _hd_twist := 0.0                       ## znak skrętu głowy: na zmianę przy kolejnych trafieniach w głowę
var _lj_t := 10.0                          ## s od szarpnięcia łap (SPEC `limb_jerk`, Skoczek A4)
var _lj_dur := 0.0
var _lj_k := 1.0                           ## siła szarpnięcia: × `heavy` przy ciężkim trafieniu, × HIT_WINDUP_K w zapowiedzi
var _lj_front := true                      ## z przodu — dłonie, z tyłu — stopy
var _lj_side := 1.0                        ## mocniej prawa (+1) albo lewa łapa pary: na zmianę przy kolejnych trafieniach
var _lj_w := 0.0                           ## waga szarpnięcia w tej pozie
var limb_jerks := 0                        ## szarpnięcia łap (testy)
var _hr_step_t := -1.0                     ## s od ciężkiego trafienia z krokiem ratunkowym, < 0 — brak
var _hr_step := 0.0                        ## m modelu kroku w osi szkieletu (znak = kierunek)
var _hr_step_side := "Left"
var _hr_step_dur := 0.75
var head_hits := 0                         ## reakcje na trafienie w głowę (testy)
var heavy_hits := 0                        ## reakcje na ciężkie trafienie (testy)
var _hit_seen := -1                        ## ostatni `hit_seq` z kontraktu widoku (−1: jeszcze żaden — pierwszy przyjmujemy bez reakcji)
var _hit_flash := false                    ## rodzaje bez `hit_seq`: błysk w poprzedniej klatce (reakcja na zbocze)
var hit_reacts := 0                        ## liczba reakcji na trafienie (testy)
var _dead := false
var _dead_t := 0.0
var _dead_from := {}                       ## poza w chwili śmierci (płynne wejście w upadek)
## Odchylenie sprężyny trafienia w chwili śmierci: wygasa w pozie upadku przez DEATH_SPRING_T s. Do 1.7.890 znikało w klatce `die()` —
## zabójcza kula w trakcie reakcji na poprzednią szarpała tułowiem i pazurami (Kapłan z `hit_amp`: 6,6 cm w pierwszej klatce).
const DEATH_SPRING_T := 0.3
var _dead_spring := Vector4.ZERO
## Dane bieżącego upadku. Kotwica jest lokalna, a drogę ogranicza najbliższa ściana.
var _limb_hulls := {}
var _death_hanging := false
var _death_charge := false
var _death_support_x := NAN
var _death_side := 1.0
var _death_slide := 0.0
var _death_hit := false
const Ragdoll := preload("res://scripts/enemy_ragdoll.gd")
const SkinHull := preload("res://scripts/skin_hull.gd")
## Napęd tułowia ragdolla ku pozie upadku (1/s²): do kontaktu z gruntem (x) i po osłabnięciu w RAG_RELAX s (y) — wtedy o ułożeniu
## decydują ciężar, ściany i inne zwłoki (enemy_ragdoll.gd).
const RAG_TORSO_K := Vector2(220.0, 22.0)
const RAG_RELAX := 0.35
const RAG_FADE := 0.6                       ## s po rozluźnieniu: napęd obrotu tułowia i kończyn gaśnie do zera — leżące ciało układa ciężar, nie animacja
const RAG_REST_MAX := 0.9                  ## s po upadku: zwłoki oparte o grunt zastygają, nawet jeśli fizyka jeszcze nie usnęła (resztka
                                           ## osiadania to centymetry); ciało w locie (spada z kładki) leci dalej
const RAG_REST_SPEED := 0.6               ## m/s: wymuszony spoczynek (RAG_REST_MAX) tylko przy wolniejszym tułowiu — ciało spadające z pomostu
                                           ## i ocierające się kończyną o krawędź nie zastyga w powietrzu (opadająca ręka zastygnięcia nie wstrzymuje)
const RAG_LEG_WAIT := 1.8                 ## s po upadku: najdłużej tyle zwłoki oparte o stopień albo ścianę (`Ragdoll.propped`) czekają na nogę, która jeszcze
                                           ## opada — klękały tam i zastygały z goleniami w powietrzu, zanim te położyły się na podłodze
const RAG_FALL_MAX := 4.0                 ## s po upadku: najpóźniej wtedy zaczyna się leżenie zwłok, nawet jeśli ragdoll jeszcze nie zastygł
                                           ## (ciało spadające daleko za mapę nie wisi w nieskończoność)
const RAG_PULL := 0.25                     ## m: przy uskoku (ragdoll `edge`) otoczka ściąga ciało w dół tylko z tej wysokości nad podporą — wyżej
                                           ## ciało spada samo (fizyka), a ściąganie dodawałoby mu drugie spadanie
const RAG_FULL_EVERY := 0.1                ## s: pełny przebieg otoczki skóry w `_apply_ragdoll`, pomiędzy tylko próbki przy gruncie
const RAG_BAND := 0.35                     ## m: próbki do tylu nad najniższą zostają kandydatami (ciało obraca się szybko w upadku)
const RAG_CAND := 128                      ## najwięcej kandydatów — najniższe z pasa (leżące ciało ma w nim prawie całą skórę)
const RAG_STALE := 0.02                    ## m: kandydaci najniżej wyżej niż tyle nad gruntem — ciało się obróciło, pełny przebieg od razu
var _rag_cand := PackedInt32Array()
var _rag_full_t := 0.0
var _rag_drop_v := 0.0                    ## m/s: opadanie otoczki skóry ku gruntowi (`_apply_ragdoll`)
var _rag_land := INF                       ## s od śmierci: tułów pierwszy raz oparł się na zwłokach albo pomoście — tu kończy się choreografia
var _rag_edge := INF                       ## s od śmierci: tułów pierwszy raz nad uskokiem (krawędź pomostu, stopień) — choreografia też się kończy,
                                           ## inaczej napęd trzymałby go w powietrzu na wysokości pomostu
var _ragdoll: Ragdoll
var rag_space: Ragdoll.Space               ## wspólna przestrzeń zwłok widoku (view3d.gd): kafle mapy i inne ciała; null — bez tych kolizji
var _rag_wait := false                     ## w chwili śmierci w przestrzeni zwłok zabrakło miejsca (Space.has_room): pada samym klipem,
                                           ## a ragdoll dołącza w locie, gdy któreś ciało zastygnie albo w następnej klatce (limit startów)
var _rag_t0 := 0.0                         ## s od śmierci: start ragdolla (później, jeśli czekał na miejsce) — od niego rośnie udział fizyki
var _rag_kick := Vector3.ZERO              ## pchnięcie trafienia z chwili śmierci — dostaje je też ragdoll spóźniony o RAG_KICK_LATE s
const RAG_OWN_PX := 13.0                   ## px: połowa szerokości ciała 2D (`_start_ragdoll`)
const RAG_KICK_LATE := 0.1                 ## s: start ragdolla do tylu po śmierci (limit startów na klatkę) zachowuje pchnięcie trafienia;
                                           ## później ruch niesie już sama poza upadku
const RAG_SLIDE := 0.3                     ## s od startu spóźnionej fizyki Rzeźnika (`own_px`): przejście z pozy klipu w pozę fizyki
const RAG_GONE := 0.5                      ## s poza kadrem: po dłuższej przerwie zwłoki Rzeźnika, które nie zdążyły zastygnąć, liczą fizykę od nowa
const RAG_WARM := 5                        ## kroków fizyki przed pierwszą klatką w kadrze (`Ragdoll.warm`)
var _left_t := 0.0                         ## `_dead_t` z chwili wyjścia z kadru
var _death_rest := false
var _lie_from := 0.0                       ## s od śmierci: Rzeźnik najwcześniej od tej chwili układa się i leży (`_calm_t`)
var _rest_at := INF                        ## s od śmierci: zwłoki zastygły (`_death_rest`) — od tej chwili liczy się leżenie (`_lie_t`)
var corpse_hold := CORPSE_HOLD  ## Widok przedłuża leżenie tylko dla widocznych zwłok.

var _death_meshes: Array[GeometryInstance3D] = []
var _gone := 0.0                           ## 0..1: ile zwłok już zniknęło (`_fade_corpse`)
var _death_dir := 0.0                      ## kierunek tego upadku (die): −1 twarzą w przód, +1 na plecy; 0 = z profilu SPEC
var _death_rel := 0.0                      ## strona trafienia, które zabiło: +1 z przodu, −1 z tyłu, 0 nieznana (szarpnięcie jak z przodu)
var _death_var := Vector3(0.0, 0.0, 1.0)   ## rozrzut osobnika (DEATH_JITTER): Δ pochylenia °, Δ przewrotu °, mnożnik czasu upadku
var _death_rot: Array[Quaternion] = []     ## lokalne obroty kości w chwili śmierci (DEATH_BLEND)
var _death_pos := PackedVector3Array()     ## lokalne pozycje kości w chwili śmierci
var _death_skip := PackedByteArray()       ## 1 — kość łańcucha sprężyn (włosy, szata): prowadzi ją symulator, nie przejście
var _death_tilt0 := Transform3D.IDENTITY   ## przechył (`_tilt`) w chwili śmierci
var _death_pivot0 := Transform3D.IDENTITY  ## obrót i skala modelu (`_pivot`) w chwili śmierci
var _drop_total := 0.0                     ## m spadania zwłok do gruntu (CORPSE_G)
var _drop_v0 := 0.0                        ## m/s prędkości w dół w chwili śmierci
var _land_t := 0.0                         ## s od śmierci do lądowania zwłok
var _fwd_speed := 0.0                      ## prędkość do przodu z ostatniej pozy (px/s, < 0 w tył) — rozpęd w chwili śmierci
var _move_sign := 1.0                      ## znak ostatniego ruchu względem przodu (prędkość z okna symulacji jest bez znaku)
var fx_on := false                         ## model wysyła zdarzenia efektów (SPEC `steps` / `breath_fx` / `ceiling_grip`) — view3d czyta je `take_fx`
var _fx: Array = []                          ## zdarzenia od ostatniego `take_fx`: {"ev": "step"/"breath", …}
var _step_n := 0                             ## ⌊faza kroku / π⌋ z poprzedniej klatki: zmiana = postawienie stopy (`_heavy_gait`, szarża)
var _step_seen := false
var _step_landing := false                   ## ostatni krok liczony z postawienia stopy (`_landings`)
var _step_gallop := false                    ## ostatnie zdarzenie kroku liczone galopem (`_fx_step`)
var _chop_prev := -1.0                       ## s klipu ciosu `cleave` z poprzedniej klatki (`_chop_cue`); −1 poza nim
var _low_w := Vector2.ZERO                   ## udział zamachu zza barku (x, `cleave_low`) i przy żebrach (y, `cleave_tight`) według prześwitu nad nim
var _blade_was := Vector3.ZERO               ## oś ostrza w poprzedniej klatce (układ wroga, `_ease_blade`); zero — jeszcze nie rysowane
var _blade_side := Vector3.ZERO              ## szerokość ostrza w poprzedniej klatce (układ wroga, `_ease_blade`)
var _blade_late := 0.0                       ## s: jak długo ostrze goni cel dalej niż o krok (`_ease_blade`)
var _blade_flip := 0.0                       ## strona (znak) trwającego przewrotu na drugi płaz
var _weapon_skin := PackedByteArray()        ## 1 — próbka `_hull` to broń w dłoni, nie skóra (`_mark_weapon_skin`, tylko z `death_blade.rest_lean`), albo ogon (`_mark_tail`)
var _weapon_points := {}                     ## te same próbki jako punkty w przestrzeni kości dłoni (`_fist_points`)
var _rest_points := PackedVector3Array()     ## punkty broni zwłok, które szukają podpory (`_mark_blade_edge`)
static var _blade_points: Dictionary = {}    ## rodzaj + model → skrajne punkty broni `_blade[3]`
static var _weapon_cache: Dictionary = {}    ## klucz otoczki → [`_weapon_skin`, `_weapon_points`, `_rest_points`]
var _light_skin := PackedByteArray()         ## 1 — próbka `_hull`, na której nie stoją zwłoki oparte o stopień albo ścianę: broń i ogon (`_weapon_skin`) oraz tkanina (`_mark_light_skin`)
var _cloth := PackedInt32Array()             ## próbki `_hull` na tej tkaninie (`_lay_cloth`)
const CLOTH_TRIES := 4                       ## najwyżej tyle razy na klatkę łańcuchy tkaniny idą w górę (zwykle wystarczają dwa)
static var _light_cache: Dictionary = {}     ## klucz otoczki → [`_light_skin`, `_cloth`]; poza `skin_caches`, bo liczy ją dopiero pierwsza śmierć (do 0,4 ms na rodzaj), a nie `setup`
var _blade_len := 0.0                        ## m modelu: od kości dłoni do czubka broni
const REST_NONE := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
var _rest_lay := REST_NONE                   ## ułożenie dłoni z bronią zwłok w poprzedniej klatce (układ wroga); REST_NONE — jeszcze nie
var _rest_pitch := INF                       ## rad: pochylenie broni zwłok w poprzedniej klatce; INF — szukanie od góry
var _rest_fist := PackedVector3Array()       ## pięść na rękojeści zwłok (`_fist_points`)
var _rest_shift := Vector3.ZERO              ## m: odsunięcie dłoni z bronią zwłok w poziomie w poprzedniej klatce: od muru i od granic głębi (układ wroga)
var _rest_drop := 0.0                       ## m: o tyle opadła już dłoń zwłok z ostrzem, które wisiało nad gruntem (REST_BLADE_DROP)
var _rest_hand := Vector3.INF                ## m: dłoń z bronią zwłok względem barku w poprzedniej klatce (układ wroga); INF — jeszcze nie
var _rest_elbow := Vector3.ZERO              ## kierunek, w którym zgina się łokieć tej ręki (prostopadły do osi bark–dłoń, układ wroga); zero — jeszcze nie
var _rest_past := false                      ## ręka nie sięga na wierzch kafla, w którym tkwi: broń kładzie się za nim (do końca śmierci)
var _rest_over := INF                        ## m: wysokość dłoni, od której liczy się podpora broni zwłok (z zapasem REST_BLADE_KEEP), układ wroga
var _rest_moves := false                     ## broń zwłok jeszcze nie doszła na miejsce
var _rest_side := 0.0                        ## broń zwłok (`_rest_blade`): po której stronie ciała leży (±1 w osi z wroga); zero — jeszcze nie
var _blade_nat := Vector3.ZERO               ## ta sama szerokość, zanim `_face_blade` obróci płaz ku kamerze: dłoń na przedłużeniu przedramienia
var _wall_w := 1.0                          ## waga `wall_dir` poza samą ścianą: 0 w klipie i w stanach z własnym kierunkiem ostrza (`_wall_step`)
var _sq_add := {}                            ## o tyle `_squeeze_pose` obniżył `_last_p` (`_start_blend`)
var _cleave_need := 0.0                      ## px: o tyle cofnięty jest zamach przed ścianą (`_cleave_wall`)
var _blade_turn := 0.0                       ## ostatni obrót dłoni z `_clamp_blade` (rad): w następnej klatce ta sama strona ma pierwszeństwo
var _roar_prev := -1.0                       ## s klipu gestu z krzykiem z poprzedniej klatki (`_roar_puffs`); −1 poza nim
var _paw_prev := -1.0                        ## postęp zapowiedzi `charge_paw` z poprzedniej klatki (`_paw_cues`); −1 poza nią
var _breath_prev := 0.0                      ## faza oddechu z poprzedniej klatki (`IdleLife.breath_phase`): zawinięcie = wydech
var _pant_t := 0.0                           ## s zadyszki po szarży (PANT_T)
var _run_t := 0.0                            ## s galopu bez przerwy (RUN_PANT)
var _step_count := 0                         ## kroki od początku — co który para z nozdrzy w marszu
var _tread := 1.0                            ## głośność kroków 0..1 z `view_info` (`tread`; Stalker: 1 w polowaniu, 0 w czatowaniu i wspinaczce)
var _drag_n := 0                             ## ⌊faza − `steps.drag`⌋ z poprzedniej klatki: zmiana = szurnięcie ciągniętej stopy (`_drag_cue`)
var _pant_puff_t := 0.0                         ## s do następnego obłoczka w zadyszce na stojąco
var finished := false:                     ## martwy i po animacji — można ukryć (zwłoki przestają podpierać inne ciała)
	set(value):
		finished = value
		if _ragdoll != null:
			_ragdoll.solid = not value
var skip_skeleton := false                 ## poza kadrem (view3d.gd): `pose` prowadzi tylko zegary klipów, fazę kroku i wagi, bez szkieletu i materiałów
var _skipped := false                      ## był poza kadrem: pierwsza poza po powrocie bez mieszania ze starą (`_pose_biped`) — stare wagi spoczynku
                                           ## z chwili zniknięcia mieszały się z chodem przez 0,3 s i stopa leciała 65 cm w klatce (wejście w kadr)
var _qsamp := {}                           ## próbki animacji czworonoga: nazwa → [rotacje, pozycje]
var _eye_w := 0.0                          ## waga rozżarzenia oczu przy zapowiedzi ciosu 0..1
var _qs := 0.0                             ## waga siadu czworonoga 0..1 (idle = siedzi i czeka)
var _qw := 0.0                             ## waga biegu czworonoga 0..1
var _spine: Array = []                     ## kości kręgosłupa czworonoga
const STILL_T := 0.06
var _slow_t := 0.0                         ## s, odkąd stoi, choć symulacja zgłasza bieg
var _still: Array = []                     ## [kość, obrót spoczynkowy] kości czworonoga bez ścieżek w klipach (`_sample_quad`)
static var _still_of := {}                 ## rodzaj → `_still`
var _last_p := {}                          ## ostatnia poza bazowa biped (po wagach)
var _air_w := 0.0                          ## 0..1 waga pozy skoku / spadania (prędkość pionowa wroga z view3d.gd)
var _air_vy := 0.0                         ## px/s (+ = w dół)
var _airborne := false
var _sp := 0                               ## stan specjalny wroga z gry (Wołek: 1 zapowiedź szarży, 2 szarża, 3 zapowiedź rzutu, 4 oszołomiony)
var _inv_w := 0.0                          ## 0..1 odwrócenia do góry nogami (wiszący Skoczek / śpiąca Ćma): płynny obrót przy budzeniu
var _model_h := 1.0                        ## wysokość modelu w spoczynku (m, natywna skala)
## Klipy animacji (char_clips.gd): chód dwunożnych — biodra i nogi z klipu, postawa i ręce dalej z profilu rodzaju.
var clips_on := true                       ## false = same pozy z kodu (porównania w tools/shot_enemy_clip3d.gd)
var walk_set := ""                         ## zestaw klipów wymuszony przed setup() (porównania); pusty = `walk_clip` ze SPEC
var model_path := ""                       ## plik modelu wymuszony przed setup() (strój zwłok, corpse3d.gd); pusty = `model` ze SPEC
var hull_skip: PackedStringArray = []      ## siatki pominięte w otoczce skóry (zwłoki opierają się ciałem, nie plecakiem — corpse3d.gd)
var _cset := ""                            ## zestaw klipów tego wroga
var _tree: AnimationTree
var _ck := 0.0                             ## 0..1 udział klipów w stanach, które je mają (gaśnie po śmierci)
var _cwalk := 0.0                          ## 0..1 łączna waga klipów w tej klatce (stopy i kolana z klipu)
var _cwalk_raw := 0.0                      ## …przed przejęciem przez gest z `motion.tres` (czy `_cfoot`, `_chand` i `_chips` są z tej klatki)
var _cfoot_k := 1.0                        ## 0..1: udział stóp klipu wobec gestu (1 − `_motion_weight`, gest bez kanałów stóp w marszu: 1); do 1.7.890
                                           ## stopy klipu znikały naraz, gdy waga gestu doszła do 1 — stopa w kroku spadała o 41 cm (Kapłan: chód → krzyk)
var _chand_k := 1.0                        ## 0..1: udział dłoni i kołysania bioder klipu wobec gestu (1 − `_motion_weight`)
var _carm := 0.0                           ## 0..1 waga stanów, w których ręce idą z klipu (zapowiedź i cios)
var _catt := false                         ## rodzaj ma zapowiedź i cios z klipu
var _windup_t := 0.0                       ## s od wejścia w zapowiedź ciosu (czas klipu)
var _chand := {}                           ## strona → pozycja dłoni z klipu (przestrzeń szkieletu)
var _cw := {}                              ## stan → waga (wejście dla CharClips.drive)
var _cprog := {}
var _cfoot := {}                           ## strona → Transform3D stopy z klipu (przestrzeń szkieletu)
var _cknee := {}                           ## strona → kierunek kolana w klipie (biegun IK nogi)
var _crise := 0.0                          ## o tyle biodra stoją wyżej niż w klipie (jednostki modelu)
var _chips := Vector3.ZERO                 ## przesunięcie bioder z klipu względem spoczynku — ręce idą za ciałem

## Rekwizyty na szkielecie wroga, które nie są rodzajem wroga (narzędzia i testy iterują po SPEC — tu ich nie widzą); setup() czyta oba.
## Zwłoki w świecie (corpse3d.gd, MIMIC_PLAN.md M3): ten sam model i dopasowanie co Mimik (strój wybiera `model_path`), bez oczu, broni i klipów —
## poza leżenia wypiekana raz przy budowie. Mimik udający zwłoki (M5) używa tej samej pozy i materiału.
const PROP_SPEC := {
	"corpse": {"no_heed": true, "model": "res://art/char3d/mpfb/male_scav.glb", "fit": ["height", 22.0], "fit_mesh": "body", "frame_h": 28.0, "cycle": 0.8, "human": true, "scale": 1.0,
		"lie_clip": "down",                   # klip upadku gracza: jego koniec to poza leżenia (corpse3d.gd)
		"prof": {"lean": 3.0, "lean_walk": 7.0, "hy": 0.21, "hz": 0.80, "stride": 0.24, "sleep_lean": 3.0}},
}

## Wtórny ruch (ANIM_QUALITY_PLAN.md A6b): łańcuchy z SPEC `springs` prowadzi jeden SpringBoneSimulator3D — goni pozę z kodu i klipów
## z bezwładnością w świecie (wahadło czaszki w kroku, dół szaty przy zwrocie i trafieniu). Sam widok; w niskiej jakości wyłączone jak
## warkocz graczy (`Char3D.braid_spring`). Model bez tych kości (stary plik) — nic. Płaszczyzna podłogi (`_spring_floor`, co klatkę pod
## wrogiem) trzyma łańcuchy nad gruntem.
var springs: SpringBoneSimulator3D
var _spring_floor: SpringBoneCollisionPlane3D

## Pazury (ANIM_QUALITY_PLAN.md A6c): kości `<Strona>Claw<palec>_<1|2>` z `tools/rig_trellis.py --claws`; oś X kości to oś zginania
## (dodatni kąt — do wnętrza dłoni). Zgięcie z kodu (`_curl_claws`): w spoczynku luźno, w chodzie lekko, w zapowiedzi i krzyku
## rozczapierzone, przy trafieniu zaciśnięte, po śmierci zaciskają się powoli; każdy palec drga własnym rytmem.
const CLAW_REST := 0.22                    ## zgięcie w spoczynku (rad, na staw)
const CLAW_WALK := 0.12                    ## dodatkowe zgięcie w chodzie
const CLAW_SPREAD := -0.32                 ## zapowiedź i krzyk: pazury rozczapierzone (wyprostowane do tyłu)
const CLAW_SLEEP := 0.55
const CLAW_HIT := 1.0                      ## odruch przy trafieniu: zacisk
const CLAW_CLIMB := 0.75                   ## chwyt krawędzi, desek i ziemi przy lądowaniu (ST2.5)
const CLAW_DEAD := 1.15                    ## pośmiertny przykurcz
## Dłoń z rękojeścią (SPEC `grip`, Rzeźnik v2): pierwszy staw ok. 80°, drugi ok. 63° — pazury obejmują rękojeść tasaka
## (`rig_trellis.py --attach` kładzie ją tam, gdzie zamyka się pięść). Przy trafieniu zacisk mocniej, drganie słabsze niż w wolnej dłoni.
const CLAW_GRIP := [1.4, 1.1]
const CLAW_GRIP_HIT := 0.12
## Kciuk (`_find_thumbs`): nasada odsunięta od reszty i obrócona w bok, więc obrót wokół X kości wyginał go w bok albo na zewnątrz pięści —
## zgina się wokół własnej osi ku środkowym stawom palców zgiętych jak w pięści (kciuk na palcach). Mnożniki `_claw_k` na człon;
## pierwszy człon najwyżej THUMB_REACH kąta do pięści. Dłoń z rękojeścią: kciuk zamyka się na niej (THUMB_GRIP, rad).
const THUMB_CURL := [0.7, 0.6]
const THUMB_GRIP := [0.75, 0.6]
const THUMB_REACH := 0.85
## Pazury na rękojeści (`_fit_grip`): zgięcie każdego członu dobrane tak, by skóra pazura dotknęła rękojeści z luzem GRIP_CLEAR (m modelu);
## pazur zgina się najwyżej do GRIP_MAX (rad), kciuk najwyżej do THUMB_GRIP. Drganie dopasowanych pazurów tylko na zewnątrz (GRIP_WAVE).
const GRIP_CLEAR := 0.0015
const GRIP_MAX := 1.9
const GRIP_WAVE := 0.012
static var _grip_cache: Dictionary = {}     ## rodzaj + model → {indeks kości pazura: zgięcie (rad)}
var _claws: Array = []                     ## [indeks kości, obrót spoczynkowy, palec, człon, strona ±1, oś zgięcia, limit zgięcia (rad; INF), kciuk, zgięcie na rękojeści (rad; < 0 — brak)]
var _claw_k := CLAW_REST

## Łańcuchy wtórnego ruchu: `springs` i pierścień `skirt` rozpisany na łańcuchy (te same pola co w `springs`).
func _spring_list() -> Array:
	var list: Array = (_spec.get("springs", []) as Array).duplicate()
	var sk: Dictionary = _spec.get("skirt", {})
	if not sk.is_empty():
		var st: Array = sk["spring"]
		for i in int(sk["count"]):
			var n := "%s_%d" % [String(sk["name"]), i + 1]
			list.append([n + "_1", n + "_2", st[0], st[1], st[2], st[3]])
	return list

func _add_springs() -> void:
	var list: Array = _spring_list()
	if list.is_empty() or not Char3D.braid_spring:
		return
	var ok: Array = []
	for s in list:
		if _sk.find_bone(String(s[0])) >= 0 and _sk.find_bone(String(s[1])) >= 0:
			ok.append(s)
	if ok.is_empty():
		return
	if (_spec.get("wounds", {}) as Dictionary).get("skinned", false):
		_sk.skeleton_updated.connect(_pins_sprung)
	springs = SpringBoneSimulator3D.new()
	springs.name = "Springs"
	springs.set_setting_count(ok.size())
	for i in ok.size():
		var s: Array = ok[i]
		springs.set_root_bone_name(i, String(s[0]))
		springs.set_end_bone_name(i, String(s[1]))
		springs.set_extend_end_bone(i, true)                 # ostatnia kość też się wychyla (bez przedłużenia tylko wisiałaby na poprzedniej)
		springs.set_end_bone_direction(i, SkeletonModifier3D.BONE_DIRECTION_FROM_PARENT)
		springs.set_end_bone_length(i, float(s[5]))
		springs.set_radius(i, 0.02)
		springs.set_stiffness(i, float(s[2]))
		springs.set_drag(i, float(s[3]))
		springs.set_gravity(i, float(s[4]))
		springs.set_gravity_direction(i, Vector3.DOWN)
	_spring_floor = SpringBoneCollisionPlane3D.new()
	springs.add_child(_spring_floor)
	var legs: Array = (_spec.get("skirt", {}) as Dictionary).get("legs", [])
	if not legs.is_empty():
		# kapsuły wzdłuż ud i goleni (oś Y kości od głowy do następnej kości): szata odsuwa się przed nogą w kroku
		for side in ["Left", "Right"]:
			for k in 2:
				var bone := _sk.find_bone(PRE + side + ("UpLeg" if k == 0 else "Leg"))
				var child := _sk.find_bone(PRE + side + ("Leg" if k == 0 else "Foot"))
				if bone < 0 or child < 0:
					continue
				var length := _sk.get_bone_rest(child).origin.length()
				var cap := SpringBoneCollisionCapsule3D.new()
				cap.set_bone_name(_sk.get_bone_name(bone))
				cap.set_radius(float(legs[k]))
				cap.set_height(length + 2.0 * float(legs[k]))
				cap.set_position_offset(Vector3(0.0, length * 0.5, 0.0))
				springs.add_child(cap)
	# SPEC `spring_caps` (E7): [kość, kość końca, promień w m modelu] — kapsuła tułowia od głowy kości do głowy kości końca; włosy Stalkera
	# i łachman Ślepca wiszą za plecami i bez niej w garbie albo w wyprostowaniu wchodziły w plecy
	for c in _spec.get("spring_caps", []):
		var a := _sk.find_bone(PRE + String(c[0]))
		var b := _sk.find_bone(PRE + String(c[1]))
		if a < 0 or b < 0:
			continue
		var ga := _sk.get_bone_global_rest(a)
		var local := ga.basis.inverse() * (_sk.get_bone_global_rest(b).origin - ga.origin)
		var body := SpringBoneCollisionCapsule3D.new()
		body.set_bone_name(_sk.get_bone_name(a))
		body.set_radius(float(c[2]))
		body.set_height(local.length() + 2.0 * float(c[2]))
		body.set_position_offset(local * 0.5)
		body.set_rotation_offset(Quaternion(Vector3.UP, local.normalized()))
		springs.add_child(body)
	# SPEC `spring_back`: [kość, x w m modelu] — płaszczyzna pleców na kości, normalna w tył. Kapsuły odpychają od osi, więc płat rzucony
	# gwałtownym ruchem na przód ciała (Ślepiec: ściana, zwrot) już tam zostawał; za płaszczyznę nie przejdzie
	var sb: Array = _spec.get("spring_back", [])
	var on := _sk.find_bone(PRE + String(sb[0])) if not sb.is_empty() else -1
	if on >= 0:
		var ga := _sk.get_bone_global_rest(on)
		var inv := ga.basis.orthonormalized().inverse()
		var wall := SpringBoneCollisionPlane3D.new()
		wall.set_bone_name(_sk.get_bone_name(on))
		wall.set_position_offset(ga.basis.inverse() * (Vector3(float(sb[1]), ga.origin.y, 0.0) - ga.origin))
		wall.set_rotation_offset((inv * Basis(Quaternion(Vector3.UP, Vector3.LEFT))).get_rotation_quaternion())
		springs.add_child(wall)
	_sk.add_child(springs)

func _find_claws() -> void:
	_claws.clear()
	for bi in _sk.get_bone_count():
		var n := _sk.get_bone_name(bi)
		var at := n.find("Claw")
		if at < 0:
			continue
		var parts := n.substr(at + 4).split("_")
		if parts.size() != 2:
			continue
		_claws.append([bi, _sk.get_bone_rest(bi).basis.get_rotation_quaternion(), int(parts[0]), int(parts[1]), 1.0 if n.contains("Left") else -1.0,
			Vector3.RIGHT, INF, false, -1.0])
	_find_thumbs()

## Kciuk dłoni: palec, którego nasada leży najdalej od średniej nasad pozostałych (numer zależy od modelu: Rzeźnik 5, Ślepiec 4,
## lewa dłoń Podsłuchacza 3). Oś zgięcia z pozy spoczynkowej: kierunek pierwszego członu × kierunek do pięści — środka drugich
## stawów pozostałych palców zgiętych w pierwszym stawie o CLAW_GRIP[0]; ta sama oś w świecie dla obu członów (zgięcie w jednej
## płaszczyźnie), w układzie każdej kości.
func _find_thumbs() -> void:
	for side in [1.0, -1.0]:
		var fingers := {}                              # palec → [indeks w _claws członu 1, członu 2]
		for i in _claws.size():
			var c: Array = _claws[i]
			if float(c[4]) != side:
				continue
			if not fingers.has(int(c[2])):
				fingers[int(c[2])] = [-1, -1]
			fingers[int(c[2])][int(c[3]) - 1] = i
		var ok := {}
		for f in fingers:
			if int(fingers[f][0]) >= 0 and int(fingers[f][1]) >= 0:
				ok[f] = fingers[f]
		if ok.size() < 3:
			continue
		var base := {}
		for f in ok:
			base[f] = _sk.get_bone_global_rest(int(_claws[ok[f][0]][0])).origin
		var thumb := -1
		var far := -1.0
		for f in ok:
			var rest := Vector3.ZERO
			for g in ok:
				if g != f:
					rest += base[g]
			var d: float = (base[f] - rest / float(ok.size() - 1)).length()
			if d > far:
				far = d
				thumb = f
		var fist := Vector3.ZERO
		for f in ok:
			if f == thumb:
				continue
			var gf := _sk.get_bone_global_rest(int(_claws[ok[f][0]][0]))
			var mid := _sk.get_bone_rest(int(_claws[ok[f][1]][0])).origin
			fist += gf.origin + gf.basis.orthonormalized() * (Basis(Vector3.RIGHT, float(CLAW_GRIP[0])) * mid)
		fist /= float(ok.size() - 1)
		var t1: Array = _claws[ok[thumb][0]]
		var t2: Array = _claws[ok[thumb][1]]
		var g1 := _sk.get_bone_global_rest(int(t1[0]))
		var g2 := _sk.get_bone_global_rest(int(t2[0]))
		var dir := g2.origin - g1.origin
		var to := fist - g1.origin
		var axis := dir.cross(to)
		if axis.length() < 1e-6:
			continue
		axis = axis.normalized()
		for pair in [[t1, g1], [t2, g2]]:
			var c: Array = pair[0]
			c[5] = ((pair[1] as Transform3D).basis.orthonormalized().inverse() * axis).normalized()
			c[7] = true
		t1[6] = dir.angle_to(to) * THUMB_REACH

## Dłoń z rękojeścią (SPEC `grip`) i kością `<Strona>Grip` z `rig_trellis.py --attach` (głowa w środku rękojeści, oś Y wzdłuż niej): stałe
## CLAW_GRIP zamykały pazury Rzeźnika v2 obok rękojeści albo przez nią (krótsze palce głębiej, dłuższe luźno). Każdy pazur zgina się, aż
## jego skóra (wierzchołki z wagą pazura, skinning jak w grze) dotknie walca rękojeści: najpierw oba człony w proporcji CLAW_GRIP
## (THUMB_GRIP dla kciuka), potem sam drugi, potem sam pierwszy. Promień i zasięg walca z wierzchołków broni (`death_blade.surface`).
## Liczone raz na rodzaj przy budowie modelu; bez kości `Grip` albo przy kolizji już w spoczynku pazur zostaje przy CLAW_GRIP.
func _fit_grip() -> void:
	var side := String(_spec.get("grip", ""))
	var key := kind + model_path
	if not _grip_cache.has(key):
		_grip_cache[key] = _solve_grip(side, 1.0 if side == "Left" else -1.0)
	var fits: Dictionary = _grip_cache[key]
	for c in _claws:
		c[8] = float(fits.get(int(c[0]), -1.0))

func _solve_grip(side: String, sgn: float) -> Dictionary:
	var res := {}
	var hand := _sk.find_bone(PRE + side + "Hand")
	var gb := _sk.find_bone(PRE + side + "Grip")
	if hand < 0 or gb < 0 or not _spec.has("death_blade"):
		return res
	var to_hand := _sk.get_bone_global_rest(hand).affine_inverse()
	var g := to_hand * _sk.get_bone_global_rest(gb)
	var o := g.origin
	var a := g.basis.y.normalized()
	var xf := _transform_under(_sk, _model).affine_inverse() * _transform_under(_mesh, _model)
	var skin := _mesh.skin
	var bind_bone := PackedInt32Array()
	for b in skin.get_bind_count():
		var bone := skin.get_bind_bone(b)
		bind_bone.append(bone if bone >= 0 else _sk.find_bone(skin.get_bind_name(b)))
	# pazury tej dłoni: palec → [wpis członu 1, wpis członu 2]
	var fingers := {}
	var seg_of := {}                                   # indeks kości → [palec, człon]
	for c in _claws:
		if float(c[4]) != sgn: continue
		if not fingers.has(int(c[2])): fingers[int(c[2])] = [null, null]
		fingers[int(c[2])][int(c[3]) - 1] = c
		seg_of[int(c[0])] = [int(c[2]), int(c[3])]
	# rękojeść: zasięg kłykci palców wzdłuż osi, w nim mediana odległości wierzchołków broni od osi = promień
	var k_lo := INF
	var k_hi := -INF
	for f in fingers:
		if fingers[f][0] == null or bool(fingers[f][0][7]): continue
		var t := (_sk.get_bone_rest(int(fingers[f][0][0])).origin - o).dot(a)
		k_lo = minf(k_lo, t)
		k_hi = maxf(k_hi, t)
	var arr := _mesh.mesh.surface_get_arrays(int(_spec["death_blade"]["surface"]))
	var bv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bb: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var blade_xf := to_hand * _sk.get_bone_global_rest(bind_bone[bb[0]]) * skin.get_bind_pose(bb[0]) * xf
	var radial := PackedFloat32Array()
	var along := PackedFloat32Array()
	for v in bv:
		var p := blade_xf * v - o
		var t := p.dot(a)
		along.append(t)
		radial.append((p - a * t).length())
	var inside := PackedFloat32Array()
	for i in bv.size():
		if along[i] >= k_lo and along[i] <= k_hi: inside.append(radial[i])
	if inside.size() < 8:
		return res
	inside.sort()
	var hr := inside[inside.size() / 2]
	var h_lo := INF
	var h_hi := -INF
	for i in bv.size():
		if radial[i] < hr * 1.3:
			h_lo = minf(h_lo, along[i])
			h_hi = maxf(h_hi, along[i])
	# próbki skóry pazurów: [palec, [[człon 0 = kość stała | 1 | 2, punkt w przestrzeni kości (stałej: dłoni), waga], …]]
	var samples := {}
	for s in _mesh.mesh.get_surface_count():
		if s == int(_spec["death_blade"]["surface"]): continue
		var sa := _mesh.mesh.surface_get_arrays(s)
		if sa[Mesh.ARRAY_BONES] == null: continue
		var vs: PackedVector3Array = sa[Mesh.ARRAY_VERTEX]
		var bs: PackedInt32Array = sa[Mesh.ARRAY_BONES]
		var ws: PackedFloat32Array = sa[Mesh.ARRAY_WEIGHTS]
		var per := bs.size() / vs.size()
		for vi in vs.size():
			var finger := -1
			var claw_w := 0.0
			for slot in per:
				var bone := bind_bone[bs[vi * per + slot]]
				if seg_of.has(bone) and ws[vi * per + slot] > 0.0001:
					claw_w += ws[vi * per + slot]
					finger = int(seg_of[bone][0])
			if claw_w < 0.5: continue
			var terms := []
			for slot in per:
				var w := ws[vi * per + slot]
				if w < 0.0001: continue
				var bone := bind_bone[bs[vi * per + slot]]
				var local := skin.get_bind_pose(bs[vi * per + slot]) * (xf * vs[vi])
				if seg_of.has(bone) and int(seg_of[bone][0]) == finger:
					terms.append([int(seg_of[bone][1]), local, w])
				else:
					terms.append([0, to_hand * _sk.get_bone_global_rest(bone) * local, w])
			if not samples.has(finger): samples[finger] = []
			samples[finger].append(terms)
	for f in fingers:
		var c1 = fingers[f][0]
		var c2 = fingers[f][1]
		if c1 == null or c2 == null or not samples.has(f) or _sk.get_bone_parent(int(c1[0])) != hand: continue
		var thumb := bool(c1[7])
		var top1 := minf(float(THUMB_GRIP[0]), float(c1[6])) if thumb else GRIP_MAX
		var top2 := float(THUMB_GRIP[1]) if thumb else GRIP_MAX
		var ratio := float(THUMB_GRIP[1]) / float(THUMB_GRIP[0]) if thumb else float(CLAW_GRIP[1]) / float(CLAW_GRIP[0])
		var ctx := [c1, c2, samples[f], o, a, hr + GRIP_CLEAR, h_lo, h_hi]
		if not _grip_free(ctx, 0.0, 0.0):
			continue
		# 1: oba człony w proporcji; 2: sam drugi; 3: sam pierwszy — za każdym razem do pierwszego styku
		var a1 := _grip_close(ctx, func(x: float) -> Vector2: return Vector2(x, x * ratio), minf(top1, top2 / ratio))
		var a2 := a1 * ratio
		a2 = _grip_close(ctx, func(x: float) -> Vector2: return Vector2(a1, a2 + x), top2 - a2) + a2
		a1 = _grip_close(ctx, func(x: float) -> Vector2: return Vector2(a1 + x, a2), top1 - a1) + a1
		res[int(c1[0])] = a1
		res[int(c2[0])] = a2
	return res

## Największy parametr x z [0, top], przy którym pazur jeszcze nie wchodzi w rękojeść (krok 0,1 rad, potem połowienie przedziału).
func _grip_close(ctx: Array, angles: Callable, top: float) -> float:
	if top <= 0.0:
		return 0.0
	var x := 0.0
	while x < top:
		var nx := minf(x + 0.1, top)
		var ang: Vector2 = angles.call(nx)
		if not _grip_free(ctx, ang.x, ang.y):
			var hi := nx
			for _i in 7:
				var mid := (x + hi) * 0.5
				var am: Vector2 = angles.call(mid)
				if _grip_free(ctx, am.x, am.y): x = mid
				else: hi = mid
			return x
		x = nx
	return top

## Czy skóra pazura przy zgięciu członów (a1, a2) leży poza walcem rękojeści (promień z luzem, tylko w jej zasięgu wzdłuż osi).
func _grip_free(ctx: Array, a1: float, a2: float) -> bool:
	var c1: Array = ctx[0]
	var c2: Array = ctx[1]
	var t1 := Transform3D(Basis(c1[1] as Quaternion) * Basis(c1[5] as Vector3, a1), _sk.get_bone_rest(int(c1[0])).origin)
	var t2 := t1 * Transform3D(Basis(c2[1] as Quaternion) * Basis(c2[5] as Vector3, a2), _sk.get_bone_rest(int(c2[0])).origin)
	var o: Vector3 = ctx[3]
	var a: Vector3 = ctx[4]
	var r: float = ctx[5]
	for terms in ctx[2]:
		var p := Vector3.ZERO
		for term in terms:
			match int(term[0]):
				0: p += (term[1] as Vector3) * float(term[2])
				1: p += (t1 * (term[1] as Vector3)) * float(term[2])
				_: p += (t2 * (term[1] as Vector3)) * float(term[2])
		var q := p - o
		var t := q.dot(a)
		if t < float(ctx[6]) or t > float(ctx[7]): continue
		if (q - a * t).length() < r:
			return false
	return true

## Zgięcie pazurów po pozie (po `reset_bone_poses`, więc co klatkę od spoczynku). Cel z wag póz i klipów, pościg wykładniczy — odruch
## przy trafieniu szybciej niż powrót.
func _curl_claws(delta: float, w_walk: float, w_wind: float, w_att: float, w_sleep: float) -> void:
	if _claws.is_empty():
		return
	var goal := CLAW_REST + CLAW_WALK * w_walk
	goal = lerpf(goal, CLAW_SLEEP, w_sleep)
	goal = lerpf(goal, CLAW_SPREAD, _alert_w)
	goal = lerpf(goal, 0.0, 0.7 * _listen_w)                      # nasłuch Stalkera: palce prawie proste, rozchylone
	goal = lerpf(goal, CLAW_SPREAD, clampf(w_wind + w_att, 0.0, 1.0))
	var rate := 6.0
	if _grip_w > 0.01:
		goal = lerpf(goal, CLAW_CLIMB, _grip_w)                    # palce zagięte na krawędzi, której się trzyma (ST2.5)
		rate = 16.0
	if _act != null and _act.open:
		goal = CLAW_SPREAD                                         # wychodzi ze ściany (ST2.3): rozczapierzone, niczego nie trzymają
	if _smash_w > 0.01 and not _smash_ram:
		goal = lerpf(goal, SMASH_CLAW, _smash_w)                   # między ciosami pazury tkwią w deskach (ST2.6)
	if kind == "wolek" and not _dead and float(_w["charge"]) > 0.05:
		goal = lerpf(goal, 1.15, float(_w["charge"]))
		rate = 14.0
	if not _dead and _motion_weight > 0.01 and _motion_values.has("claw"):
		# Autorski kanał zgięcia palców w klipie (WOLEK_PLAN.md W4: pięści w smash, otwarcie przy wyrzucie).
		goal = lerpf(goal, float(_motion_values["claw"]), _motion_weight)
		rate = 18.0
	if _drag_w > 0.0 and not _dead:
		goal = lerpf(goal, DRAG_CLAW, _drag_w)                     # ciągnie ofiarę: pazury zaciśnięte, choćby krzyczał albo oberwał
		rate = 14.0
	if _dead:
		goal = CLAW_DEAD * smoothstep(0.15, 0.9, clampf(_dead_t / _death_dur(), 0.0, 1.0))
		rate = 3.0
	elif _clip == "hit":
		var u := _clip_t / clip_duration("hit")
		goal = lerpf(goal, CLAW_HIT, sin(PI * minf(u * 1.6, 1.0)))
		rate = 22.0
	_claw_k = lerpf(_claw_k, goal, 1.0 - exp(-rate * delta))
	var live := 0.0 if _dead else 1.0
	var grip := 0.0                                    # strona dłoni z rękojeścią: +1 lewa, −1 prawa (jak c[4])
	match String(_spec.get("grip", "")):
		"Left": grip = 1.0
		"Right": grip = -1.0
	var squeeze := clampf((_claw_k - CLAW_REST) / (CLAW_HIT - CLAW_REST), 0.0, 1.0) * CLAW_GRIP_HIT
	for c in _claws:
		var finger := float(c[2])
		var seg := float(c[3])
		var wave := sin(_t * (1.1 + 0.23 * finger) + finger * 1.9 + float(c[4]) * 0.8 + seg * 0.6)
		var thumb := bool(c[7])
		var ang := _claw_k * (float(THUMB_CURL[int(seg) - 1]) if thumb else 0.8 + 0.35 * (seg - 1.0)) + live * (0.04 if thumb else 0.07) * wave
		if _listen_w > 0.0:
			ang += live * _listen_w * LISTEN_TREMBLE * sin(_t * (21.0 + 2.9 * finger) + finger * 2.3 + float(c[4]) * 1.7 + seg * 0.9)
		if float(c[4]) == grip and float(c[8]) >= 0.0:
			ang = float(c[8]) + live * GRIP_WAVE * (wave - 1.0)        # dopasowany do rękojeści: bez zacisku i drgań w głąb (`_fit_grip`)
		elif float(c[4]) == grip:
			ang = float((THUMB_GRIP if thumb else CLAW_GRIP)[int(seg) - 1]) + squeeze + live * 0.02 * wave
		_sk.set_bone_pose_rotation(int(c[0]), (c[1] as Quaternion) * Quaternion(c[5] as Vector3, minf(ang, float(c[6]))))

static func has_model(k: String) -> bool:
	return SPEC.has(k) and ResourceLoader.exists(model_file(k))

static func model_file(k: String) -> String:
	return String((SPEC[k] as Dictionary).get("model", DIR + k + ".glb"))

## Rodzaj, który wyłania się z mroku (`setup` z `veiled`): ma własny shader, więc gra i rozgrzewka pod planszą pytają o to tutaj.
static func veiled_kind(k: String) -> bool:
	return k == "stalker" or (SPEC.get(k, {}) as Dictionary).has("veil")

## Model gracza w roli wroga albo zwłok: jeden plik modelu służy kilku rolom, więc dane skóry ma osobno na każdą (model_data.gd `file_of`).
static func data_role(k: String) -> String:
	return k if bool((SPEC.get(k, PROP_SPEC.get(k, {})) as Dictionary).get("human", false)) else ""

## Pamięci danych skóry, które `setup` liczy raz na model, a zwykle dostaje z pliku (model_data.gd). Nowa taka pamięć dochodzi tutaj.
func skin_caches() -> Dictionary:
	return {"soles": _sole_cache, "clips": _clip_cache, "wounds": _wound_cache, "blade": _blade_points, "weapon": _weapon_cache, "grip": _grip_cache,
		"eyes": _eyes_of, "glints": _glints_of, "muzzle": _muzzle_cache, "vein": VeinSkin._skin_cache}

## Dane skóry z pliku, zanim cokolwiek o nie zapyta (`mp` — plik modelu).
func _prime_skin(mp: String) -> void:
	var walk := walk_set if walk_set != "" else String(_spec.get("walk_clip", ""))
	ModelData.prime(mp, data_role(kind), _model, _sk, _spec, [walk] if walk != "" else [], skin_caches())

## Buduje model. veiled: ciało wyłania się z mroku z `mod.a` (Stalker, VEIL_FRAG) — bez tego `mod.a` nic nie zmienia.
func setup(k: String, veiled := false) -> bool:
	kind = k
	_spec = SPEC.get(k, PROP_SPEC.get(k, {}))
	if _spec.is_empty():
		return false
	Motion.library()                   # 1,7 MB tekstu: wczytywane dopiero przy pierwszym zamachu na mapie zatrzymywało grę na ok. 0,15 s
	fx_on = _spec.has("steps") or _spec.has("paws") or bool(_spec.get("breath_fx", false)) or bool(_spec.get("ceiling_grip", false))      # Skoczek: pył i krople spod stropu
	_heals = float((_spec.get("wounds", {}) as Dictionary).get("heal", 0.0)) > 0.0
	_pins = null
	_open_pins()
	var mp := model_path if model_path != "" else String(_spec.get("model", DIR + k + ".glb"))
	if not _scene_cache.has(mp):
		_scene_cache[mp] = load(mp) as PackedScene
	var ps: PackedScene = _scene_cache[mp]
	if ps == null:
		return false
	_tilt = Node3D.new()
	add_child(_tilt)
	_pivot = Node3D.new()
	_tilt.add_child(_pivot)
	_model = ps.instantiate() as Node3D
	_pivot.add_child(_model)
	var sks := _model.find_children("*", "Skeleton3D", true, false)
	var mis := _model.find_children("*", "MeshInstance3D", true, false)
	if bool(_spec.get("no_shadow", false)):
		for m in mis:
			(m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # cień 14-centymetrowej ćmy jest niewidoczny, a rój to dziesiątki siatek w każdym przebiegu cieni
	var deform := String(_spec.get("deform", ""))
	if mis.is_empty() or (sks.is_empty() and deform == ""):
		return false
	_sk = sks[0] if not sks.is_empty() else null
	_claw_bones.clear()
	if _sk != null:
		Char3D.pin_stray_roots(_sk)                      # kość bez rodzica (female_scav) idzie z tułowiem — Mimik-powalony w modelu gracza (M9)
		_add_springs()
		if not _is_non_mixamo():                         # „Claw_L” Żyły to szpon jej własnego szkieletu, nie palec dłoni
			_find_claws()
		_prime_skin(mp)
	_mesh = mis[0]
	_mesh.lod_bias = float(_spec.get("lod", 1.0))
	for mi in mis:
		_death_meshes.append(mi)
	var aps := _model.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		_ap = aps[0]
	# skala: rozmiar modelu w spoczynku → rozmiar sprite'a 2D (jak w wypieku)
	var bb := _mesh.get_aabb()
	var fit_name := String(_spec.get("fit_mesh", ""))
	if fit_name != "":
		# model gracza (Mimik) ma osobne siatki ekwipunku (plecak, kamizelka…) i `mis[0]` to nie ciało: skala dopasowana do plecaka powiększała postać ok. 3×.
		# W modelach Meshy-7.5 „body” to odsłonięta skóra głowy/szyi, a „outfit” tułów, kończyny i buty — łączymy obie siatki ciała (bez ekwipunku).
		var fit_names := [fit_name, "outfit"] if fit_name == "body" else [fit_name]
		var got := false
		for m in mis:
			if String(m.name) in fit_names:
				var mb := (m as MeshInstance3D).get_aabb()
				bb = bb.merge(mb) if got else mb
				got = true
	var fit: Array = _spec["fit"]
	var ext := bb.size.y
	if String(fit[0]) == "length":
		ext = maxf(bb.size.x, bb.size.z)
	elif String(fit[0]) == "width":
		ext = bb.size.x
	_model_h = bb.size.y
	_scale = float(fit[1]) * PX / maxf(ext, 0.001)
	if _spec.has("scale"):
		# model gracza (Mimik, zwłoki) w skali postaci gracza — Char3D nie skaluje GLB. Dopasowanie z uciętej w kostkach siatki „body”
		# (1,58 m na 22 px) dawało ×1,141: przebrany Mimik i zwłoki o 14% wyżsi od kolegi w tym samym stroju (ENEMY_POLISH_PLAN.md E2).
		# Jedna skala dla wszystkich strojów (ten sam człowiek MPFB), więc kombinezon z uciętym ciałem nie urośnie. `fit` zostaje nominalną
		# wysokością (prześwit `_fit_px`, clip_audit).
		_scale = float(_spec["scale"])
	if _spec.has("variants") and pack_no >= 0:
		_vary = LEAD_SCALE if leader else lerpf(VARY_SCALE.x, VARY_SCALE.y, _vary_pick(1))
		_scale *= _vary
		_phase = TAU * _vary_pick(2)
	elif _spec.get("gait_vary", false):
		_phase = TAU * _vary_pick(2)
	_pivot.scale = Vector3.ONE * _scale
	var yaw := deg_to_rad(float(_spec.get("yaw", 0.0)))
	_pivot.rotation.y = yaw
	var c := bb.get_center()
	var hc := Basis(Vector3.UP, yaw) * c
	if _spec.get("quad", false) or _spec.get("crawler", false):
		_pivot.position = Vector3(-hc.x * _scale, 0.0, -hc.z * _scale)
	var custom_rig := String(_spec.get("rig", ""))
	if deform == "" and custom_rig == "" and not _spec.get("quad", false):
		for n in ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head", "LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot",
				"LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm", "RightHand"]:
			var i := _sk.find_bone(PRE + n)
			if i < 0:
				return false
			_b[n] = i
		for side in ["Left", "Right"]:
			_leg_len[side] = [_rest_dist(side + "UpLeg", side + "Leg"), _rest_dist(side + "Leg", side + "Foot")]
			_arm_len[side] = [_rest_dist(side + "Arm", side + "ForeArm"), _rest_dist(side + "ForeArm", side + "Hand")]
			var shoulder := _sk.find_bone(PRE + side + "Shoulder")
			if shoulder >= 0: _b[side + "Shoulder"] = shoulder
		var hips_x := _sk.get_bone_global_rest(_b["Hips"]).origin.x
		_x0 = hips_x - 0.05
		if _spec.get("crawler", false):
			_x0 = c.x
		else:
			_cset = walk_set if walk_set != "" else String(_spec.get("walk_clip", ""))
			if _cset != "":
				_tree = CharClips.build(_sk, _skin_key(), false, _cset)
				if _tree != null:
					_sk.get_parent().add_child(_tree)
					_catt = bool(_spec.get("attack_clip", false)) and CharClips.has("attack", _cset) and CharClips.has("windup", _cset)
		_pivot.position.x = -_x0 * _scale
	if _spec.get("quad", false):
		for n in ["tripo__Spine_0", "tripo__Spine_1", "tripo__Spine_2", "tripo__Spine_3"]:
			var bi := _sk.find_bone(n)
			if bi >= 0:
				_spine.append(bi)
	_prepare_materials(veiled)
	if _spec.get("hears", false):
		_chin = _sk.find_bone("jaw")
		_blind = BlindMotion.new(self)
	if deform == "leech":
		if not LeechMotion.fits(_sk):
			return false
		_leech = LeechMotion.new(_sk)
	if _spec.get("quad", false):
		for pre in ["tripo__0_Left", "tripo__0_Right", "tripo__1_Left", "tripo__1_Right"]:
			var chain := []
			for segment in 5: chain.append(_sk.find_bone(pre + "_Limb_" + str(segment)))
			if not -1 in chain: _q_limbs[pre] = chain
		if k == "trzosek":
			_fix_quad_clips()
			_wolf = WolfMotion.new(self)
		_still = _still_bones()
	if custom_rig == "vein":
		_vein_rig = VeinMotion.new()
		if not _vein_rig.setup(_sk):
			return false
	_prepare_soles()
	if _spec.get("death_floor", false) or EnemyDefs.tall_mode(k) != "":
		_prepare_hull()                           # przy budowie modelu, jak podeszwy — nie przycina gry w chwili pierwszej śmierci ani pierwszego schylenia
	if deform == "" and custom_rig == "" and not _spec.get("quad", false) and (not _spec.get("phase", false) or _spec.has("duck")):
		_prepare_clip_sets()                      # dwunożni i pełzacze: dłonie, głowa i ciało przed ścianą (raz na rodzaj, z otoczki skóry)
		if _spec.has("duck"):
			_clip_sets = {"head": _clip_sets.get("head", [])}      # Stalker: sama głowa pod skałę; z zestawami dłoni liczyłby też `_arm_above_floor` (+0,25 ms)
	if _spec.has("death_blade"):
		_prepare_blade()
	if _spec.has("grip") and not _claws.is_empty():
		_fit_grip()
	if _spec.has("eye_bone"):
		_eye_bone = _sk.find_bone(String(_spec["eye_bone"]))
	elif _b.has("Head"):
		_eye_bone = int(_b["Head"])
	var to_sk := Basis(Vector3.UP, -yaw)
	_eye_fwd = to_sk * Vector3.RIGHT
	_eye_side = to_sk * Vector3.BACK
	if _human and _eye_bone >= 0:
		_human_eyes = human_eyes(_model, _sk, _eye_bone, mp)
		_glint_at = glint_points(_model, _human_eyes, _sk.get_bone_global_rest(_eye_bone).origin, mp)
	if _spec.get("eyes", false) and _eye_bone >= 0:
		var radius := float(_spec.get("eye_r", 0.012))
		var lamp := bool(_spec.get("eye_lamp", false))
		for sd in [-1.0, 1.0]:
			if _human:
				var gl := make_glint(sd)
				_model.add_child(gl)
				_eyes.append(gl)
				continue
			var mi := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = radius
			sph.height = radius * 2.0
			sph.radial_segments = 8
			sph.rings = 4
			mi.mesh = sph
			var em := StandardMaterial3D.new()
			if lamp:
				# żar oka jako emisja: jasność ustawia `pose` (jak `eye_glow` tekstury), widoczna bez światła
				em.albedo_color = Color.BLACK
				em.emission_enabled = true
				em.emission = _eye_color(Color(1.0, 0.5, 0.12))
				em.emission_energy_multiplier = float(_spec.get("eye_glow", 1.4))
			else:
				em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				em.albedo_color = Color(1.0, 0.8, 0.25)
			mi.material_override = em
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.set_meta("side", sd)
			_model.add_child(mi)
			_eyes.append(mi)
		if lamp or _spec.has("eye_light"):
			# zapowiedź ciosu oświetla pysk i grunt przed potworem — sygnał czytelny w nocy, gdy samo ciało ginie w ciemności
			_eye_light = make_eye_light(_spec.get("eye_light", {}), _eye_color(Color(1.0, 0.45, 0.15)))
			add_child(_eye_light)                     # pod węzłem bez skali: zasięg w metrach świata
		if _spec.has("hand_light"):
			_hand_light = OmniLight3D.new()
			_hand_light.omni_range = float((_spec["hand_light"] as Dictionary)["range"])
			_hand_light.omni_attenuation = 0.8
			_hand_light.light_volumetric_fog_energy = 0.0
			_hand_light.shadow_enabled = false
			_hand_light.visible = false
			add_child(_hand_light)
	_veiled = veiled
	if veiled:
		for node in _model.find_children("*", "MeshInstance3D", true, false):
			if not node in _eyes: _body_meshes.append(node)
	if _spec.has("back_lamp"):
		_back_bone = _sk.find_bone(String(_spec["back_lamp"]["bone"]))
		_back_chest = _sk.find_bone("Chest")
		if _back_bone >= 0 and _back_chest >= 0:
			_back_lamp = OmniLight3D.new()
			_back_lamp.light_color = Color(1.0, 0.6, 0.24)
			_back_lamp.omni_range = BACK_LAMP_RANGE
			_back_lamp.light_energy = BACK_LAMP_ENERGY
			_back_lamp.light_volumetric_fog_energy = BACK_LAMP_FOG
			_back_lamp.shadow_enabled = false
			add_child(_back_lamp)
			_back_glow = MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 0.025
			sph.height = 0.05
			sph.radial_segments = 8
			sph.rings = 4
			_back_glow.mesh = sph
			var gm := StandardMaterial3D.new()
			gm.albedo_color = Color.BLACK
			gm.emission_enabled = true
			gm.emission = Color(1.0, 0.6, 0.24)
			gm.emission_energy_multiplier = 2.5
			_back_glow.material_override = gm
			_back_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_back_glow)
	_build_carry()
	for m in 8:
		var shape := _mesh.find_blend_shape_by_name("break%d" % m) if m > 0 and _mesh.get_blend_shape_count() > 0 else -1
		if m > 0 and shape < 0:
			break
		_breaks.append(shape)
	if _breaks.size() < 8:
		_breaks.clear()
	if _spec.has("wounds"):                    # dane skóry raz na rodzaj przy budowie modelu (ok. 30 ms), a nie przy pierwszej kuli albo ugryzieniu
		_wound_data()
	if _pins != null:
		if _pins is VeinSkin:
			(_pins as VeinSkin).fit(_sk, _mesh, _scale)
		elif _pins is LeechSkin:
			(_pins as LeechSkin).fit(_sk, _mesh, _scale)
		elif _spec.get("quad", false):
			_muzzle_rest()                       # koniec pyska tylko dla krwi po ugryzieniu (`_gore_update`)
	return true

## Rany przypięte do kości według SPEC `wounds` (body_wounds.gd).
func _open_pins() -> void:
	if not bool((_spec.get("wounds", {}) as Dictionary).get("pinned", false)):
		return
	_pins = VeinSkin.new() if String(_spec.get("rig", "")) == "vein" else (LeechSkin.new() if kind == "leech" else BodyWounds.new())
	var cut: Dictionary = _spec["wounds"]
	_pins.run_max = float(cut.get("run_max", INF))
	if cut.has("max"):
		_pins.limit = int(cut["max"])
	if cut.has("deepen"):
		_pins.deepen = Vector2(cut["deepen"][0], cut["deepen"][1])

func _rest_dist(a: String, b: String) -> float:
	return _sk.get_bone_global_rest(_b[a]).origin.distance_to(_sk.get_bone_global_rest(_b[b]).origin)

func _prepare_materials(veiled: bool) -> void:
	if _spec.get("human", false):
		_prepare_human_materials()
		return
	var code := SHADER
	if not _is_non_mixamo():                             # Ćma, gniazdo i bossowie nie zanikają
		code = code.replace("//FADEFN", FADE_FN).replace("//FADEFRAG", FADE_FRAG).replace("//FADETONE", FADE_TONE)
	var deform_code := String(DEFORM.get(String(_spec.get("deform", "")), ""))
	if String(_spec.get("rig", "")) == "vein":           # przed pustymi podmianami niżej: puls i oczy zajmują wolne miejsca kodu
		code = code.replace("//WOUNDFN", VeinSkin.fn()).replace("//WOUNDFRAG", VeinSkin.WOUND_FRAG)
		code = code.replace("//VERTEX", VeinSkin.LIFE_FN).replace("//VARYROUGH", VeinSkin.LIFE_FRAG)
	if kind == "leech":
		code = code.replace("//WOUNDFN", LeechSkin.fn()).replace("//WOUNDFRAG", LeechSkin.WOUND_FRAG)
		code = code.replace("//VERTEX", LeechSkin.WATER_FN).replace("//VARYROUGH", LeechSkin.WATER_FRAG)
	code = code.replace("//VERTEX", SOFT_RIG + deform_code if not deform_code.is_empty() else "")
	if kind == "leech":
		code = code.replace(FLARE_EDGE, LEECH_FLARE_EDGE)
	if kind == "cma":
		code = code.replace("//LAMPFRAG", MOTH_LIGHT).replace("//WINGLIGHT", MOTH_WING_LIGHT).replace("//VARYFRAG", MOTH_TONE)
	if kind == "nest":
		code = code.replace("//REST", "vb = vec3(VERTEX.x, -VERTEX.z, VERTEX.y) * vec3(1.0 + 0.04 * pulse, 1.0 + 0.04 * pulse, 1.0 + 0.06 * pulse) / H;")
		code = code.replace("//VARYROUGH", NEST_LIFE)
	if bool((_spec.get("wounds", {}) as Dictionary).get("plates", false)):
		_mole = MoleSkin.new()
		code = code.replace("//WOUNDFN", MoleSkin.FN + "//WOUNDFN").replace("//WOUNDFRAG", MoleSkin.FRAG + "\t//WOUNDFRAG").replace("//VARYROUGH", MoleSkin.ROUGH) \
			.replace("mix(sheen, 0.04, raw)", "max(mix(sheen, 0.04, raw), 0.075 * v_flesh)")
	if _spec.has("maw_at"):                    # głowa Żercy kołysze się nad ofiarą: brzeg krwi z UV trzyma się skóry, w osiach świata po niej pełzał
		code = code.replace("0.18 * sin(wp.x * 140.0 + wp.y * 97.0) * sin(wp.z * 121.0 - wp.y * 63.0)", "0.24 * sin(UV.x * 310.0 + UV.y * 170.0) * sin(UV.y * 260.0 - UV.x * 140.0)")
	if _spec.has("claw_gore"):
		code = code.replace("//WOUNDFN", CLAW_FN + "//WOUNDFN").replace("//WOUNDFRAG", CLAW_FRAG + "\t//WOUNDFRAG")
	code = code.replace("//FRAG", String(DEFORM_FRAG.get(String(_spec.get("deform", "")), "")))
	if _spec.get("back_faces", false):
		code = code.replace(BACK_FLIP, "")
	var wound_fn := WOUND_FN if _spec.has("wounds") else ""
	var wound_frag := WOUND_FRAG if _spec.has("wounds") else ""
	if bool((_spec.get("wounds", {}) as Dictionary).get("pinned", false)):
		var pinned := BodyWounds.code(_spec["wounds"])
		wound_fn = String(pinned[0])
		wound_frag = String(pinned[1])
		if bool((_spec["wounds"] as Dictionary).get("cloth", false)):      # kula na piersi (ORM.B jak ozdoby, gładka): lustrzana jak w źródle, choć B jest tu maską wody
			code = code.replace("METALLIC = o.b * metallic_factor;", "METALLIC = 0.94 * smoothstep(0.05, 0.08, o.b) * (1.0 - smoothstep(0.11, 0.14, o.b)) * (1.0 - smoothstep(0.30, 0.38, o.g));")
		if _mole != null:                      # kamienna ściana całej sąsiadki (`raw_side`) nie krwawi
			wound_frag = wound_frag.replace("float k = pin_out[i].w;", "float k = pin_out[i].w * (raw_amt > 0.0 ? raw / raw_amt : 1.0);")
	if _spec.has("chain_uv"):                  # rana to kula w świecie, więc bez maski malowała krew także na ogniwach leżących w jej zasięgu
		var tile: Rect2 = _spec["chain_uv"]
		wound_frag = wound_frag.replace("if (pin_n > 0) {", "if (pin_n > 0 && (UV.x < %.6f || UV.x > %.6f || UV.y < %.6f || UV.y > %.6f)) {"
			% [tile.position.x, tile.end.x, tile.position.y, tile.end.y])
	var weapon := int((_spec.get("death_blade", {}) as Dictionary).get("surface", -1))      # stal nie krwawi: broń dostaje shader bez ran (raport Rzeznik-AAA V3)
	if _spec.get("phase", false):
		code = code.replace("//PHASEFN", PHASE_FN).replace("//PHASEFRAG", PHASE_FRAG)
	if veiled:
		code = code.replace("//VEILFN", VEIL_FN).replace("//VEILFRAG", VEIL_FRAG).replace("//VEILLIGHT", VEIL_LIGHT)
	if veiled or _spec.get("phase", false):
		code = code.replace("//SKINFN", SKIN_NOISE)
	if _spec.has("wet"):
		code = code.replace("//WETFN", WET_FN).replace("//WETFRAG", WET_FRAG).replace("//WETLIGHT", WET_LIGHT)
	if _spec.has("variants"):
		code = code.replace("//VARYFN", VARY_FN).replace("//VARYFRAG", VARY_FRAG).replace("//VARYROUGH", VARY_ROUGH)
	var shaders: Dictionary = {}
	for i in _mesh.mesh.get_surface_count():
		var src := _mesh.mesh.surface_get_material(i)
		var cull := BaseMaterial3D.CULL_BACK
		if src is StandardMaterial3D: cull = (src as StandardMaterial3D).cull_mode
		if _spec.get("two_sided", false): cull = BaseMaterial3D.CULL_DISABLED      # gniazdo: po rozerwaniu widać wnętrze
		var bleeds := i != weapon
		var key := [cull, bleeds]
		if not shaders.has(key):
			var modes: Array[String] = []
			if cull == BaseMaterial3D.CULL_DISABLED: modes.append("cull_disabled")
			elif cull == BaseMaterial3D.CULL_FRONT: modes.append("cull_front")
			var full := code.replace("//RENDER", "render_mode " + ", ".join(modes) + ";" if not modes.is_empty() else "")
			full = full.replace("//WOUNDFN", wound_fn if bleeds else "").replace("//WOUNDFRAG", wound_frag if bleeds else "")
			shaders[key] = PipeWarm.shader(full)
		var sm := ShaderMaterial.new()
		sm.shader = shaders[key]
		# Maska HSV jest bezpieczna tylko dla palet z odrębnym kolorem oczu;
		# pomarańczowa skóra Rzeźnika nie może świecić jak jego oczy.
		sm.set_shader_parameter("eye_glow", float(_spec.get("eye_glow", 1.4)))
		if _spec.has("sil"):
			sm.set_shader_parameter("sil", float(_spec["sil"]))
		if veiled:
			sm.set_shader_parameter("veil_rim", float(_spec.get("rim", 0.0)))
		if _spec.has("wet"):
			var w: Array = _spec["wet"]
			sm.set_shader_parameter("wet", float(w[0]))
			sm.set_shader_parameter("wet_rough", float(w[1]))
			sm.set_shader_parameter("wet_bump", float(w[2]))
			sm.set_shader_parameter("wet_blur", float(w[3]))
		if _spec.has("variants"):
			_vary_material(sm)
		if kind == "cma" and pack_no >= 0:
			sm.set_shader_parameter("tone", MOTH_TONES[pack_no % MOTH_TONES.size()])
		if bool((_spec.get("wounds", {}) as Dictionary).get("goo", false)):
			# Stalker (ST1.1, D1 a): zamiast krwi czarna, gęsta maź — siniak tylko przyciemnia skórę, rdzeń i strużka prawie czarne
			sm.set_shader_parameter("wound_bruise", GOO_BRUISE)
			sm.set_shader_parameter("wound_run", GOO_RUN)
			sm.set_shader_parameter("wound_core", GOO_CORE)
		if src is StandardMaterial3D:
			var s := src as StandardMaterial3D
			sm.set_shader_parameter("albedo_tex", s.albedo_texture)
			sm.set_shader_parameter("metallic_factor", 0.0 if _spec.has("wet") else s.metallic)      # mokry model ma w ORM.B maskę wody
			sm.set_shader_parameter("normal_strength", s.normal_scale)
			if s.normal_texture != null:
				sm.set_shader_parameter("normal_tex", s.normal_texture)
				sm.set_shader_parameter("has_normal", true)
			var orm: Texture2D = s.roughness_texture if s.roughness_texture != null else s.ao_texture
			if orm != null:
				sm.set_shader_parameter("orm_tex", orm)
				sm.set_shader_parameter("has_orm", true)
				sm.set_shader_parameter("ao_strength", float(_spec.get("ao_strength", 1.0)))
				sm.set_shader_parameter("ao_light", float(_spec.get("ao_light", AO_LIGHT)))
			if _spec.has("sheen"):
				sm.set_shader_parameter("sheen", float(_spec["sheen"]))
		if _spec.has("back_lamp"):
			sm.set_shader_parameter("sil_tint", _spec["back_lamp"]["tint"])
		if _pins != null:
			sm.set_shader_parameter("pin_lift", float((_spec["wounds"] as Dictionary).get("lift", 1.0)))
		_mesh.set_surface_override_material(i, sm)
		if kind == "leech":
			for m in _death_meshes:                    # ogon to osobna siatka w tej samej skórze
				(m as MeshInstance3D).set_surface_override_material(0, sm)
				(m as MeshInstance3D).set_instance_shader_parameter("tail", 0.0 if m == _mesh else 1.0)
		_mats.append(sm)
		if bleeds:
			_wound_mats.append(sm)
		if src != null and String(src.resource_name).begins_with("Plate"):
			_plate_mats[int(String(src.resource_name).substr(5))] = sm      # skorupa Łupacza: Plate0 kark, Plate1 środek, Plate2 zad (rig_lupacz.py)

## Zwłoki znikają w miejscu (FADE_FRAG); 0 — widać je w całości.
func _fade_corpse(k: float) -> void:
	if k == _gone:
		return
	_gone = k
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("gone", k)

## Model gracza (SPEC `human`): każda powierzchnia każdej siatki (strój, skóra, oczy MPFB, plecak, karty brwi i rzęs) dostaje materiał palety
## postaci gracza z sygnałami wroga (HUMAN_UNIFORMS) i trafia do `_mats` — błysk, `mod` i `flare` działają na całej postaci, nie tylko na
## pierwszej siatce (do 1.7.856 materiał wroga miał tylko plecak, reszta zostawała z surowym StandardMaterial3D z GLB).
func _prepare_human_materials() -> void:
	if _human_shaders.is_empty():
		var cut: Dictionary = SPEC["mimik"]["wounds"]
		var pin := BodyWounds.code(cut)
		var fn := HUMAN_UNIFORMS + FADE_FN + String(pin[0]).replace("pin_lift = 1.0", "pin_lift = %.2f" % float(cut["lift"]))
		# na mundurze krew wsiąka: plama ciemna także w mocnym snopie, a jasny brzeg ciała ma tylko skóra
		var soak := String(pin[1]).replace("lip * 0.55", "lip * (is_cloth ? 0.10 : 0.55)").replace("ALBEDO * vec3(0.60, 0.10, 0.08)", "ALBEDO * (is_cloth ? vec3(0.26, 0.035, 0.03) : vec3(0.60, 0.10, 0.08))")
		# torba na maskę należy do siatki stroju, ale krwi na niej nie ma, tak jak na reszcie sprzętu
		soak = "\n\tvec3 bag_at = pin_bag_on ? abs((pin_bag * (INV_VIEW_MATRIX * vec4(VERTEX, 1.0))).xyz) : vec3(2.0);" + soak.replace("if (pin_n > 0) {", "if (pin_n > 0 && max(bag_at.x, max(bag_at.y, bag_at.z)) > 1.0) {")
		var frag := HUMAN_FRAG + "\n\tfloat gore_k = 0.0;" + soak + "\twet = max(wet, gore_k * 0.7);" + FADE_TONE
		_human_shaders = Char3D.palette_shaders(Char3D.PALETTE_SHADER.replace("varying float wy;", fn).replace("\tALBEDO = c;", frag).replace("void fragment() {", "void fragment() {" + FADE_FRAG))
	_human = true
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var sm := Char3D.palette_material(mi.mesh.surface_get_material(i), _human_shaders, mi.name)
			if sm != null:
				mi.set_surface_override_material(i, sm)
				_mats.append(sm)
				if String(mi.name) in HUMAN_SKIN:
					_wound_mats.append(sm)

# ---------------------------------------------------------------- narzędzia kostne (jak w char3d.gd)

func _gp(i: int) -> Transform3D:
	return _sk.get_bone_global_pose(i)

func _set_global_basis(i: int, gb: Basis) -> void:
	var p := _sk.get_bone_parent(i)
	var pb := _gp(p).basis if p >= 0 else Basis.IDENTITY
	_sk.set_bone_pose_rotation(i, (pb.inverse() * gb).orthonormalized().get_rotation_quaternion())

func _move_global(i: int, delta: Vector3) -> void:
	var p := _sk.get_bone_parent(i)
	var pb := _gp(p).basis if p >= 0 else Basis.IDENTITY
	_sk.set_bone_pose_position(i, _sk.get_bone_rest(i).origin + pb.inverse() * delta)

## Jak _move_global, ale od bieżącej pozy (po klipie), nie od spoczynku.
func _shift_global(i: int, delta: Vector3) -> void:
	var p := _sk.get_bone_parent(i)
	var pb := _gp(p).basis if p >= 0 else Basis.IDENTITY
	_sk.set_bone_pose_position(i, _sk.get_bone_pose_position(i) + pb.inverse() * delta)

func _rot_world(i: int, axis: Vector3, ang: float) -> void:
	_set_global_basis(i, Basis(axis, ang) * _gp(i).basis)

func _point_bone(i: int, child: int, target: Vector3) -> void:
	var g := _gp(i)
	var from := (_gp(child).origin - g.origin).normalized()
	var to := (target - g.origin).normalized()
	if from.dot(to) > 0.99999:
		return
	_set_global_basis(i, Basis(Quaternion(from, to)) * g.basis)

func _two_bone(a: int, m: int, e: int, la: float, lb: float, target: Vector3, pole: Vector3) -> void:
	var s := _gp(a).origin
	var d := target - s
	var dist := clampf(d.length(), absf(la - lb) + 0.001, (la + lb) * 0.999)
	var dn := d.normalized()
	var x := (la * la - lb * lb + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(la * la - x * x, 0.0))
	# Podczas rozkładania rąk Wołka cel przecinał oś bieguna. Prowadź łokieć w dół,
	# zanim przedramię zrówna się z kierunkiem pomocniczym.
	if _dead and not _death_charge and kind == "wolek" and (a == _b["LeftArm"] or a == _b["RightArm"]):
		pole = pole.lerp(Vector3(-0.88, -0.65, signf(pole.z) * 0.16), smoothstep(0.0, 0.27, _dead_t))
	var pv := pole - dn * pole.dot(dn)
	pv = pv.normalized() if pv.length() > 0.0001 else Vector3.UP
	var mid := s + dn * x + pv * h
	_point_bone(a, m, mid)
	_point_bone(m, e, s + dn * dist)

# ---------------------------------------------------------------- klatka

## anim: nazwa animacji sprite'a 2D (sleep / idle / walk / run / windup, bossowie: dormant / open / spit / peek / strike / grab / dive / ...).
## flip: sprite odbity (patrzy w lewo). mod: modulate sprite'a. fr: numer klatki + postęp w klatce, nfr: liczba klatek animacji, loop: czy pętla
## (modele statyczne dostają pozę z numeru klatki, żeby animacja szła w tempie gry — np. trafienie Pijawki na klatce 2).
func pose(delta: float, anim: String, flip: bool, mod: Color, fr := 0.0, nfr := 1, loop := true, air_vy := 0.0, sp := 0, alert := false, horizontal_speed := NAN, step_px := NAN) -> void:
	_ground_cache.clear()
	_ceil_cache.clear()
	_wall_cache.clear()
	_t += delta
	_pose_dt = delta
	_edge_n += 1
	_edge_dx = 0.0 if is_nan(_edge_x) else absf(global_position.x - _edge_x)
	_edge_x = global_position.x
	_lj_t += delta
	if is_finite(step_px):
		_still_view = 0.0 if step_px > 0.0005 else _still_view + delta
	if _blind != null and anim == "walk" and flip != _last_flip and is_finite(step_px) and step_px < 0.3:
		_still_view = maxf(_still_view, STILL_IDLE)      # odwraca się, gdy tylko stanie: zwrot w miejscu, nie obrót marszu, w którym obie stopy jechały po ziemi
	if (anim == "walk" or anim == "run") and _is_biped() and is_finite(step_px) and _still_view >= STILL_IDLE and not _dead:
		anim = "idle"                          # ciało stoi, a sprite czeka jeszcze MOVE_HOLD: faza kroku stała, noga wisiała w powietrzu (E1)
	if _spec.has("wake"):
		if anim == "sleep" or _dead:
			_wake_t = INF
			_wake_start = false
		elif _prev_anim == "sleep":
			_wake_t = 0.0                          # zegar idzie także poza kadrem: model wchodzący w kadr wstaje dalej, nie od nowa
			_wake_start = true
		elif _wake_t < INF:
			_wake_t += delta * (1.0 if anim == "idle" else WAKE_RUSH)
	if _spring_floor != null and is_inside_tree():
		_spring_floor.global_transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0.0, 0.01, 0.0))
	if _life == null:
		# bez ziarna z view3d (narzędzia, testy): rodzaj + kolejny numer egzemplarza — różne fazy, ale ten sam wynik w każdym przebiegu
		_life_count += 1
		_life = IdleLife.new(life_seed if life_seed >= 0 else (hash(kind) ^ (_life_count * 7919)) & 0x7fffffff, _spec.get("idle", {}))
	if _spec.has("track"):
		_look_step(delta, anim)
	if _spec.has("gaze"):
		_gaze_step(delta)
	if _spec.has("wounds"):
		_life.rate = 1.0 + float(((_spec["wounds"] as Dictionary).get("breath", [0.0, 0.0]) as Array)[1]) * low_hp      # zadyszka (V1)
	_life.step(delta, anim == "sleep", not _dead and not alert and anim != "windup" and _clip == "" and _hr_x == Vector4.ZERO and _sp == 0 and not _airborne and _sniff_w == 0.0,
			_look_w > 0.5)
	if kind == "slepiec":
		var listening := alert and not _dead and anim in ["idle", "walk"] and _clip == "" and _blind == null
		_alert_w = move_toward(_alert_w, 1.0 if listening else 0.0, delta * (14.0 if listening else 7.0))
	elif kind == "stalker":
		# na kolanach (COWER, ST3.5) Stalker nie nasłuchuje, tylko się zasłania: poza nasłuchu gaśnie w 0,1 s; węsząc ma własny ruch głowy
		var cowering := _st_now == STALKER_COWER
		var idle_on := not _dead and anim == "idle" and _clip == "" and not _airborne and not cowering
		var sniff := 1.0 if _st_now == STALKER_SNIFF else (SNIFF_SEARCH if _st_now == STALKER_SEARCH else 0.0)
		var still := idle_on and sniff == 0.0
		_listen_w = move_toward(_listen_w, 1.0 if still else 0.0, delta / (0.6 if still else (0.1 if cowering else 0.2)))
		_scent_w = move_toward(_scent_w, 1.0 if still and _st_now == STALKER_LISTEN else 0.0, delta / SNIFF_IN)
		_sniff_t = _sniff_t + delta if _sniff_w > 0.0 else 0.0
		_sniff_w = move_toward(_sniff_w, sniff if idle_on else 0.0, delta / SNIFF_IN)
	if _blind != null:
		_blind.step(delta, anim, _dead)
	_heed_step(delta, anim == "sleep" or anim == "idle")
	if _spec.has("ears"):
		_hark_step(delta, anim)
	if _spec.get("eye_shine", false) or _spec.has("carry"):
		_disguise_w = move_toward(_disguise_w, 1.0 if _disguised and not _dead else 0.0, delta / 0.25)
		_lit_w = move_toward(_lit_w, _lit_target, delta / (0.3 if _lit_target > _lit_w else 0.6))
		_beam_t = _beam_t + delta if _lit_w > 0.0 else 0.0
	if _spec.get("morph", false):
		if _since_reveal < 0.0 and _gear_dropped:
			_morph_reset()                         # restart misji bez śmierci: znów udaje
		_morph_w = morph_weight(_since_reveal)
		var chase: bool = _since_reveal > 0.6 and not _dead and not _disguised and anim in ["run", "walk", "windup"]
		_run_glow = move_toward(_run_glow, (HOLD_GLOW if _since_reveal < LOPE_GLOW_S else RUN_GLOW) if chase else 0.0, delta / 0.4)
	var dragging := _drag_to != 0.0 and not _dead
	if dragging:
		flip = _drag_to < 0.0                  # przodem do ofiary, którą ciągnie za sobą — idzie tyłem
		if _veiled and _veil <= 0.0:
			_face = _drag_dir                      # wyłania się już przodem do niej
			_drag_lock = true
		elif absf(_face - _drag_dir) < 1.0:
			_drag_lock = true
	else:
		_drag_lock = false
		if _dead and _let_go != 0.0:
			flip = _let_go < 0.0                   # zginął z ofiarą w łapach: pada w tył od niej, a nie odwraca się i siada na niej
	_drag_w = move_toward(_drag_w, 1.0 if _drag_lock else 0.0, delta / (DRAG_GRAB_T if _yank_t < 0.0 and _veil < 1.0 else DRAG_REACH_T))
	_feast_pose(delta, anim)
	var turned := flip != _last_flip
	var turn_from: Dictionary = _foot_locks.duplicate() if turned else {}     # podpory sprzed zwrotu (`_turn_update`)
	if turned:
		for side in _steps:
			if _foot_world.has(side):
				turn_from[side] = _foot_world[side]                       # stopa w kroku też jest podporą zwrotu (E1)
	var jumped := global_position.distance_to(_last_position) > 0.8
	# dwunożny trzyma kotwice przy zmianie animacji (E1: krok `_foot_step`), pozostali — jak dotąd
	if turned or jumped or (anim != _prev_anim and not _is_biped()):
		_foot_locks.clear()
		_q_anchor.clear()
	if turned or jumped:
		_steps.clear()
		_foot_ease.clear()
	_last_flip = flip
	if not _dead:
		var dxw := global_position.x - _last_position.x
		if absf(dxw) > 0.0005:
			_move_sign = signf(dxw) * (1.0 if _face >= 0.0 else -1.0)
		_fwd_speed = (absf(horizontal_speed) if is_finite(horizontal_speed) else 0.0) * _move_sign
	if _spec.get("burrow_clips", false) and not _dead:
		_burrow_step(global_position - _last_position, turned and sp == 0, delta)
	_last_position = global_position
	if not _is_non_mixamo():
		# Mimik udaje gracza, więc odwraca się jak postać gracza (char3d.gd): obrót przodem do kamery w TURN_TIME, tułów zwrócony ku kamerze
		# w obie strony (_apply_biped). Odbicie lustrem w jednej klatce zdradzało go na tle graczy, którzy od 1.7.216 się obracają.
		if not (_clip == "attack" and _clip_t < clip_duration("attack") * 0.25) or sp != 0 and sp == int(_spec.get("hold_sp", -1)):      # w chwycie klip stoi (`HOLD_AT`), a ofiara mogła zmienić stronę
			var tt := float(_spec.get("turn_time", TURN_TIME))
			if anim == "windup" and _spec.get("quad", false):
				tt = clampf(_motion_remaining, 0.04, TURN_TIME) if is_finite(_motion_remaining) else TURN_TIME     # pysk musi zdążyć za ofiarą, zanim zamkną się zęby
			elif _blind != null and anim in ["windup", "run"]:
				tt = TURN_TIME                         # w walce nie szuka już uchem: cios ma iść tam, gdzie patrzy (enemy_blind.gd AIM_LOCK)
			elif _blind != null and _blind.mind == BlindMotion.Mind.COIL:
				tt = BlindMotion.COIL_TURN             # zdąży stanąć przodem, zanim ruszy
			elif _spec.has("hold_sp") and anim == "windup" and _hold_to.is_finite():
				# wstał tyłem do ofiary: przodem do niej, zanim padną obrażenia
				tt = 2.0 / _hold_pace(absf((-1.0 if flip else 1.0) - _face), _motion_remaining - HOLD_TURNED, delta, 2.0 / TURN_TIME, HOLD_TURN_MAX)
			if _dead and _let_go != 0.0:
				tt = LET_GO_TURN
			var goal := -1.0 if flip else 1.0
			_face_goal = goal
			_face = move_toward(_face, goal, delta * 2.0 / tt) if _t > delta else goal
			if _burrow_clip == "" and _spec.get("burrow_clips", false):
				_face = goal                           # wychodzi spod ziemi (chwyt, wynurzenie): od razu przodem, nie w obrocie z kierunku sprzed zanurzenia
			if _drag_lock:
				_face = _drag_dir if absf(_face - _drag_dir) < 0.3 or absf(_drag_dir) < 0.999 else _face      # obrót pary: patrzy na ofiarę w każdej jego chwili
			if (tt > TURN_TIME or _blind != null) and _t > delta:
				var ahead: Array = _spec.get("turn_ahead", [TURN_HEAD, TURN_CHEST])
				_face_head = move_toward(_face_head, goal, delta * 2.0 / (tt * float(ahead[0])))
				_face_chest = move_toward(_face_chest, goal, delta * 2.0 / (tt * float(ahead[1])))
			else:
				_face_head = _face
				_face_chest = _face
		var cam_was := _cam_c
		_cam_c = sin(PI * 0.5 * _face)
		_drag_way = (absf(global_position.z - _drag_z) / PX + PI * 0.5 * absf(_cam_c - cam_was) * DRAG_FOOT_R) if _drag_lock else 0.0
		_drag_z = global_position.z
		scale.x = 1.0
		rotation.y = -PI * 0.5 + PI * 0.5 * _cam_c - atan(_lane_b)
		_turn_update(delta, anim, turned, turn_from, horizontal_speed, flip)
	else:
		if _leech != null:
			_leech.face(flip)                              # obraca się sama wokół pionu, przodem do kamery
		# gniazdo nie ma przodu i ma materiał dwustronny: w odbiciu lustrzanym silnik brał przód za tył, więc trzy z czterech gniazd na 1.3 były
		# oświetlone od środka, a ich pory nie świeciły
		scale.x = -1.0 if flip and not _spec.has("rig") and _leech == null and kind != "nest" and kind != "cma" else 1.0      # Ćma obraca się w stronę lotu (`_moth_aim`)
	_sp = sp
	if _spec.get("crash", false):
		_crash_step(delta)
	if _spec.has("lunge_pose") and anim == "windup" and _prev_anim == "run":
		# zamach z biegu: tułów i ręce cofają się od razu (w pochyleniu szarży czaszka i pazury wchodziły w gracza), stopy idą swoją drogą (`_rushing`)
		_start_blend(RUSH_IN)
		_xf_from.erase("fR")
		_xf_from.erase("fL")
	_heft_step(delta, horizontal_speed)
	# do góry nogami śpią tylko wiszący pod stropem (`EnemyDefs` `hang`: Skoczek) i Ćma; Żerca (`wake_near`) śpi przy ziemi na
	# podparciu IK — do 1.7.854 każdy pełzacz w `sleep` odwracał się w powietrzu (ENEMY_POLISH_PLAN.md E1)
	var hangs: bool = bool(_spec.get("crawler", false)) and bool((EnemyDefs.DEFS.get(kind, {}) as Dictionary).get("hang", false))
	var hang: bool = (anim == "sleep" or (_climb_on and hangs)) and not _dead and (hangs or String(_spec.get("deform", "")) == "cma")
	_inv_w = move_toward(_inv_w, 1.0 if hang else 0.0, INF if moth_snap or (kind == "cma" and _t <= delta) else delta / 0.30)
	var released := hangs and _hang_seen and not hang and not _dead
	_hang_seen = hang
	if released:
		_drop_fall = true
	elif hang or _dead:
		_drop_fall = false
	if _spec.get("ceiling_grip", false):
		_hang_step(delta, hang)
	var was_airborne := _airborne
	var previous_vy := _air_vy
	_air_vy = air_vy
	_airborne = (_grounded_hint == 0 if _grounded_hint >= 0 else absf(air_vy) > 55.0) and not _is_non_mixamo() and not _dead and not hang
	_hand_t += delta
	if _act == null:
		_grip_w = move_toward(_grip_w, 0.0, delta * 8.0)
	if was_airborne and not _airborne and previous_vy > 55.0 and not _dead:
		_landing_t = 0.0
		_landing_strength = clampf(previous_vy / 380.0, 0.2, 1.0)
		_drop_fall = false
		if (_spec.get("steps", {}) as Dictionary).has("land"):
			_push_fx({"ev": "claws_land", "k": _landing_strength})      # Skoczek (S1): chrzęst pazurów — view3d.gd `_enemy_fx`
	else:
		_landing_t += delta
		if _drop_fall and not _airborne and _landing_t > 0.3 and _air_w <= 0.0:
			_drop_fall = false                   # spadł bez lotu (niski strop): nie trzyma pozy lotu do następnego skoku
	_air_w = move_toward(_air_w, 1.0 if _airborne else 0.0, delta * 12.0)
	if _wolf != null:
		_wolf.step(delta, anim == "walk" or anim == "run", _airborne, previous_vy)
	if _dead:
		_dead_t += delta
		if _skipped and not skip_skeleton and not _death_rest and not finished and float((_spec.get("death", {}) as Dictionary).get("back", 0.0)) > 0.0:
			_lie_from = _dead_t                  # Rzeźnik wraca w kadr, zanim zastygł: układa się i leży od nowa, bez zanikania zaczętego poza kadrem
			var fell := _left_t >= _settle_t() or _ragdoll != null and _ragdoll.edge and _left_t >= _land_t      # już leżał tam, gdzie zostawiła go fizyka, albo spadał z krawędzi (w locie z kładki `edge` jest zawsze)
			if not fell and _ragdoll != null and _dead_t - _left_t > RAG_GONE and _dead_t > _settle_t() and rag_space != null and rag_space.has_room():
				_ragdoll = null                  # fizyka stanęła w połowie upadku, a klip już leży: zaczyna z jego pozy, jak u zabitego poza kadrem
				_rag_wait = true
			_fade_corpse(0.0)
		var total: float = _lie_t() + corpse_hold + float(_spec.get("sink_dur", CORPSE_SINK))
		if not _is_non_mixamo() and _dead_t > total - CORPSE_SINK:
			_fade_corpse(smoothstep(total - CORPSE_SINK, total, _dead_t))
		if _dead_t >= total:
			finished = true
		if _death_rest:
			return
	if _clip != "":
		if _clip == "attack" and _contact_frame:
			_contact_frame = false
		elif _clip == "attack" and sp != 0 and sp == int(_spec.get("hold_sp", -1)) and _clip_t >= HOLD_AT:
			pass                                   # chwyt Mimika (MIMIC_PLAN.md M6): poza zastyga tuż po kontakcie, póki serwer trzyma ofiarę
		else:
			_clip_t += delta
		if _clip_t >= clip_duration(_clip):
			_clip = ""
	if _spec.has("hold_sp"):
		_hold_step(delta, anim)
	_hit_step(delta)
	var eye_base := float(_spec.get("eye_glow", 1.4))
	var eye := eye_base
	# zapowiedź ciosu: oczy rozżarzają się i pulsują (zamiast czerwienienia całego modelu); po ciosie gasną do zwykłej jasności
	var hot := (anim == "windup" or alert) and not _dead
	_eye_w = move_toward(_eye_w, 1.0 if hot else 0.0, delta * (9.0 if hot else 4.0))
	eye += _eye_w * ((4.2 + 1.4 * sin(_t * 24.0)) if anim == "windup" else 3.0) * (eye_base / 1.4)        # zapowiedź ciosu pulsuje; reakcja „zauważył" (alert) żarzy się równo i słabiej
	if _dead:
		eye = eye_base * (1.0 - smoothstep(0.0, 0.35, _dead_t))        # oczy gasną po śmierci
	if _veiled:
		var wait: bool = _spec.has("veil") and _veil <= 0.0 and sp == 1 and _drag_to == 0.0 and not _dead and _veil_wait < VEIL_WAIT
		_veil_wait += delta if wait else 0.0
		_veil_step(delta, 0.0 if wait else mod.a)
	if not skip_skeleton:
		var sil := HUMAN_SIL * (1.0 if _dressed and not _disguised else 1.0 - _disguise_w) if _human and _spec.get("morph", false) else -1.0      # zwłoki (bez przebrania) — bez sylwetki
		if _spec.has("sil"):
			sil = float(_spec["sil"]) * (1.0 - smoothstep(0.0, 0.35, _dead_t) if _dead else 1.0)
		if _back_lamp != null:
			sil = _back_sil()
		for m in _mats:
			var sm := m as ShaderMaterial
			sm.set_shader_parameter("mod", Vector4(mod.r, mod.g, mod.b, mod.a) * _mod_k)
			sm.set_shader_parameter("eye_glow", eye)
			if sil >= 0.0:
				sm.set_shader_parameter("sil", sil)
	if _spec.get("eye_shine", false) and _eye_light != null:
		_shine_lamp(delta, anim)
	if _spec.get("eye_lamp", false):
		# kulki oczu mogą świecić, gdy maska żaru w shaderze jest wyłączona (`eye_glow` 0: Rzeźnik — maska ciepłych pikseli zapalała czerwoną skórę)
		var lamp_base := float(_spec.get("lamp_glow", eye_base))
		var lamp := lamp_base + _eye_w * ((4.2 + 1.4 * sin(_t * 24.0)) if anim == "windup" else 3.0) * (lamp_base / 1.4)
		var sleep_eyes := float((_spec.get("wake", {}) as Dictionary).get("eyes", 1.0))
		if sleep_eyes < 1.0:
			# E3: we śnie oczy przygaszone (powieki), przy przebudzeniu zapalają się pierwsze — przed głową i wstawaniem
			_eye_open = move_toward(_eye_open, 0.0 if anim == "sleep" and not _dead else 1.0, delta / 0.15)
			lamp *= lerpf(sleep_eyes, 1.0, _eye_open)
		lamp *= 1.0 + 1.8 * _hark_flash                      # Podsłuchacz usłyszał: błysk oczu widać z daleka także bez latarki
		if _spec.get("eye_fade", false):
			_eye_shown = maxf(_eye_a, _eye_flash())     # Stalker: rozbłysk w zapowiedzi to `eye_a` = 1 z `stalker.gd eye_alpha`; światło celu (ST1.3)
			lamp = EYE_FADE_POWER * _eye_shown
		lamp *= 1.0 + (DRAG_GLOW + DRAG_GLOW_BEND * maxf(_bend_w, _eat_w)) * _drag_w      # ciągnie: ślepia widać w ciemności bez latarki
		if _dead:
			lamp = lamp_base * (1.0 - smoothstep(0.0, 0.35, _dead_t))
		if _spec.has("veil"):
			_eye_shown = lamp / EYE_FADE_POWER
		var shine_c := Color.BLACK
		if _spec.get("ceiling_grip", false) and not _eyes.is_empty():
			# V3: snop latarki obok wiszącego — oczy odbijają światło jak u zwierzęcia, jaśniej i bledziej niż żar
			lamp *= 1.0 + SHINE_GAIN * _shine_w
			if _eye_base == Color.BLACK:
				_eye_base = ((_eyes[0] as MeshInstance3D).material_override as StandardMaterial3D).emission
			shine_c = _eye_base.lerp(SHINE_COLOR, _shine_w)
		if _spec.has("gesture_eyes"):
			lamp = _gesture_eyes(lamp, anim, delta)
		for e in _eyes:
			var em := (e as MeshInstance3D).material_override as StandardMaterial3D
			em.emission_energy_multiplier = lamp
			if shine_c != Color.BLACK:
				em.emission = shine_c
		if _spec.has("eye_light"):
			# światło oczu Stalkera (ST1.5, raport V4): rośnie przez całą zapowiedź (czas z symulacji), w kontakcie jest pełne, po nim gaśnie
			# spadający Skoczek ma w symulacji zapowiedź bez czasu (lądowanie) — w locie bez lampy, w chwili puszczenia stropu błysk
			var winding_now := anim == "windup" and not _dead and is_finite(_motion_remaining) and not (hangs and _airborne)
			var prog := clampf(1.0 - _motion_remaining / maxf(_motion_duration, 0.001), 0.0, 1.0) if winding_now else 0.0
			var goal := smoothstep(0.0, 0.85, prog) if winding_now else 0.0
			if winding_now:
				goal = maxf(goal, float((_spec["eye_light"] as Dictionary).get("floor", 0.0)))      # Podsłuchacz: widać od pierwszej chwili zapowiedzi
			elif _shouting and not _dead:
				goal = 1.0                                             # krzyk w polu nie ma zegara zapowiedzi, a oczy żarzą się dalej
			if _drag_w > 0.0 and not _dead:
				goal = maxf(goal, (DRAG_LAMP + DRAG_LAMP_BEND * maxf(_bend_w, _eat_w)) * _drag_w)
			_lamp_w = move_toward(_lamp_w, goal, delta * (12.0 if goal > 0.0 else EYE_LIGHT_OFF))
			_lamp_w = maxf(_lamp_w, 0.6 * _hark_flash)
			if released:
				_lamp_w = maxf(_lamp_w, DROP_FLASH)
		else:
			_lamp_w = move_toward(_lamp_w, 1.0 if anim == "windup" and not _dead else 0.0, delta * (8.0 if anim == "windup" else 5.0))
	if _skid_rest:
		_skid_rest = anim == "walk" and is_finite(step_px) and step_px < RUSH_V * delta
	var ran := _rushing or _prev_anim == "run"
	_rush_on = _spec.has("lunge_pose") and anim == "windup" and not _dead and (_rush_on or _prev_anim == "run")
	_rush_still = _rush_still + delta if _rush_on and is_finite(step_px) and step_px < 0.05 else 0.0
	_rushing = _rush_on and is_finite(horizontal_speed) and maxf(horizontal_speed, step_px / delta if is_finite(step_px) else 0.0) > RUSH_V and _rush_still < RUSH_STILL
	if _rush_on and ran and not _rushing:
		_rush_stop()
	elif _rushing and not ran:
		_rush_go()
	var moving := anim == "walk" or anim == "run" or _rushing
	if moving:
		var reference: float = float((EnemyDefs.DEFS.get(kind, {}) as Dictionary).get("speed", 95.0))
		var rate := absf(horizontal_speed) / maxf(reference, 1.0) if is_finite(horizontal_speed) else (2.4 if _sp == 2 else 1.0)
		_run_rate = rate
		var cycle := float(_spec.get("cycle", 1.0))
		# faza kroku z drogi w tej klatce (view3d: `GaitSpeed`), a nie z prędkości × dt: łapy idą dokładnie z ruchem przy każdym FPS;
		# prędkość z okna (`horizontal_speed`) wybiera tylko stęp / galop i postój
		var speed_px := rate * maxf(reference, 1.0)
		var cycle_px := maxf(reference, 1.0) * cycle
		var charge := _charge_step("run" if _rushing else anim)
		if charge > 0.0 and _spec.has("gallop"):
			_charge_m = charge
			cycle_px = float((_spec["gallop"] as Dictionary)["cycle"])   # galop na kostkach (A1): stała droga na cykl, kadencja rośnie z rozpędem
		elif charge > 0.0:
			_charge_m = charge
			cycle_px = 4.0 * charge * _scale / PX                       # szarża: liniowa podpora przesuwa stopę o 4 × pół wykroku na cykl
			if _blind != null:
				cycle_px = _blind.run_cycle(charge)                      # bieg z fazą lotu: podpora trwa krócej niż pół cyklu
				if anim == "run" and _prev_anim != "run":
					_phase = _blind.run_start(charge)
		elif _spec.get("crawler", false) and _leg_len.has("Right"):
			cycle_px = 4.0 * _crawl_step() * _scale / PX                 # pełzacz: liniowa podpora kończyn (`_crawler_support`)
		elif not _spec.get("quad", false):
			var clip_px := _clip_cycle_px(speed_px, delta)
			if clip_px > 0.0:
				cycle_px = clip_px
		if _spec.get("burrow_clips", false):
			cycle_px = _burrow_stride(speed_px)
		elif _spec.get("quad", false) and _qhas("gallop"):
			if _backing():
				_gallop_on = false                                    # tyłem nie galopuje: drobi stępem
			elif speed_px > QUAD_GAIT_PX[1] or _wolf != null and _wolf.sprints():
				_gallop_on = true
			elif speed_px < QUAD_GAIT_PX[0]:
				_gallop_on = false
			cycle_px = lerpf(QUAD_WALK_STRIDE, cycle_px, _gallop_w)      # stęp ma krótszy krok niż galop; galop — krok łapy klipu przy każdej prędkości
			cycle_px *= _vary / sqrt(1.0 + _lane_b * _lane_b)            # większy wilk robi dłuższe kroki, a na skos (`lane_step`) droga jest dłuższa niż w px
			if _wolf != null:
				cycle_px /= _wolf.stride()
		elif _lane_b != 0.0:
			cycle_px /= sqrt(1.0 + _lane_b * _lane_b)                    # dwunożny z `lanes` (Ślepiec): jak u wilka, droga na skos jest dłuższa niż w px
		_cycle_px = cycle_px
		_phase += (step_px if is_finite(step_px) else delta * speed_px) * TAU / cycle_px * (-1.0 if _drag_to != 0.0 and not _dead or _backing() else 1.0) - _drag_way * TAU / cycle_px     # ciągnie albo cofa się tyłem: krok wstecz
		# wilk w postój dopiero po STILL_T s: nawrót w krążeniu przechodzi przez zero na klatkę, a zmiana animacji w tę i z powrotem puszczała łapy
		_slow_t = _slow_t + delta if is_finite(horizontal_speed) and absf(horizontal_speed) < 0.5 else 0.0
		if _slow_t > (STILL_T if _wolf != null else 0.0):
			anim = "idle"
	if _drip_grow:
		_drip_step(delta)
	if not _wounds.is_empty() and _heals:
		_heal_step(delta)
	if _spec.has("react"):
		_react_step(delta, anim == "idle")
	if _pl_x != 0.0 or _pl_v != 0.0:
		_plant_step(delta)
	if fx_on and not _dead:
		_fx_step(delta, anim, moving)
	if _spec.get("burrow_clips", false):
		_break_step(delta)
		if _spec.has("flare"):
			_update_flare(anim)
		if not skip_skeleton:
			if _dead:
				_pose_burrow_death()
				_blend_death_entry()
			else:
				_pose_burrower(anim)
			_pins_update(delta)
			if _mole != null and not _mole.chips.is_empty():
				_mole.push(_sk, _plate_mats)
		if _back_lamp != null:
			_place_back_lamp(delta)
		_prev_anim = anim
		return
	if _vein_rig == null:                                # Żyła nie ma gestów z `enemy_motion.gd`
		_advance_motion(delta, anim)
	if skip_skeleton:
		if not _skipped:
			_left_t = _dead_t
		if _vein_rig != null:
			(_pins as VeinSkin).away(_mats, _vein_info, _dead)
		elif _leech != null:
			(_pins as LeechSkin).live(delta, _mats, _leech_phase, true)
		_skipped = true
		if _dead:                                     # zwłoki wracają w kadr: broń od razu leży, nie dochodzi z pozy sprzed przerwy
			_rest_anew()
		moth_snap = kind == "cma"
		_prev_anim = anim
		return
	if _spec.has("flare"):
		_update_flare(anim)
	if _spec.has("deform"):
		_pose_deform(delta, anim, fr, nfr, loop)
	elif _vein_rig != null:
		_pose_vein_rig(delta)
		(_pins as VeinSkin).live(delta, _sk, _mats, _vein_info, _dead)
		_pins_update(delta)
	elif _spec.get("quad", false):
		_pose_quad(anim, delta)
		_blend_death_entry()
		_gore_update()
		_pins_update(delta)
		if _back_lamp != null:
			_place_back_lamp(delta)
		if not _eyes.is_empty():
			_place_eyes()
	elif _spec.get("crawler", false):
		_pose_crawler(anim)
		_blend_death_entry()
		_pins_update(delta)
		if not _eyes.is_empty():
			_place_eyes()
	else:
		_pose_biped(anim, delta)
		_blend_death_entry()
		_pins_update(delta)
		if _dressed:
			_place_worn()
		if _spec.get("phase", false):
			_phase_update()                               # przed oczami: one też znikają w murze
		if not _eyes.is_empty():
			_place_eyes()
	_prev_anim = anim

## Rany przypięte do kości (SPEC `wounds.pinned`: Trzosek, Skoczek, Rzeźnik) idą za pozą: spływ krwi i rozrost z ubytkiem zdrowia, także na zwłokach.
func _pins_update(delta: float) -> void:
	if _claw_hits != [0, 0]:
		_claws_update()
	if _maw > 0 and _spec.has("maw_at"):
		_maw_update()
	if not _late_due.is_empty():
		_late_step(delta)
	if _pins == null or _pins.count() == 0:
		return
	_pins.step(delta, float((_spec["wounds"]["drip"] as Array)[2]))
	if Engine.get_process_frames() > _pins_late + 1:      # sprężyny działają: miejsca policzy w tej klatce `_pins_sprung`, już po nich
		_pins_place()

func _pins_sprung() -> void:
	_pins_late = Engine.get_process_frames()
	_pins_place()

## Łupacz: bryła rozbitej płyty odpada, a zostaje odarty grzbiet (raport Lupacz-AAA etap 2b). Zawsze jeden kształt z siedmiu: przy dwóch rozbitych
## płytach suma dwóch pojedynczych rozrywała skórę między nimi.
const BREAK_FALL := 0.07                     ## s: bryła znika pod chmurą odłamków
const BREAK_GROW := 0.6                      ## s: odrosła na oczach gracza
func _break_step(delta: float) -> void:
	if _breaks.is_empty():
		if _break_snap:
			_break_snap = false
			_break_look()
		return
	var want := 7 & ~_shell
	if _break_snap or _break_w.is_empty():
		_break_snap = false
		_break_w.resize(8)
		_break_w.fill(0.0)
		_break_w[want] = 1.0
	elif _break_w[want] >= 1.0:
		return
	else:
		var more := true                             # przybyło rozbitych płyt (każda z dotychczasowych nadal rozbita)
		for m in 8:
			more = more and (m == want or _break_w[m] <= 0.0 or m & ~want == 0)
		var left := (1.0 - _break_w[want]) - delta / (BREAK_FALL if more else BREAK_GROW)
		var k := maxf(left, 0.0) / (1.0 - _break_w[want])
		for m in 8:
			_break_w[m] = 1.0 - maxf(left, 0.0) if m == want else _break_w[m] * k
	for m in range(1, 8):
		_mesh.set_blend_shape_value(_breaks[m], _break_w[m])
	_break_look()

## Ile płyty `i` już odpadło (0..1). Model bez kształtów: od razu cała albo nic.
func _broken(i: int) -> float:
	if _breaks.is_empty() or _break_w.is_empty():
		return 0.0 if _shell & (1 << i) else 1.0
	var w := 0.0
	for m in range(1, 8):
		if m & (1 << i):
			w += _break_w[m]
	return w

## Mięso widać dopiero, gdy bryła się zapadnie: wcześniej kurczyła się na zadzie jaskrawoczerwona piramida. Ściana całej sąsiadki zostaje kamieniem.
func _break_look() -> void:
	for i: int in _plate_mats:
		var m := _plate_mats[i] as ShaderMaterial
		m.set_shader_parameter("raw_amt", smoothstep(0.35, 0.85, _broken(i)))
		m.set_shader_parameter("raw_side", Vector2(1.0 - _broken(i - 1) if i > 0 else 0.0, 1.0 - _broken(i + 1) if i < 2 else 0.0))

## Stan płyt z symulacji. Osobno od `motion_context`, bo widok woła `die` wcześniej, a zwłoki mają leżeć na grzbiecie z chwili śmierci (view3d.gd).
func plates_now(info: Dictionary) -> void:
	var mask := int(info.get("shell", 7))                             # enemy_mole.gd `view_extra`: bit = płyta cała
	if mask == _shell or _plate_mats.is_empty():
		_back_on = (mask & 4) != 0
		return
	var was := _shell
	_shell = mask
	_back_on = (mask & 4) != 0
	for i: int in _plate_mats:
		if (mask ^ was) & (1 << i):
			_plate_flip(i, mask & (1 << i) != 0)
	_wounds_follow(7 & ~was, 7 & ~mask)
	if _breaks.is_empty():
		_break_look()

## Rana na mięsie idzie za skórą, gdy sąsiednia płyta odpadnie i ściana po niej opadnie. Bez tego kula rany zostawała w powietrzu.
func _wounds_follow(from: int, to: int) -> void:
	if _breaks.is_empty() or _pins == null or _pins.count() == 0:
		return
	var ats: Array = _wound_data().get("ats", [])
	if ats.is_empty():
		return
	var kept := []
	for w: Dictionary in _pins._list:
		var v: int = w.get("v", -1)
		if v >= 0:
			var step := (ats[to] as PackedVector3Array)[v] - (ats[from] as PackedVector3Array)[v]
			if from & ~to and step.length() > BREAK_MOVED:
				continue                               # płyta odrosła: to miejsce jest teraz jej kamienną ścianą
			w["at"] = (w["at"] as Vector3) + (w["bind"] as Basis) * step
		kept.append(w)
	if kept.size() < _pins._list.size():
		_pins._list = kept
		if kept.is_empty():
			_pins.clear(_wound_mats)

## Próbki skóry na ranę dla obecnego kształtu grzbietu: po rozbiciu płyty kula trafia w mięso, a nie w powietrze nad nim. Liczone przy pierwszym
## rozbiciu danego układu płyt (raz na grę), bo wszystkie siedem naraz przy budowie modelu to kilka razy więcej niż sama skóra.
func _skin_binds(data: Dictionary) -> Array:
	var mask := 7 & ~_shell
	if mask == 0 or not data.has("ats"):
		return data["binds"]
	var cache: Array = data["broken"]
	if (cache[mask] as Array).is_empty():
		var verts: PackedVector3Array = data["ats"][0]
		var at: PackedVector3Array = data["ats"][mask]
		var rows := []
		for bind: Array in data["binds"]:
			var pts := PackedVector3Array()
			var still := true
			for i: int in bind[7]:
				still = still and verts[i] == at[i]
				pts.append(at[i])
			if still:                                   # kość daleko od grzbietu
				rows.append(bind)
				continue
			var row := bind.duplicate()
			var local: PackedVector3Array = (bind[6] as Transform3D) * pts
			var c := Vector3.ZERO
			for p in local:
				c += p
			c /= float(maxi(local.size(), 1))
			var rad := 0.0
			for p in local:
				rad = maxf(rad, p.distance_to(c))
			row[2] = local
			row[4] = c
			row[5] = rad
			rows.append(row)
		cache[mask] = rows
	return cache[mask]

## Rozbita płyta, która po odrośnięciu sięgnie rany o promieniu `r` (jednostki szkieletu) wokół wierzchołka `v`, albo −1. Taka rana znika
## razem z jej powrotem: inaczej krew wychodziłaby na świeży kamień.
func _plate_over(data: Dictionary, v: int, r: float) -> int:
	var mask := 7 & ~_shell
	if mask == 0 or v < 0 or not data.has("ats"):
		return -1
	var cache: Array = data["regrow"]
	if (cache[mask] as Array).is_empty():
		var now: PackedVector3Array = data["ats"][mask]
		for i in 3:
			var pts := PackedVector3Array()
			var box := AABB()
			if mask & (1 << i):
				var back: PackedVector3Array = data["ats"][mask & ~(1 << i)]
				for k in range(0, now.size(), 7):
					if now[k].distance_squared_to(back[k]) > BREAK_MOVED * BREAK_MOVED:
						if pts.is_empty():
							box.position = now[k]
						box = box.expand(now[k]).expand(back[k])
						pts.append(now[k])                 # skóra, która zniknie pod kamieniem
						pts.append(back[k])                # i kamień, który tu wyrośnie
			(cache[mask] as Array).append([pts, box])
	var at: Vector3 = (data["ats"][mask] as PackedVector3Array)[v]
	var near := pow(r / maxf((data["xf"] as Transform3D).basis.x.length(), 0.0001), 2.0)
	var out := -1
	for i in 3:
		if not (cache[mask][i][1] as AABB).grow(sqrt(near)).has_point(at):
			continue                                       # łapa, brzuch, łeb: daleko od tej płyty
		for p in cache[mask][i][0] as PackedVector3Array:
			var d := p.distance_squared_to(at)
			if d < near:
				near = d
				out = i
	return out

## Otoczka skóry dla obecnych płyt: próbki, które odpadły razem z bryłą, zastępuje odarty grzbiet (co BREAK_HULL_STEP-ta próbka skóry). Bez tego trup
## i leżący na grzbiecie opierali się na niewidocznych płytach. Zawsze od otoczki całego pancerza.
func _break_hull() -> void:
	var mask := 7 & ~_shell
	if _hull.is_empty() or _hull_mask != 0:
		_prepare_hull()
	_hull_mask = mask
	_floor_cand.clear()
	_rag_cand.clear()
	var data := _wound_data()
	if mask == 0 or not data.has("ats"):
		return
	var cache: Array = data["hulls"]
	if (cache[mask] as Array).is_empty():
		var verts: PackedVector3Array = data["ats"][0]
		var bare: PackedVector3Array = data["ats"][mask]
		var from: PackedInt32Array = data["hull_v"]
		var hull := []
		for i in _hull.size():
			var v := from[i] if i < from.size() else -1
			if v < 0 or verts[v].distance_to(bare[v]) <= BREAK_MOVED:
				hull.append(_hull[i])
		for bind: Array in _skin_binds(data):
			for j in range(0, bind[7].size(), BREAK_HULL_STEP):
				var v: int = bind[7][j]
				if verts[v].distance_to(bare[v]) > BREAK_MOVED:
					hull.append([[int(bind[0]), (bind[2] as PackedVector3Array)[j], 1.0]])
		cache[mask] = hull
	_hull = cache[mask]
	_hull_key += "/break%d" % mask

const BREAK_HULL_STEP := 11
const BREAK_LEAN := 0.60                    ## rad: najwięcej
const BREAK_MID := 0.06                      ## m modelu: x środka ciężkości, nad którym musi leżeć podparty grzbiet

## Przechył na odartym grzbiecie (rad, wokół osi do kamery); przy całym pancerzu 0.
func _bare_lean() -> float:
	return 0.0 if _shell == 7 or _breaks.is_empty() else float((_wound_data().get("lean", [0.0]) as Array)[7 & ~_shell])
var _hull_mask := 0                          ## maska rozbitych płyt, dla której jest `_hull`
const BREAK_CELL := 0.004                    ## m modelu: tak dokładnie próbka otoczki odnajduje swój wierzchołek
const BREAK_MOVED := 0.01                    ## m modelu: o tyle przesunięty wierzchołek odpadł razem z bryłą
## Miejsca wszystkich wierzchołków w każdym z siedmiu kształtów (0 — pancerz cały); [] — siatka nie ma kształtów płyt.
func _break_shapes(verts: PackedVector3Array) -> Array:
	var mesh := _mesh.mesh as ArrayMesh
	var names := []
	for i in mesh.get_blend_shape_count():
		names.append(String(mesh.get_blend_shape_name(i)))
	if range(1, 8).any(func(m: int) -> bool: return not names.has("break%d" % m)):
		return []
	var ats := [verts]
	var shapes := []
	for s in mesh.get_surface_count():
		shapes.append(mesh.surface_get_blend_shape_arrays(s))
	for m in range(1, 8):
		var at := PackedVector3Array()
		for s in shapes.size():
			at.append_array((shapes[s] as Array)[names.find("break%d" % m)][Mesh.ARRAY_VERTEX])
		ats.append(at)
	return ats

## Dane pękania płyt. Raz na model.
func _break_data(out: Dictionary, verts: PackedVector3Array) -> void:
	var ats := _break_shapes(verts)
	if ats.is_empty():
		return
	out["ats"] = ats
	out["xf"] = _transform_under(_sk, _model).affine_inverse() * _transform_under(_mesh, _model)
	out["broken"] = [[], [], [], [], [], [], [], []]
	out["hulls"] = [[], [], [], [], [], [], [], []]
	out["regrow"] = [[], [], [], [], [], [], [], []]
	# wierzchołek każdej próbki otoczki: przy śmierci wiadomo od razu, które odpadły z bryłą
	if _hull.is_empty():
		_prepare_hull()
	var spot := {}
	for i in _hull.size():
		var at := Vector3.ZERO
		for inf: Array in _hull[i]:
			at += _sk.get_bone_global_rest(int(inf[0])) * (inf[1] as Vector3) * float(inf[2])
		var c := at / BREAK_CELL
		for n in 8:                              # na granicy oczka siatki zaokrąglenie bywa różne
			spot[Vector3i((c + Vector3(n & 1, n >> 1 & 1, n >> 2) * 0.2 - Vector3.ONE * 0.1).round())] = i
	var from := PackedInt32Array()
	from.resize(_hull.size())
	from.fill(-1)
	var xf: Transform3D = out["xf"]
	var grid: PackedVector3Array = xf.scaled(Vector3.ONE / BREAK_CELL) * verts
	for v in grid.size():
		var i: int = spot.get(Vector3i(grid[v].round()), -1)
		if i >= 0:
			from[i] = v
	out["hull_v"] = from
	# jak przechyla się na grzbiecie bez płyt: odcinek górnego obrysu (z boku) nad środkiem ciała ma leżeć płasko; bez tego opierał się samym
	# garbem barków, a zad wisiał nad ziemią
	out["lean"] = [0.0]
	for m in range(1, 8):
		var side := PackedVector2Array()
		for v in range(0, verts.size(), 9):
			var p := xf * (ats[m] as PackedVector3Array)[v]
			side.append(Vector2(p.x, p.y))
		var ring := Geometry2D.convex_hull(side)
		var lean := 0.0
		var high := -INF
		for i in ring.size() - 1:
			var a := ring[i] if ring[i].x < ring[i + 1].x else ring[i + 1]
			var b := ring[i + 1] if ring[i].x < ring[i + 1].x else ring[i]
			if a.x <= BREAK_MID and b.x > BREAK_MID and a.lerp(b, (BREAK_MID - a.x) / (b.x - a.x)).y > high:
				high = a.lerp(b, (BREAK_MID - a.x) / (b.x - a.x)).y
				lean = (b - a).angle()
		(out["lean"] as Array).append(clampf(lean, -BREAK_LEAN, BREAK_LEAN))

## Łupacz: płyta pękła albo odrosła. Znikają jej odpryski, a z odrośniętą płytą także rany mięsa, które zakryła.
func _plate_flip(i: int, whole: bool) -> void:
	if _mole == null:
		return
	_mole.drop(i)
	(_plate_mats[i] as ShaderMaterial).set_shader_parameter("chip_n", 0)      # bez odprysków `pose` nic już do materiałów nie wysyła
	if whole and _pins != null:
		var kept: Array = _pins._list.filter(func(w: Dictionary) -> bool: return int(w.get("plate", -1)) != i)
		_pins._list = kept
		if kept.is_empty():
			_pins.clear(_wound_mats)

## Odprysk po kuli w punkcie `at` (px od stóp, `hit_at`) na tej płycie, którą wybrał serwer (`Mole.plate_at`). Kula idzie nisko, a płyty są wyżej,
## więc ślad trafia w środek widocznego boku płyty, a nie w cień pod jej krawędzią. Zwraca numer płyty albo −1 (właśnie pękła: nie ma czego rysować).
func _chip_plate(at: Vector2) -> int:
	if _mole == null or _sk == null:
		return -1
	var plate := EnemyDefs.Mole.plate_at(at, Vector2.ZERO, signf(_face_goal))      # jak serwer: strona, a nie `_face` w połowie obrotu
	if _shell & (1 << plate) == 0 and (_mole_sp == EnemyDefs.Mole.SP_CURL or _mole_sp == EnemyDefs.Mole.SP_ROLL):
		for i in EnemyDefs.Mole.PLATES:            # zwinięty przyjmuje każdą kulę na którąś z całych płyt
			if _shell & (1 << i):
				plate = i
	if _shell & (1 << plate) == 0:
		return -1
	var skin := []                                 # [kość, punkty w świecie]
	var mid := Vector3.ZERO
	var n := 0
	for bind in _skin_binds(_wound_data()):
		if int(bind[10]) - 1 != plate:
			continue
		var pts: PackedVector3Array = _sk.global_transform * _gp(int(bind[0])) * (bind[1] as Transform3D) * (bind[2] as PackedVector3Array)
		skin.append([int(bind[0]), pts])
		for p in pts:
			mid += p
		n += pts.size()
	if n == 0:
		return -1
	mid /= float(n)
	var pick := hash(Vector2i((at * 4.0).round()))      # kolejne kule rozsiewają się po płycie, u każdego gracza tak samo
	var hit_w := Vector3(lerpf(mid.x, global_position.x + at.x * WOUND_IN * PX, 0.35), mid.y, mid.z) \
			+ Vector3(float(pick % 7) / 6.0 - 0.5, float(pick / 7 % 7) / 6.0 - 0.5, 0.0) * 0.12 * _scale
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var toward := (cam.global_position - hit_w).normalized() if cam != null else Vector3.BACK
	var best := -INF
	var spot := []
	for part: Array in skin:
		for p in part[1] as PackedVector3Array:
			var d := p - hit_w
			var along := d.dot(toward)
			var score := along - 4.0 * (d - toward * along).length()
			if score > best:
				best = score
				spot = [int(part[0]), p]
	_mole.hit(_sk, spot[0], spot[1], MoleSkin.CHIP_R * _scale, plate)
	return plate

## Miejsca ran do materiałów z bieżącej pozy kości. Fartuch prowadzą sprężyny, które działają dopiero po pozie z kodu, więc przy
## `wounds.skinned` woła to `skeleton_updated` (`_pins_sprung`) — również na zastygłych zwłokach.
func _pins_place() -> void:
	if _pins == null or _pins.count() == 0:
		return
	if not _pin_skin.is_empty():
		var poses := {}
		for i in _pin_skin.size():                 # miejsce rany z pełnych wag skóry; kość z body_wounds.gd daje tylko kierunek spływu
			var w: Dictionary = _pins._list[i]
			w["at"] = _gp(int(w["bone"])).affine_inverse() * _hull_point(_pin_skin[i], poses)
	var grow := 1.0 + float(_spec["wounds"]["grow"]) * (1.0 - _hp_frac)
	for s: Array in _spec["wounds"].get("steps", []):      # [zdrowie, o ile]: próg, przy którym rany wyraźnie się otwierają
		grow += float(s[1]) * float(_hp_frac < float(s[0]))
	_pins.push(_sk, _wound_mats, grow)
	var bag: Array = _wound_data().get("bag", []) if _human else []
	for m in _wound_mats if _human else []:
		(m as ShaderMaterial).set_shader_parameter("pin_bag_on", not bag.is_empty())
		if not bag.is_empty():
			(m as ShaderMaterial).set_shader_parameter("pin_bag", (bag[1] as Transform3D) * (_sk.global_transform * _gp(int(bag[0]))).affine_inverse())
	for i in _plate_mats:
		if _shell & (1 << int(i)):
			(_plate_mats[i] as ShaderMaterial).set_shader_parameter("pin_n", 0)      # rana to kula w świecie: na całej płycie obok nie ma krwi

## Wierzchołek skóry ciała jako próbka skinningu [[kość, punkt w jej przestrzeni, waga], …] (jak w otoczce, `_hull_point`). Z tablic zapamiętanych
## przy budowie modelu (`_wound_data`): odczyt siatki z karty graficznej przy trafieniu zatrzymywał klatkę.
func _skin_sample(vertex: int, data: Dictionary) -> Array:
	var at := (data["rest"] as PackedVector3Array)[vertex]
	var bones: PackedInt32Array = data["bones"]
	var weights: PackedFloat32Array = data["weights"]
	@warning_ignore("integer_division")
	var per := bones.size() / (data["rest"] as PackedVector3Array).size()
	var out := []
	for i in range(vertex * per, (vertex + 1) * per):
		if weights[i] > 0.0:
			var bone := _mesh.skin.get_bind_bone(bones[i])
			if bone < 0:
				bone = _sk.find_bone(_mesh.skin.get_bind_name(bones[i]))
			out.append([bone, _mesh.skin.get_bind_pose(bones[i]) * at, weights[i]])
	return out

## Krew na pazurach po celnym ciosie (SPEC `claw_gore`: m promienia po kolejnych trafieniach tą samą dłonią; raport Slepiec-AAA W3). Idzie z dłonią, także
## na zwłokach, do ożywienia. Kod shadera dostaje tylko wróg z tym polem, a poszarpany brzeg liczy się z UV, więc nie pełznie po skórze w zamachu.
const CLAW_FN := """uniform vec4 claw_gore[2];
"""
const CLAW_FRAG := """for (int i = 0; i < 2; i++) {
		if (claw_gore[i].w > 0.0) {
			vec3 cp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - claw_gore[i].xyz;
			float cg = length(cp) / claw_gore[i].w + 0.22 * sin(UV.x * 310.0 + UV.y * 170.0) * sin(UV.y * 260.0 - UV.x * 140.0);
			float ck = 1.0 - smoothstep(0.55, 1.0, cg);
			ALBEDO = mix(ALBEDO, vec3(0.075, 0.005, 0.006) * (0.6 + 0.8 * dot(c, vec3(0.333))), ck * 0.92);
			EMISSION *= mix(vec3(1.0), vec3(0.50, 0.14, 0.11), ck);
			gore_k = max(gore_k, ck);
		}
	}
"""
var _claw_bones := {}                        ## „Right”/„Left” → [[kość końca pazura, jej rodzic], …] (`claws_world`)
var _claw_hits := [0, 0]                     ## celne ciosy prawą i lewą dłonią, najwyżej tyle, ile promieni w `claw_gore`
var _restarts := -1                              ## licznik restartów z kontraktu widoku (−1 = jeszcze nic): zmiana u żywego zmywa rany

## Kontrakt widoku `claws` i `life` (enemy_blind.gd `net_bits`): o trafieniu i restarcie rozstrzyga serwer. Restart nie woła `revive` u żywego wroga,
## więc po porażce drużyny chodził dalej z ranami i krwią. Cios niesie zegar obrazu, więc krew u klienta nie wyprzedza uderzenia.
func _body_state(info: Dictionary) -> void:
	var life := int(info.get("life", -1))
	if life >= 0:
		if _restarts >= 0 and life != _restarts and _pins != null:
			_pins.clear(_mats)
			_wound_due = {}
			_hit_seen = maxi(_hit_seen, int(info.get("hit_seq", -1)))      # kula sprzed restartu z tej samej paczki nie rani już czystego ciała
		_restarts = life
	if info.has("maw"):
		_maw = mini(int(info["maw"]), (_spec["maw"] as Array).size())
		if _maw == 0 and _maw_wet:
			_maw_wet = false
			for m in _mats:
				(m as ShaderMaterial).set_shader_parameter("gore", Vector4.ZERO)
	var now: Array = info.get("claws", _claw_hits)
	if now[0] != _claw_hits[0] or now[1] != _claw_hits[1]:
		_claw_hits = [now[0], now[1]]
		_claws_update()

const GORE_ASLEEP := 0.25
func _claws_update() -> void:
	var at := PackedVector4Array([Vector4.ZERO, Vector4.ZERO])
	for k in 2:
		if _claw_hits[k] > 0:
			var tip := claws_world("Right" if k == 0 else "Left")
			# we śnie dłonie leżą przy kolanach: kula wokół pazurów barwiła je, więc zostają same końce (runda 2 krytyka)
			at[k] = Vector4(tip.x, tip.y, tip.z, float((_spec["claw_gore"] as Array)[_claw_hits[k] - 1]) * lerpf(1.0, GORE_ASLEEP, clampf(float(_w.get("sleep", 0.0)), 0.0, 1.0)))
	for m in _mats:
		(m as ShaderMaterial).set_shader_parameter("claw_gore", at)

## Środek końców pazurów dłoni `side` w świecie.
func claws_world(side: String) -> Vector3:
	if not _claw_bones.has(side):                  # szukanie po nazwie co klatkę kosztowało więcej niż reszta krwi
		var found := []
		for i in range(1, 5):
			var b := _sk.find_bone("mixamorig_%sClaw%d_2" % [side, i])
			if b >= 0:
				found.append([b, _sk.get_bone_parent(b)])
		_claw_bones[side] = found
	var bones: Array = _claw_bones[side]
	if bones.is_empty():
		return _sk.global_transform * _gp(_b[side + "Hand"]).origin
	var sum := Vector3.ZERO
	var reach := float(_spec.get("claw_tip", 0.0))      # długie pazury Żercy: środek krwi bliżej ich końców, a nie na stawach
	for c: Array in bones:
		var tip := _gp(int(c[0])).origin
		sum += tip
		if reach > 0.0:
			sum += (tip - _gp(int(c[1])).origin) * reach
	return _sk.global_transform * (sum / float(bones.size()))

## Chwyt Mimika w obrazie: dłonie idą do rzeczywistego miejsca ofiary (odległość i wysokość), a z daleka wydłużają się ręce (`_hold_arms`).
## Ciało i głowa zostają w strefie trafień: strzał w to, co widać, trafia. Dołączający w trakcie chwytu nie dostał zdarzenia ciosu, więc pozę trzymania bierze ze stanu.
func _hold_step(delta: float, anim: String) -> void:
	var held := _sp == int(_spec["hold_sp"]) and not _dead
	_hold_idle = _hold_idle + delta if held and _clip == "" else 0.0
	if _hold_idle > (0.0 if _hold_new else 0.1):
		trigger("attack", "grab_hold")
		_clip_t = HOLD_AT
		_contact_frame = false
		_hold_idle = 0.0
	var goal := 0.0
	if _hold_to.is_finite() and not _dead:
		if _hold_w <= 0.0:
			_hold_at = _hold_to
		else:                                      # inna ofiara albo ta sama po drugiej stronie: dłonie przechodzą do niej, nie przeskakują
			_hold_at = _hold_at.move_toward(_hold_to, delta * HOLD_FOLLOW / _hold_w)
		if held:
			goal = 1.0
		elif anim == "windup" and is_finite(_motion_remaining):
			goal = 1.0 - smoothstep(0.0, HOLD_LEAD, _motion_remaining)
	var side := _hold_to.x if _hold_to.is_finite() else _hold_at.x
	if absf(side) <= 0.1:                          # ofiara dokładnie w nim: serwer zostawia zwrot (enemy_mimic.gd `_begin_grab`)
		side = 1.0 if _face >= 0.0 else -1.0
	var facing := smoothstep(0.2, 0.8, _sk.global_basis.x.normalized().x * signf(side)) if _sk != null else 0.0
	var left := _motion_remaining if anim == "windup" and _hold_to.is_finite() else INF      # wstał z ziemi: ofiarę zna dopiero 0,15 s przed kontaktem
	_hold_face = move_toward(_hold_face, facing, delta * (14.0 if facing < _hold_face else _hold_pace(1.0 - _hold_face, left, delta, 5.0))) if _hold_w > 0.0 else facing
	_hold_w = move_toward(_hold_w, goal, delta * _hold_pace(1.0 - _hold_w, left, delta, 4.5))
	if _hold_new and held:                         # model powstał w trakcie chwytu (dołączający): od pierwszej klatki trzyma
		_hold_w = goal
		_hold_face = 1.0
	_hold_new = false

## Tempo (1/s) sięgania i obrotu: zwykle `base`, a gdy do kontaktu zostało mniej czasu — takie, żeby dłonie były na ofierze razem z obrażeniami.
## Gdy trzeba by szybciej niż `most` (ofiara zmieniona tuż przed kontaktem), zostaje `base`: lepiej spóźnić się o 0,1 s niż przeskoczyć.
static func _hold_pace(rest: float, left: float, delta: float, base: float, most := HOLD_RUSH) -> float:
	var need := rest / maxf(left, delta)
	return maxf(need, base) if need <= most else base

func _hold_pose(p: Dictionary) -> void:
	var gap := (absf(_hold_at.x) * PX - HOLD_BODY) / _scale
	var far := clampf((gap - 0.70) / 0.45, 0.0, 1.0) * _hold_w                 # dalej niż sięgają ręce: zapiera się szerzej (tułów zostaje w strefie trafień)
	p["fR"] = (p["fR"] as Vector3) + Vector3(0.16 * far, 0.0, 0.0)
	p["fL"] = (p["fL"] as Vector3) - Vector3(0.14 * far, 0.0, 0.0)
	p["drop"] = float(p["drop"]) + 0.05 * far
	var y := clampf(1.15 - _hold_at.y * PX / _scale, 0.10, 1.85)             # ofiara na stopniu wyżej: nogi, niżej: barki i głowa
	var low := smoothstep(1.0, 0.45, y) * _hold_w                            # ofiara niżej: przyklęka i schyla się do niej
	p["lean"] = float(p["lean"]) + 24.0 * low
	p["drop"] = float(p["drop"]) + 0.46 * low
	var tug := sin(_t * 9.0) * sin(_t * 3.7) * _hold_w                       # szarpie ofiarę: tułów pracuje, dłonie trzymają
	p["lean"] = float(p["lean"]) + 3.5 * tug
	p["chest_yaw"] = float(p["chest_yaw"]) + 5.0 * tug
	var skew := HOLD_SKEW * smoothstep(0.45, 1.0, y)                         # jedna dłoń przy szyi, druga przy pasie
	for s in 2:
		var sg := 1.0 - 2.0 * s
		_hold_goal[s] = Vector3(_x0 + clampf(gap, 0.30, 1.9), minf(y + skew * sg, 1.85), 0.13 * sg)

## Ręce na ofierze (po IK i `_morph_bones`): łokcie zgięte, prawy w górę, lewy w dół. Dalszą ofiarę dosięgają ręce wydłużone: najpierw
## przedramiona, a gdy to nie wystarcza, całe i proste.
func _hold_arms() -> void:
	var w := _hold_w * _hold_face
	if w < 0.001:
		_hold_k.clear()
		return
	for s in 2:
		var side: String = HOLD_SIDES[s]
		var a: int = _b[side + "Arm"]
		var m: int = _b[side + "ForeArm"]
		var h: int = _b[side + "Hand"]
		var from := _gp(a).origin
		var elbow := _gp(m).origin
		var palm := _gp(h).origin
		var la := from.distance_to(elbow)
		var lb := elbow.distance_to(palm)
		# wejście i wyjście: dłoń idzie prosto między pozą a ofiarą
		var goal := palm.lerp(_hold_goal[s], w)
		var far := goal.distance_to(from)
		# najpierw samo przedramię, z zapasem na zgięty łokieć; ramię dopiero, gdy ręka jest już prosta (skala ramienia ścinałaby zgięte przedramię)
		var fore := clampf((far * (1.0 + HOLD_SLACK * w) - la) / lb, 1.0, HOLD_FORE)
		var arm := clampf(far / (la + lb * fore), 1.0, HOLD_ARM)
		_hold_k[side] = Vector2(arm, fore)
		_stretch_arm(side, arm, fore)
		_two_bone(a, m, h, la * arm, lb * fore * arm, goal, HOLD_ELBOW[s])
		# rozciągnięte ramię wykrzywia obrót przedramienia, więc jego kierunek liczy się w układzie ramienia (dłoń mijała cel nawet o 2 px)
		var turn := _sk.get_bone_pose_rotation(m)
		var now := turn * (_sk.get_bone_pose_position(h) * _sk.get_bone_pose_scale(m))
		var want := _gp(a).basis.inverse() * (goal - _gp(m).origin)
		_sk.set_bone_pose_rotation(m, (Quaternion(now.normalized(), want.normalized()) * turn).normalized())

func _stretch_arm(side: String, arm: float, fore: float) -> void:
	var grown := 1.0 + MORPH_ARM * _morph_w
	_sk.set_bone_pose_scale(_b[side + "Arm"], Vector3(1.0, arm, 1.0))
	_sk.set_bone_pose_scale(_b[side + "ForeArm"], Vector3(1.0, grown * fore, 1.0))
	_sk.set_bone_pose_scale(_b[side + "Hand"], Vector3(1.0, 1.0 / (arm * grown * fore), 1.0))

## Mimik po demaskacji: przemiana i chwyt świecą od pierwszej chwili do końca, nie tylko tuż przed kontaktem.
func _human_glow(anim: String) -> float:
	if _dead or _disguised:
		return 0.0
	if _sp == int(_spec.get("hold_sp", -1)):
		return HOLD_GLOW
	if anim != "windup":
		return _run_glow
	var jab := _run_glow
	if _since_reveal > 0.95 and is_finite(_motion_remaining) and _motion_duration > 0.0:
		jab = maxf(jab, HOLD_GLOW * smoothstep(0.0, 0.25, 1.0 - _motion_remaining / _motion_duration))      # zwykły zamach (0,4 s) świeci od początku, nie w ostatniej ćwiartce sekundy
	return maxf(HOLD_GLOW * morph_glow(_since_reveal), jab)

static func morph_glow(since: float) -> float:
	return smoothstep(0.0, 0.12, since) * (1.0 - smoothstep(0.9, 1.1, since)) if since >= 0.0 else 0.0

## Światło oczu modelu `eye_shine` (Mimik): rośnie z zapowiedzią, trwa w przemianie i chwycie; w przebraniu i po śmierci zero.
func _shine_lamp(delta: float, anim: String) -> void:
	var goal := _human_glow(anim)
	if anim == "windup" and not _dead and not _disguised and is_finite(_motion_remaining):
		var prog := clampf(1.0 - _motion_remaining / maxf(_motion_duration, 0.001), 0.0, 1.0)
		goal = maxf(goal, maxf(smoothstep(0.0, 0.85, prog), float((_spec["eye_light"] as Dictionary).get("floor", 0.0))))
	_lamp_w = 0.0 if _disguised else move_toward(_lamp_w, goal, delta * (12.0 if goal > _lamp_w else EYE_LIGHT_OFF))

## Obwódka tuż przed ciosem: rośnie w ostatnich FLARE_LEAD s zapowiedzi (czas z symulacji, a bez niego z zegara klipu) i gaśnie po kontakcie.
func _update_flare(anim: String) -> void:
	var f := 0.0
	if _motion_name == "bless" or _motion_name in GESTURES or _motion_name in (_spec.get("no_flare", []) as Array):
		f = 0.0                                                    # gest leczenia, ryk i otrząśnięcie nie są atakiem, więc obwódka ich nie zapowiada
	elif not _dead and anim == "windup" and (_motion_name != "" or (_spec.get("burrow_clips", false) and is_finite(_motion_remaining) and _motion_duration > 0.0)):
		var left := _motion_remaining if is_finite(_motion_remaining) else Motion.contact(_motion_name) - _motion_time
		f = 1.0 - smoothstep(0.0, FLARE_LEAD, left)
	elif not _dead and _clip == "attack":
		f = 1.0 - smoothstep(0.0, 0.15, _clip_t)
	if _human:
		f = maxf(f, _human_glow(anim)) if not _disguised else 0.0      # Mimik: nic nie świeci, póki udaje
	_flare = f * float(_spec["flare"])
	for m in _mats:
		(m as ShaderMaterial).set_shader_parameter("flare", _flare)

## Zdarzenia z gry (view3d.gd): "hit" — trafienie, "attack" — cios po zapowiedzi. Tylko modele z klipami.
func trigger(clip: String, action := "") -> void:
	if _dead or not _spec.get("clips", false) or not CLIP_DUR.has(clip):
		return
	if _vein_rig != null:
		if clip == "hit":
			# osobna warstwa: działa też w trakcie ciosu; w pancerz ledwie drgnie, bo taki strzał prawie nic nie robi
			_vein_rig.hit(1.0 if bool(_vein_info.get("maw_open", false)) else 0.25, signf((_vein_info.get("hit_at", Vector2.ZERO) as Vector2).x))
		return                                    # ciosy rysuje z zegarów walki (`view_info`), nie z klipów
	if kind == "leech" and clip != "hit":
		return                                    # ataki Pijawki to jej własne pozy; nakładka „attack” blokowałaby szarpnięcie tuż po wynurzeniu
	if clip == "hit" and kind in HIT_SPRING_KINDS:
		hit(0.0)                                  # bez strony (narzędzia, starsze wywołania): sprężyna zamiast klipu
		return
	if clip == "hit" and _clip == "attack" and _clip_t < 0.8 * clip_duration("attack"):
		return                                    # trafienie nie przerywa trwającego ciosu
	if clip == "attack" and _just_reset:
		return
	if clip == "attack" and _clip == "attack" and _shouting and _spec.has("shout"):
		return                                    # zdarzenie krzyku po paczce stanu (sieć): poza krzyku już trwa, nie cofa się do początku
	_clip = clip
	_clip_t = 0.0
	if clip == "hit":
		_hit_side += 1
	if clip == "attack":
		var next := action if action != "" else (_motion_pending if _motion_pending != "" else Motion.action(kind))
		if (next != _motion_name and _motion_weight > 0.01) or (_motion_weight <= 0.01 and (_spec.has("gesture_in") or next in GESTURES)):
			# E2: gest przerywa powrót innego (łapa, leczenie po krzyku) — z bieżącej pozy. Gest bez zapowiedzi (leczenie w marszu) wchodzi
			# z pełną wagą od razu: z `gesture_in` też z bieżącej pozy (dłonie Kapłana skakały o 98 cm); bez niego jak dotąd. Ryk i otrząśnięcie
			# Wołka (GESTURES) zawsze z bieżącej pozy — z ogłuszenia i ze spoczynku
			_start_blend()
		_motion_name = next
		_motion_pending = ""
		_motion_weight = 1.0 if clips_on and _motion_name != "" else 0.0
		_contact_frame = _motion_weight > 0.0 or bool(_spec.get("burrow_clips", false))
		_hop_t = 0.0 if next == "bite" and _motion_weight > 0.0 else -1.0
		_hop_x = -INF
		_hop_v = 0.0
		if next == "bite" and _spec.has("maw"):
			_maw = mini(_maw + 1, (_spec["maw"] as Array).size())
		if next == "rake" and _wolf != null:
			_wolf.rake_hit()
		if next in RELEASES and _motion_weight > 0.0:
			# zapowiedź szarży Wołka (A2): z postawy na kostkach od razu galop — przejście z ostatniej pozy zapowiedzi, bez części „odzyskania”
			# klipu (wraca do pozy stojącej i na 0,1 s prostowała go w pierwszym susie)
			_start_blend()
			_clip = ""
			_motion_weight = 0.0
			_w.clear()                                # od razu poza ruchu (galop); bez tego 0,2 s mieszała się goła poza zapowiedzi — prosty tułów
	if not _is_biped():
		_foot_locks.clear()                    # dwunożny przestawia stopy krokiem (E1); przy kontakcie zerwanie kotwic zamieniało je miejscami
		_q_anchor.clear()

## Trafienia z kontraktu widoku (view3d.gd, co klatkę): każdy krok `hit_seq` to jedna reakcja (najwyżej HIT_BURST naraz). Pierwszą wartość
## (nowy model, dołączający klient, −1 przed pierwszą paczką) przyjmuje bez reakcji. Rodzaje bez `hit_seq` reagują na początek błysku.
## Zwraca liczbę reakcji w tym wywołaniu.
func track_hits(info: Dictionary) -> int:
	var n := 0
	if not info.has("hit_seq"):
		var fl := bool(info.get("flash", false))
		if fl and not _hit_flash and not _dead:
			n = 1
			if kind not in HIT_SPRING_KINDS:
				hit_reacts += 1
			trigger("hit")
		_hit_flash = fl
		return n
	var seq := int(info["hit_seq"])
	if seq < 0:
		return 0
	if _spec.has("wounds"):
		_track_wounds(info, seq)
	if _hit_seen >= 0 and seq > _hit_seen and not _dead and bool(info.get("alive", true)):
		n = mini(seq - _hit_seen, HIT_BURST)
		for i in n:
			if kind in HIT_SPRING_KINDS:
				hit(float(info.get("hit_from", 0)), int(info.get("hit_zone", 0)) if i == n - 1 else 0)      # strefa — tylko najnowszego
			else:
				hit_reacts += 1
				trigger("hit")
	_hit_seen = seq
	return n

## Szukanie miejsca rany na skórze trwa 1–7 ms na kulę, a wybuch w tłumie trafia wielu naraz: było to większość klatki wybuchu. Widok gry daje na to
## czas w klatce (view3d.gd); gdy już go w niej wydano, rana czeka na następną. Pierwsza w klatce jest zawsze od razu. 0 — bez limitu (narzędzia, testy).
static var wound_budget := 0                 ## µs na klatkę
static var _wound_frame := -1
static var _wound_usec := 0                  ## wydane w klatce `_wound_frame`
var _wound_due := {}                         ## paczka z trafieniem, którego rana czeka na swoją klatkę

static func _wound_waits() -> bool:
	var frame := Engine.get_process_frames()
	if frame != _wound_frame:
		_wound_frame = frame
		_wound_usec = 0
	return wound_budget > 0 and _wound_usec >= wound_budget

func _track_wounds(info: Dictionary, seq: int) -> void:
	_set_hp_frac(float(info.get("hp_frac", 1.0)))
	if bool(info.get("disguised", false)):
		_wound_due = {}
		return                                       # kula i restart w jednej paczce: Mimik już znów udaje, więc jest czysty
	if not _wound_due.is_empty() and not _wound_waits():
		var due := _wound_due
		_wound_due = {}
		_place_wound(due)
	if _hit_seen >= 0 and seq > _hit_seen and info.has("hit_at") and _fresh <= 0.0 and int(info.get("hit_zone", 0)) & HIT_FIELD == 0:      # stłumione polem: bez rany
		if _wound_waits():
			_wound_due = info
		else:
			_place_wound(info)
	elif _hit_seen < 0 and seq > 0 and bool(_spec["wounds"].get("late", false)) and _pins != null and _pins.count() == 0 and bool(info.get("alive", true)):
		if _late_waits():
			_late_due = {"n": seq, "t": 0.0}
			_late_due.merge(info)
		else:
			_late_wounds(seq, info)

func _place_wound(info: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	var zone := _wound_zone(info["hit_at"], int(info.get("hit_zone", 0)))
	if zone & HIT_PLATE:
		if not _shell_lost:
			_chip_plate(info["hit_at"])
	else:
		add_wound(_core_spot(info["hit_at"], zone), zone, float(info.get("hit_from", 0)), true)                   # także zabójcze trafienie: rana zostaje na zwłokach
	_wound_usec += Time.get_ticks_usec() - t0

## Strefa trafienia, z której wybiera się miejsce rany: leżące ciało (corpse3d.gd) nie ma głowy na całej długości.
func _wound_zone(_at: Vector2, zone: int) -> int:
	return zone

## Ranny widziany pierwszy raz stoi jeszcze bez pozy i zwrotu, a Mimik zaraz przejmie strój i pozę udawanego gracza: z `wounds.last` rany czekają,
## aż ciało stanie po swojemu na ekranie. Wybrane wcześniej wypadały po stronie, której nie widać z kamery.
const LATE_WAIT := 0.1                       ## s na ekranie, zanim wiadomo, że nie będzie przejęcia stroju (view3d.gd `_take_disguise`)
var _late_due := {}                          ## paczka, która czeka na swoje rany
func _late_waits() -> bool:
	return bool(_spec["wounds"].get("last", false))

## Zabity w trakcie czekania dostaje je od razu: zostają na zwłokach.
func _late_step(delta: float) -> void:
	if _disguised:
		_late_due = {}
		return
	_late_due["t"] += delta
	if not _dead and (float(_late_due["t"]) < LATE_WAIT or not _adopt_pose.is_empty() and _adopt_t < ADOPT_S or absf(_face) < 0.95):
		return
	var due := _late_due
	_late_due = {}
	_late_wounds(int(due["n"]), due)

## Ranny, którego ten gracz widzi pierwszy raz (dołączył w trakcie walki; SPEC `wounds.late`): miejsc dawnych trafień nie zna, więc rany siadają w stałych.
const LATE := [Vector2(4.0, -17.0), Vector2(-3.0, -11.0), Vector2(3.0, -22.0), Vector2(4.0, -8.0), Vector2(-4.0, -19.0), Vector2(4.0, -13.0)]
## Ostatnie trafienie przychodzi z serwera razem ze strefą, więc z `wounds.last` (Mimik) ta rana jest tam, gdzie u innych.
## Zdrowie z tamtej paczki, a nie bieżące: `hit_seq` przeżywa restart misji, więc zdrowy z dawnym licznikiem ran nie ma, choćby zaraz oberwał.
func _late_wounds(hits: int, info: Dictionary) -> void:
	var hp := clampf(float(info.get("hp_frac", 1.0)), 0.0, 1.0)
	if hp >= 1.0:
		return
	var had := _pins.count()                   # kule, które trafiły, gdy tamte czekały: z nich krew dopiero płynie
	var known := int(bool(_spec["wounds"].get("last", false)) and info.has("hit_at") and int(info.get("hit_zone", 0)) & HIT_FIELD == 0)
	if known > 0:
		var zone := _wound_zone(info["hit_at"], int(info.get("hit_zone", 0)))
		add_wound(_core_spot(info["hit_at"], zone), zone, float(info.get("hit_from", 0)), true)
	for i in mini(hits, ceili((1.0 - hp) * LATE.size())) - known:
		add_wound(_core_spot(LATE[i], 0), 0, signf(LATE[i].x), true)
	_pins.settle(had)

## Reakcja na trafienie sprężyną (HIT_SPRING_KINDS). `from_side`: −1 / +1 strona świata, z której przyszło trafienie (0 = z miejsca).
## `zone`: bity HIT_HEAD / HIT_HEAVY z serwera — tylko z SPEC `hit_zones` (Wołek, raport Wolek-AAA A6): trafienie w głowę szarpie głową
## (osobna, szybsza sprężyna) przy słabszym tułowiu, ciężkie mocniej odrzuca tułów i na postoju cofa stopę po stronie pchnięcia (krok
## ratunkowy jak u postaci gracza: wychodzi, stoi, wraca).
func hit(from_side: float, zone := 0) -> void:
	if _dead or not kind in HIT_SPRING_KINDS:
		return
	hit_reacts += 1
	var rel := signf(from_side) * (1.0 if _face >= 0.0 else -1.0)      # +1 z przodu, −1 z tyłu (oś szkieletu: +x = przód)
	var dir := rel if rel != 0.0 else -0.3                              # z przodu w tył, z tyłu do przodu; z miejsca lekko do przodu
	var k := _hit_amp()
	var busy := is_finite(_motion_remaining) or _prev_anim == "windup" or _clip == "attack"
	if _spec.has("shout") and _prev_anim != "windup" and _clip != "attack":
		busy = false                                  # to trafienie dopiero zaczyna zapowiedź Podsłuchacza: spokojny przyjmuje je w pełni, z cofnięciem stopy
	if busy:
		k *= HIT_WINDUP_K
	if _spec.has("limb_jerk"):
		var lj: Dictionary = _spec["limb_jerk"]
		var heavy := zone & HIT_HEAVY != 0
		_lj_t = 0.0
		_lj_dur = float(lj["dur"]) * (1.25 if heavy else 1.0)
		_lj_k = (float(lj["heavy"]) if heavy else 1.0) * (HIT_WINDUP_K if busy else 1.0)
		_lj_front = rel >= 0.0
		_lj_side = -_lj_side
		limb_jerks += 1
	var zones: Dictionary = _spec.get("hit_zones", {})
	if zone & HIT_HEAD and zones.has("head"):
		var hd: Array = zones["head"]
		head_hits += 1
		k *= float(hd[2])
		_hd_twist = (-1.0 if (hash([life_seed, kind]) & 2) == 0 else 1.0) if _hd_twist == 0.0 else -_hd_twist
		var hk := HIT_WINDUP_K if busy else 1.0
		_hd_v += Vector2(deg_to_rad(float(hd[0])) * (1.0 if rel >= 0.0 else -1.0), deg_to_rad(float(hd[1])) * _hd_twist) * hk * (HEAD_OMEGA / Char3D._hit_peak_k())
	if zone & HIT_PLATE:
		k *= HIT_PLATE_K
	elif zone & HIT_BELLY:
		k *= HIT_BELLY_K
		_hr_cap = maxf(_hr_cap, HIT_BELLY_K)
	if zone & HIT_HEAVY and zones.has("heavy"):
		var hv: Array = zones["heavy"]
		heavy_hits += 1
		k *= float(hv[0])
		_hr_cap = maxf(_hr_cap, float(hv[0]))
		if rel != 0.0 and not busy and not _airborne and _gait_w < STEP_GAIT and _sp != 2 and _sp != 5 and _hr_step_t < 0.0 and _is_biped():
			var lx := _gp(_b["LeftFoot"]).origin.x
			var rx := _gp(_b["RightFoot"]).origin.x
			_hr_step = float(hv[1]) * -rel
			_hr_step_side = ("Left" if lx < rx else "Right") if rel > 0.0 else ("Left" if lx > rx else "Right")
			_hr_step_dur = float(hv[2])
			_hr_step_t = 0.0
	var amp := Vector4(HIT_REACT.x * dir, HIT_REACT.y, HIT_REACT.z * dir, HIT_REACT.w * dir) * k
	_hr_v += amp * (Char3D.HIT_OMEGA / Char3D._hit_peak_k())
	if _wolf != null:
		_wolf.struck(zone & HIT_HEAVY != 0)

## Ruch po krawędziach (STALKER_PLAN.md ST2.5, SPEC `climbs`, stalker_climb.gd). Kontrakt widoku niesie krawędź (`edge`) i postęp (`edge_u`);
## w jej właściwym ruchu biodra, stopy i dłonie idą z tabel `Climb.act` w układzie świata, więc podpory stoją w miejscu także wtedy, gdy
## pozycja ciała przychodzi z sieci. Wejście i wyjście z bieżącej pozy: tułów przez `_start_blend`, dłonie przez HAND_BLEND, stopy z miejsc,
## w których stały (`_foot_world`) — po ruchu dostają kotwice, a faza chodu zaczyna się od nogi, która stoi z przodu.
const HAND_BLEND := 0.15                     ## s: dłonie między marszem a ruchem po krawędzi
const CLIMB_FREE_Z := 0.36                   ## m modelu: rozstaw wolnych rąk od osi ciała
const CLIMB_ROLL := 68.0                     ## °: najwięcej, o ile pięta podnosi się nad palcami, gdy noga nie sięga podpory
const CLIMB_BALL := 5.0                      ## px: palce przed kostką (oś przetoczenia stopy)
const CLIMB_KNEE := Vector2(8.0, 20.0)       ## px: od takiego obniżenia bioder kolana rozchodzą się na boki (przysiad)
const CLIMB_SETTLE := Vector2(15.0, 24.0)    ## 1/s: tak szybko gaśnie różnica między rozpędem z marszu a tabelą ruchu (biodra, stopy)
const CLIMB_TRACK := 0.04                    ## s: stała czasowa pomiaru prędkości bioder i stóp
var _edge: Climb.Plan = null
var _act: Climb.Act = null                   ## ruch w toku; null — marsz, postój albo dojście do krawędzi
var _act_t := 0.0                            ## s ruchu (`Plan.time`)
var _act_side: Array = ["Right", "Left"]     ## [noga prowadząca, noga tylna]
var _act_basis := {}                         ## strona → obrót stopy w chwili startu
var _act_z := {}                             ## strona → px świata w głąb w chwili startu
var _act_cue := 0
var _act_in := {}                            ## „Hips” / strona → [różnica px, różnica px/s] od tabeli w chwili startu (`_climb_settle`)
var _track := {}                             ## „Hips” / strona → [punkt świata m, prędkość m/s] z ostatniej klatki
var _hand_from := {}                         ## strona → dłoń względem barku (układ szkieletu) w chwili wejścia albo wyjścia z ruchu
var _hand_t := INF
var _hand_len := HAND_BLEND                  ## s bieżącego przejścia dłoni
var _grip_w := 0.0                           ## 0..1: dłonie trzymają (zgięcie pazurów)
var _climb_k := 1.0                          ## głośność zdarzeń z kontraktu (`climb_k`: w czatowaniu ciszej)
var climb_sink := 0.0                        ## m brodzenia (view3d.gd `_wade_step`): podpory schodzą z ciałem pod taflę
var climbs_seen := 0                         ## ruchy po krawędziach w obrazie (testy)
const STONE_CUES := ["emerge", "crack", "breach", "sink", "seep"]   ## zdarzenia na licu muru, przez który przechodzi (ST2.3, `EnemyFx.stone`)

func _climb_reset() -> void:
	_edge = null
	_act = null
	_hand_t = INF
	_hand_from.clear()
	_act_in.clear()
	_track.clear()
	_grip_w = 0.0

## Punkt i prędkość bioder oraz stóp w świecie po pozie tej klatki: wejście w ruch po krawędzi zaczyna się z tym rozpędem, a nie od zera.
func _climb_track() -> void:
	var g := _sk.global_transform
	var k := 1.0 - exp(-_pose_dt / CLIMB_TRACK)
	for key in ["Hips", "Right", "Left"]:
		var at: Vector3 = g * _gp(_b["Hips" if key == "Hips" else key + "Foot"]).origin
		var old: Array = _track.get(key, [])
		var v := Vector3.ZERO
		if not old.is_empty() and _pose_dt > 0.0001 and at.distance_to(old[0]) < 1.5:
			v = (old[1] as Vector3).lerp((at - (old[0] as Vector3)) / _pose_dt, k)
		_track[key] = [at, v]

## Przesunięcie (px) względem tabeli `t` s po wejściu: różnica położenia i prędkości z chwili startu gaśnie jak tłumiona krytycznie sprężyna.
func _climb_settle(key: String, t: float, rate: float) -> Vector2:
	if not _act_in.has(key):
		return Vector2.ZERO
	var d: Vector2 = _act_in[key][0]
	var v: Vector2 = _act_in[key][1]
	return (d + (v + d * rate) * t) * exp(-rate * t)

func _climb_info(info: Dictionary) -> void:
	var e: Climb.Plan = info.get("edge")
	var u := float(info.get("edge_u", 0.0))
	var on := e != null and e.acting(u) and not _dead
	_climb_k = float(info.get("climb_k", 1.0))
	if _act != null and (not on or e != _edge):
		_climb_end()
	if on and _act == null:
		_climb_begin(e)
	_edge = e
	if _act != null:
		_act_t = e.time(u)

## Punkt świata (m) → układ ruchu `e`: (x, h) px.
func _climb_rel(e: Climb.Plan, w: Vector3) -> Vector2:
	return Vector2((w.x / PX - e.from.x) * e.dir - e.x0, (w.y + climb_sink) / PX + e.from.y)

func _climb_world(e: Climb.Plan, x: float, h: float, z: float) -> Vector3:
	return Vector3((e.from.x + e.dir * (e.x0 + x)) * PX, (h - e.from.y) * PX - climb_sink, global_position.z + z * PX)

## Wysokość kostki nad podeszwą (px) stopy stojącej płasko.
func _ankle_px(side: String) -> float:
	var offset := INF
	var basis := _sk.global_transform.basis * _sk.get_bone_global_rest(_b[side + "Foot"]).basis
	for point in _sole_points.get(side, []):
		offset = minf(offset, (basis * (point as Vector3)).y)
	return (-offset + 0.003) / PX if is_finite(offset) else _sk.get_bone_global_rest(_b[side + "Foot"]).origin.y * _scale / PX

func _climb_begin(e: Climb.Plan) -> void:
	var sides := ["Right", "Left"]
	var at := {}
	var down := {}
	for side in sides:
		var p := Vector2(3.0 if side == "Right" else -6.0, 0.0)
		down[side] = true
		_act_basis.erase(side)
		_act_z.erase(side)
		if _foot_world.has(side) and not _skipped and is_inside_tree():
			var w: Vector3 = _foot_world[side]
			var q := _climb_rel(e, w) - Vector2(0.0, _ankle_px(side))
			if absf(q.x) < 22.0 and absf(q.y) < 14.0:
				p = q
				down[side] = _foot_locks.has(side)
				_act_basis[side] = _gp(_b[side + "Foot"]).basis
				_act_z[side] = (w.z - global_position.z) / PX
		at[side] = p
	var lead := Climb.choose_lead(e, at["Right"], bool(down["Right"]), at["Left"], bool(down["Left"]))
	_act_side = [sides[lead], sides[1 - lead]]
	_act = Climb.act(e, at[_act_side[0]], at[_act_side[1]])
	_act_in.clear()
	if not _skipped:
		for key in _track:
			var v: Vector3 = _track[key][1]
			var vel := Vector2(v.x * e.dir, v.y) / PX
			if key == "Hips":
				var off := _climb_rel(e, _track[key][0]) - Vector2(float(_act.hip[0][1]), float(_act.hip[0][2]))
				if off.length() < 24.0:                          # dalej: pobudka w innym miejscu, ruch zaczyna się od tabeli
					_act_in[key] = [off, vel]
			elif _act_basis.has(key) and not bool(down[key]):
				_act_in[key] = [Vector2.ZERO, vel]                # stopa w kroku dobiega jeszcze kawałek; stojąca nie drgnie
	_act_cue = 0
	climbs_seen += 1
	_climb_cut(XF_T)
	_foot_locks.clear()
	_steps.clear()
	_foot_ease.clear()

## Przejście z bieżącej pozy w ruch po krawędzi i z powrotem: tułów i dłonie.
func _climb_cut(dur: float) -> void:
	_start_blend(dur)
	_hand_from.clear()
	_hand_t = INF
	_hand_len = dur
	if _skipped or _last_p.is_empty():
		return
	for side in ["Right", "Left"]:
		_hand_from[side] = _gp(_b[side + "Hand"]).origin - _gp(_b[side + "Arm"]).origin
	_hand_t = 0.0

## Cel dłoni `t` (układ szkieletu) w przejściu `_climb_cut`: od pozycji względem barku z chwili wejścia. Wolna ręka marszu liczy się od
## barku na jego zwykłej wysokości, więc póki ciało jest jeszcze nisko, jej cel schodzi z barkiem — nie zostaje w powietrzu nad głową.
func _hand_blend(side: String, t: Vector3, free: bool) -> Vector3:
	if _hand_t >= _hand_len or not _hand_from.has(side):
		return t
	var k := smoothstep(0.0, _hand_len, _hand_t)
	var at := _gp(_b[side + "Arm"]).origin
	if free:
		t = (at + t - _sk.get_bone_global_rest(_b[side + "Arm"]).origin).lerp(t, k)
	return (at + (_hand_from[side] as Vector3)).lerp(t, k)

func _climb_end() -> void:
	var crouch := _act.end_crouch
	_act = null
	_climb_cut(0.30 if crouch else 0.20)
	if _skipped or _edge == null:
		return
	# stopy stoją tam, gdzie je postawił; faza chodu od nogi, która stoi z przodu (w klipie lewa staje na początku cyklu, prawa w połowie)
	var front := ""
	var ahead := -INF
	for side in _act_side:
		if _foot_world.has(side):
			if _climb_rel(_edge, _foot_world[side]).y - _ankle_px(side) > _edge.h + 1.0:
				_steps[side] = [_foot_world[side], 0.0, 0.0]               # jeszcze w powietrzu: dochodzi do celu klipu z tego miejsca
				continue
			_foot_locks[side] = _foot_world[side]
			var x := (float((_foot_world[side] as Vector3).x) - global_position.x) / PX * _edge.dir
			if x > ahead:
				ahead = x
				front = side
	if front != "":
		var cyc := maxf(_cycle_px, 20.0)
		_phase = TAU * (clampf((CLIMB_CONTACT * cyc - ahead) / cyc, 0.02, 0.40) + (0.0 if front == "Left" else 0.5))
	_step_seen = false

const CLIMB_CONTACT := 0.27                  ## ułamek drogi cyklu: o tyle przed biodrami klip stawia stopę

## Kanały tułowia z tabeli bioder (`Act.hip`): biodra w punkcie świata, pochylenie, głowa i barki. Nadpisuje pozę bazową; reakcje dochodzą po niej.
func _climb_pose(p: Dictionary) -> void:
	var hip: Array = _act.hip
	var g := _sk.global_transform
	var cur := g * (_gp(_b["Hips"]).origin + Vector3(0.0, _crise, 0.0))          # klip chodu gaśnie jeszcze 0,25 s i też przesuwa biodra
	var run := _climb_settle("Hips", _act_t, CLIMB_SETTLE.x)
	var want := _climb_world(_edge, Climb.curve(hip, 1, _act_t) + run.x, Climb.curve(hip, 2, _act_t) + run.y, 0.0)
	var d := g.basis.inverse() * Vector3(want.x - cur.x, want.y - cur.y, 0.0)
	p["shift"] = d.x
	p["drop"] = -d.y
	p["sway"] = d.z
	p["bob"] = 0.0
	p["lean"] = Climb.curve(hip, 3, _act_t)
	p["hk"] = Climb.curve(hip, 4, _act_t)
	p["chest_yaw"] = Climb.curve(hip, 5, _act_t) * (1.0 if _act_side[1] == "Right" else -1.0)
	p["pelvis_yaw"] = 0.0
	p["roll"] = 0.0
	p["head_roll"] = 0.0

## Nogi i ręce w ruchu po krawędzi (IK do tabel `Act.foot` i `Act.hand`).
func _climb_limbs(p: Dictionary) -> void:
	_hip_lower = 0.0
	var g := _sk.global_transform
	var inv := g.affine_inverse()
	var px := PX / _scale                                             # m modelu na px świata
	var hips := _climb_rel(_edge, g * _gp(_b["Hips"]).origin)
	for i in 2:
		var side: String = _act_side[i]
		var sg := 1.0 if side == "Right" else -1.0
		var foot: int = _b[side + "Foot"]
		var keys: Array = _act.foot[i]
		var run := _climb_settle(side, _act_t, CLIMB_SETTLE.y)
		var x := Climb.curve(keys, 1, _act_t) + run.x
		var h := maxf(Climb.curve(keys, 2, _act_t) + run.y, minf(Climb.curve(keys, 2, _act_t), 0.0))
		var pitch := Climb.curve(keys, 3, _act_t)
		var rest := _sk.get_bone_global_rest(foot)
		var ankle := _ankle_px(side)
		var z_rest := rest.origin.z * _scale / PX * _edge.dir
		var moved := smoothstep(1.0, 9.0, Vector2(x - float(keys[0][1]), h - float(keys[0][2])).length())
		var z := lerpf(float(_act_z.get(side, z_rest)), z_rest, moved)
		var target := inv * _climb_world(_edge, x, h + ankle, z)
		var la: float = _leg_len[side][0]
		var lb: float = _leg_len[side][1]
		var hip := _gp(_b[side + "UpLeg"]).origin
		var reach := (la + lb) * 0.985
		if hip.distance_to(target) > reach and pitch > -1.0:
			# podpora za daleko: pięta podnosi się nad palcami, ciało przetacza się nad nimi
			var arm := Vector3(-CLIMB_BALL * px, ankle * px, 0.0)
			var ball := target - Basis(Vector3.BACK, -deg_to_rad(pitch)) * arm
			var lo := pitch
			# najdalej do kąta, przy którym kostka leży na linii palce–biodro: dalej znów się od biodra oddala (stopa przed biodrem)
			var best := rad_to_deg(angle_difference(Vector2(hip.x - ball.x, hip.y - ball.y).angle(), Vector2(arm.x, arm.y).angle()))
			var hi := clampf(best, pitch, maxf(CLIMB_ROLL, pitch))
			for it in 6:
				var mid := (lo + hi) * 0.5
				if hip.distance_to(ball + Basis(Vector3.BACK, -deg_to_rad(mid)) * arm) > reach:
					lo = mid
				else:
					hi = mid
			pitch = hi
			target = ball + Basis(Vector3.BACK, -deg_to_rad(hi)) * arm
		var fb := Basis(Vector3.BACK, -deg_to_rad(pitch)) * rest.basis
		if _act_basis.has(side) and _act_t < 0.14:
			fb = (_act_basis[side] as Basis).orthonormalized().slerp(fb.orthonormalized(), smoothstep(0.0, 0.14, _act_t))
		var squat := smoothstep(CLIMB_KNEE.x, CLIMB_KNEE.y, 32.0 - (hips.y - h))
		# kolano w przód względem osi biodro–stopa (stopa przed biodrem: w górę), w przysiadzie także na bok
		var axis := Vector2(target.x - hip.x, target.y - hip.y).normalized()
		var pole := Vector3(-axis.y, axis.x, sg * 0.75 * squat)
		_two_bone(_b[side + "UpLeg"], _b[side + "Leg"], foot, la, lb, target, pole)
		_set_global_basis(foot, fb)
		_foot_world[side] = g * _gp(foot).origin
	var grip := 0.0
	for i in 2:
		var side: String = _act_side[1 - i]                              # pierwsza dłoń po stronie nogi tylnej
		var sg := 1.0 if side == "Right" else -1.0
		var keys: Array = _act.hand[i]
		var k := Climb.curve(keys, 1, _act_t)
		var shoulder := _gp(_b[side + "Arm"]).origin
		var free := Vector3(shoulder.x + Climb.curve(keys, 4, _act_t) * px, shoulder.y + Climb.curve(keys, 5, _act_t) * px, sg * CLIMB_FREE_Z)
		var held := inv * _climb_world(_edge, Climb.curve(keys, 2, _act_t), Climb.curve(keys, 3, _act_t), sg * _edge.dir * _act.hand_z)
		var target := _hand_blend(side, free.lerp(held, k), false)
		var up := smoothstep(-2.0 * px, 10.0 * px, target.y - shoulder.y)
		var pole := Vector3(-0.4, -0.5, sg * 0.8).lerp(Vector3(-0.35, 0.55, sg * 0.8), k * (1.0 - up)).lerp(Vector3(0.1, -0.35, sg * 0.9), up)
		if _b.has(side + "Shoulder"):
			_rot_world(_b[side + "Shoulder"], Vector3.RIGHT, -sg * deg_to_rad(14.0) * up)
		_solve_arm(side, target, pole, p, true)
		grip = maxf(grip, k)
		if k > 0.01:
			_climb_palm(side, k, _act.palm[i])
	_grip_w = 0.0 if _act.open else grip

## Dłoń na krawędzi: palce w stronę `to` z tabeli (na krawędzi do przodu i lekko w dół, na murze w górę), a nie wzdłuż przedramienia
## (najkrótszy obrót, najwyżej `k`).
func _climb_palm(side: String, k: float, to: Vector3) -> void:
	var hand: int = _b[side + "Hand"]
	var tip := Vector3.ZERO
	var n := 0
	for c in _sk.get_bone_children(hand):
		tip += _sk.get_bone_rest(c).origin
		n += 1
	if n == 0 or tip.length() < 0.0001:
		return
	var gb := _gp(hand).basis
	var now := (gb * tip).normalized()
	var want := to.normalized()
	if now.dot(want) < -0.95:
		return
	_set_global_basis(hand, Basis(Quaternion.IDENTITY.slerp(Quaternion(now, want), 0.75 * k)) * gb)

## Zdarzenia ruchu po krawędzi dla dźwięku i pyłu (`Act.cues`): kontakt stopy, pazury na krawędzi, odbicie, lądowanie.
func _climb_cues() -> void:
	while _act_cue < _act.cues.size() and _act_t >= float(_act.cues[_act_cue][0]):
		var c: Array = _act.cues[_act_cue]
		_act_cue += 1
		var at := _climb_world(_edge, float(c[2]), float(c[3]), 0.0)
		var ev := {"ev": "climb", "cue": String(c[1]), "at": Vector2(at.x / PX, -(at.y + climb_sink) / PX), "k": float(c[4]) * _climb_k, "seen": _veil_sh if _veiled else 1.0}
		if _edge.walled() and String(c[1]) in STONE_CUES:
			ev.merge({"k": float(c[4]), "seen": 1.0, "air": _edge.air()}, true)      # mur pęka i pyli także wtedy, gdy ciała jeszcze nie widać
		_push_fx(ev)

## Zdarzenia reakcji Stalkera z kontraktu widoku (SPEC `react`, opis przy STALKER_COWER).
func _react_info(info: Dictionary) -> void:
	var s := int(info.get("st", -1))
	if s == STALKER_COWER and _st_seen >= 0 and _st_seen != STALKER_COWER and not _dead:
		cowers += 1
		trigger("attack", COWERS[0 if _face >= 0.0 else 1])
		_cower_prev = -1.0
	elif s != STALKER_COWER and _st_seen == STALKER_COWER and _clip == "attack" and _motion_name in COWERS:
		# wstaje wcześniej, niż kończy się klip (u klienta początek dochodzi z opóźnieniem): od razu ruch, z przejściem z ostatniej pozy
		_start_blend(COWER_OUT)
		_clip = ""
		_motion_weight = 0.0
	if s >= 0:
		_st_seen = s
	_st_now = s
	var l := int(info.get("lit_seq", -1))
	if _lit_seen >= 0 and l > _lit_seen and not _dead:
		lit_jerks += 1
		_lit_t = 0.0
		var lk: Vector3 = info.get("look", Vector3.ZERO)
		_lit_dir = Vector2(lk.x, lk.y) if lk.z > 0.5 else Vector2.ZERO
	if l >= 0:
		_lit_seen = l
	var b := int(info.get("bait_seq", -1))
	if _bait_seen >= 0 and b > _bait_seen and not _dead:
		bait_flinches += 1
		trigger("attack", "bait")
	if b >= 0:
		_bait_seen = b
	var sm := int(info.get("smash_seq", -1))
	if _smash_seen >= 0 and sm > _smash_seen and s == STALKER_SMASH and not _dead:
		smashes += 1
		var clip := String(SMASH_CLIPS[clampi(int(info.get("smash_move", 0)), 0, SMASH_CLIPS.size() - 1)])
		trigger("attack", clip + "_l" if sm % 2 == 1 and Motion.MIRRORS.has(clip + "_l") else clip)
		_clip_t = clampf(float(info.get("smash_age", 0.0)), 0.0, SMASH_HIT)
		_smash_prev = -1.0
	if sm >= 0:
		_smash_seen = sm
	_smash_look = float((info.get("look", Vector3.ZERO) as Vector3).x) if s == STALKER_SMASH else 0.0
	_smash_ram = int(info.get("smash_move", 0)) == 2
	_press_on = bool(info.get("slow", false))
	_press_full = bool(info.get("pressed", false))
	var hf := float(info.get("hit_from", 0))
	if hf != 0.0:
		_press_side = signf(hf) * (1.0 if _face >= 0.0 else -1.0)

## Dźwięk i drzazgi ciosu w barykadę (ST2.6) z zegara gestu: świst w zamachu, uderzenie w chwili ciosu serwera — punkt na licu desek
## (`look` w SMASH celuje w środek przegrody). Samą przegrodę (stuk, kurz, spadające deski) robi breakable.gd.
func _smash_cues() -> void:
	var t := _clip_t if _clip == "attack" and (_motion_name in SMASH_CLIPS or Motion.MIRRORS.has(_motion_name)) else -1.0
	for cue: Array in [["swing", SMASH_SWING], ["hit", SMASH_HIT]]:
		if t >= float(cue[1]) and _smash_prev < float(cue[1]):
			var side := 1.0 if _face >= 0.0 else -1.0
			var reach := absf(_smash_look) - 1.5 if _smash_look != 0.0 else 13.5
			_push_fx({"ev": "rend", "cue": cue[0], "at": Vector2(side * reach, -SMASH_Y), "ram": _motion_name.begins_with("ram"),
				"seen": _veil_sh if _veiled else 1.0})
	_smash_prev = t

## Uderzenia klęknięcia (ST3.5) z zegara gestu: kolano od strony kamery, potem pazury drugiej ręki — pył i dźwięk w miejscu styku.
func _cower_cues() -> void:
	var t := _clip_t if _clip == "attack" and _motion_name in COWERS else -1.0
	var h := _sk.get_bone_global_rest(_b["Hips"]).origin.y * _scale / PX if t >= 0.0 else 0.0
	for c: Array in COWER_CUES:
		if t >= float(c[0]) and _cower_prev < float(c[0]):
			_push_fx({"ev": "climb", "cue": c[1], "at": Vector2((1.0 if _face >= 0.0 else -1.0) * float(c[2]) * h, 0.0), "k": c[3], "seen": _veil_sh if _veiled else 1.0})
	_cower_prev = t

## 0..1: serie krótkich wdechów (SNIFF_PULSE); wdech wchodzi szybko, a puszcza wolniej.
func _sniff_pulse() -> float:
	if _sniff_t < SNIFF_LAG:
		return 0.0
	var u := fposmod(_sniff_t - SNIFF_LAG, SNIFF_PULSE.z)
	if u >= SNIFF_PULSE.x * SNIFF_PULSE.y:
		return 0.0
	var k := fposmod(u, SNIFF_PULSE.x) / SNIFF_PULSE.x
	return smoothstep(0.0, 0.35, k) * (1.0 - smoothstep(0.45, 1.0, k))

## 0..1: wdech nosem w nasłuchu (ST6.1); w szczycie głowa mija pion.
func _scent_pulse() -> float:
	var k := fposmod(_lt() + SCENT_T * 0.5, LISTEN_PERIOD * 0.5) / SCENT_T
	return smoothstep(0.0, 0.4, k) * (1.0 - smoothstep(0.6, 1.0, k)) if k < 1.0 else 0.0

## Węszenie w dźwięku (ST6.1) z tego samego zegara co ruch głowy, więc idzie także poza kadrem: seria krótkich wdechów na przystanku
## w szukaniu (`k` 0) i nad obwąchiwanym graczem (`k` 1), a w nasłuchu jeden długi wdech co pół cyklu przechylania głowy (`air`).
func _sniff_cues() -> void:
	var n := floori((_sniff_t - SNIFF_LAG) / SNIFF_PULSE.z) if _sniff_w > 0.0 else -1
	if n > _sniff_n and (_st_now == STALKER_SNIFF or _st_now == STALKER_SEARCH):
		_push_fx({"ev": "sniff", "air": false, "k": 1.0 if _st_now == STALKER_SNIFF else 0.0})
	_sniff_n = n
	var m := floori((_lt() + SCENT_T * 0.5) / (LISTEN_PERIOD * 0.5))
	if m > _scent_n and _scent_w > 0.5 and _st_now == STALKER_LISTEN:
		_push_fx({"ev": "sniff", "air": true, "k": 0.0})
	_scent_n = m

## Przeciska się pod skałą (ST6.1): tarcie przy wejściu pod niski strop i dalej co RUB_LONG s, tylko w marszu. Strop bierze z kafli mapy,
## nie z pozy, bo poza kadrem szkielet stoi. Krawędzie, wyjście z muru i wejście w niego mają własne dźwięki.
func _rub_cue(delta: float, moving: bool) -> void:
	_rub_t += delta
	if not moving or _act != null or not cells.is_valid() or not is_inside_tree():
		return
	var feet := Vector2(global_position.x, -global_position.y) / PX
	for h: float in RUB_AT:
		var r := floori((feet.y - h) / 16.0)
		if float(cells.call(floori(feet.x / 16.0), r)) < 1.0:
			continue
		if _rub_t >= (RUB_GAP if _rub_new else float(RUB_LONG[_rub_n % RUB_LONG.size()])):
			_rub_n += 0 if _rub_new else 1
			_rub_new = false
			_rub_t = 0.0
			_push_fx({"ev": "squeeze", "at": Vector2(0.0, 16.0 * (r + 1) - feet.y + 1.0), "seen": _veil_sh if _veiled else 1.0})      # tuż pod skałą
		return
	_rub_new = true

func _react_step(delta: float, standing: bool) -> void:
	_lit_t += delta
	var press := (1.0 if _press_full else PRESS_SLOW) if _press_on and not _dead else 0.0
	_press_w = move_toward(_press_w, press, delta / PRESS_IN)
	var near := _smash_look != 0.0 and absf(_smash_look) < SMASH_NEAR
	_smash_w = move_toward(_smash_w, 1.0 if near and standing and not _dead else 0.0, delta / SMASH_IN)

func _react_reset() -> void:
	_st_seen = -1
	_lit_seen = -1
	_bait_seen = -1
	_smash_seen = -1
	_st_now = -1
	_lit_t = INF
	_press_on = false
	_press_full = false
	_press_w = 0.0
	_smash_w = 0.0
	_sniff_w = 0.0
	_sniff_t = 0.0
	_sniff_n = -1
	_scent_w = 0.0
	_rub_t = INF
	_rub_n = 0
	_rub_new = true
	_gaze_w = 0.0
	_lurk_w = 0.0
	_cower_prev = -1.0

## 0..1: szarpnięcie na światło — skok w 0,06 s, potem wygasa do LIT_JERK_T.
func _lit_jerk() -> float:
	if _lit_t >= LIT_JERK_T:
		return 0.0
	return smoothstep(0.0, 0.06, _lit_t) * (1.0 - smoothstep(0.12, LIT_JERK_T, _lit_t))

## 0..1: oczy na pełnej jasności po przestawieniu na świecącego (ST1.3), w ostatnich 40% czasu gasną do zwykłej jasności.
func _eye_flash() -> float:
	return 1.0 - smoothstep(LIT_FLASH * 0.6, LIT_FLASH, _lit_t) if _lit_t < LIT_FLASH else 0.0

## Siła reakcji: w zapowiedzi i w ciosie połowa (HIT_WINDUP_K), w geście (odrzut, wabik) poza naparcia ustępuje gestowi.
func _react_k() -> float:
	return HIT_WINDUP_K if _prev_anim == "windup" or (_clip == "attack" and not _motion_name in GESTURES) else 1.0

func _gesture_w() -> float:
	return _motion_weight if _clip == "attack" and _motion_name in GESTURES else 0.0

## Addytywne pozy reakcji Stalkera na pozie z klipów (`_pose_biped`): naparcie pod ogniem (ST1.1) i odchylenie od światła (ST1.3).
## Dłoń osłony to ta bliżej kamery (przy zwrocie przechodzi płynnie z jednej na drugą); strzelec z tyłu — sama głowa w dół, bez osłony.
func _react_pose(p: Dictionary) -> void:
	var k := _react_k()
	var h := _sk.get_bone_global_rest(_b["Hips"]).origin.y
	if _smash_w > 0.001:
		# postawa pod barykadą (ST2.6): rozkrok i ugięte kolana przez cały czas bicia, a między ciosami pazury w deskach (gest ma własne dłonie)
		var sw := smoothstep(0.0, 1.0, _smash_w)
		p["fR"] = (p["fR"] as Vector3) + Vector3(SMASH_FEET.x * h * sw, 0.0, 0.0)
		p["fL"] = (p["fL"] as Vector3) + Vector3(SMASH_FEET.y * h * sw, 0.0, 0.0)
		p["drop"] = float(p["drop"]) + SMASH_FEET.z * h * sw
		var hw := sw * (1.0 - _gesture_w())
		if hw > 0.001:
			p["lean"] = lerpf(float(p["lean"]), SMASH_LEAN.y if _smash_ram else SMASH_LEAN.x, hw)
			p["shift"] = lerpf(float(p["shift"]), -SMASH_BACK * h, hw)
		if not _smash_ram and hw > 0.001:
			p["hR"] = (p["hR"] as Vector3).lerp(Vector3(_x0, 0.0, 0.0) + SMASH_HANDS * h, hw)
			p["hL"] = (p["hL"] as Vector3).lerp(Vector3(_x0, 0.0, 0.0) + SMASH_HANDS * Vector3(1.0, 1.0, -1.0) * h, hw)
			p["wristR"] = lerpf(float(p["wristR"]), -20.0, hw)
			p["wristL"] = lerpf(float(p["wristL"]), -20.0, hw)
	var pw := _press_w * k * (1.0 - _gesture_w())
	if pw > 0.001:
		p["lean"] = float(p["lean"]) + PRESS_LEAN * pw
		var guard_w := pw * (1.0 if _press_side >= 0.0 else 0.35)
		var near_r := smoothstep(-1.0, 1.0, _cam_c)                    # +1: prawa dłoń przy kamerze (szkielet +z → kamera)
		for hand in ["hR", "hL"]:
			var wh := guard_w * (near_r if hand == "hR" else 1.0 - near_r)
			if wh > 0.001:
				var g := Vector3(_x0, 0.0, 0.0) + Vector3(PRESS_GUARD.x, PRESS_GUARD.y, PRESS_GUARD.z * (1.0 if hand == "hR" else -1.0)) * h
				p[hand] = (p[hand] as Vector3).lerp(g, wh)
				var wk := "wristR" if hand == "hR" else "wristL"
				p[wk] = float(p[wk]) - 24.0 * wh
	var lj := _lit_jerk() * k
	if lj > 0.001:
		p["lean"] = float(p["lean"]) - LIT_LEAN * lj
		for hand in ["hR", "hL"]:
			var v: Vector3 = p[hand]
			p[hand] = v + Vector3(-0.06, 0.14, 0.10 * signf(v.z)) * h * lj      # ręce w górę i na boki: zryw, nie cofnięcie
	if _sniff_w > 0.001:
		# węszenie (ST3.3–ST3.4): tułów nad obwąchiwanego, ręce cofnięte, stopy w rozkroku; głowę ku niemu prowadzi `_turn_head`
		var sn := smoothstep(0.0, 1.0, _sniff_w)
		p["lean"] = float(p["lean"]) + (SNIFF_LEAN - 2.0 * _sniff_pulse()) * sn
		p["drop"] = float(p["drop"]) + SNIFF_DROP * h * sn
		p["hk"] = lerpf(float(p["hk"]), 1.0, sn)
		p["fR"] = (p["fR"] as Vector3) + Vector3(-0.10 * h * sn, 0.0, 0.0)
		p["fL"] = (p["fL"] as Vector3) + Vector3(0.14 * h * sn, 0.0, 0.0)
		for hand in ["hR", "hL"]:
			var v: Vector3 = p[hand]
			p[hand] = v + Vector3(SNIFF_HANDS.x, SNIFF_HANDS.y, SNIFF_HANDS.z * signf(v.z)) * h * sn
	if _clip == "attack" and _motion_name in COWERS:
		# drży z napięcia, odkąd pazury wbiły się w ziemię, aż podniesie głowę
		var sh := smoothstep(0.35, 0.5, _clip_t) * (1.0 - smoothstep(1.05, 1.25, _clip_t)) * _motion_weight
		var tr := sin(TAU * COWER_SHAKE.z * _clip_t) * (0.7 + 0.3 * sin(_clip_t * 31.0))
		p["lean"] = float(p["lean"]) + COWER_SHAKE.x * tr * sh
		var up := "hR" if _motion_name == "cower" else "hL"
		p[up] = (p[up] as Vector3) + Vector3(0.4, 1.0, 0.0) * COWER_SHAKE.y * h * tr * sh

## Kości reakcji (`_apply_biped`, po nasłuchu): głowa w dół pod ogniem, szarpnięcie głowy ku źródłu światła, barki na kolanach i we wdechu.
func _react_bones() -> void:
	var k := _react_k()
	var pw := _press_w * k * (1.0 - _gesture_w())
	if pw > 0.001:
		_rot_world(_b["Head"], Vector3.BACK, -deg_to_rad(PRESS_HEAD) * pw)
	var lj := _lit_jerk() * k
	if lj > 0.001 and _lit_dir != Vector2.ZERO:
		var head := _gp(_b["Head"]).origin
		var feet_px := ((_sk.global_transform * head).y - global_position.y) / PX if is_inside_tree() else head.y * _scale / PX     # głowa nad stopami (px)
		var dx := _lit_dir.x * (1.0 if _face >= 0.0 else -1.0)            # + przed twarzą
		var dy := _lit_dir.y + feet_px                                     # + źródło niżej niż głowa
		var pitch := clampf(rad_to_deg(atan2(dy, maxf(absf(dx), 1.0))), -LIT_PITCH_MAX, LIT_PITCH_MAX)
		_rot_world(_b["Head"], Vector3.BACK, -deg_to_rad(pitch) * lj)
		if dx < 0.0:
			_rot_world(_b["Head"], Vector3.UP, -deg_to_rad(LIT_BACK_YAW) * _cam_c * lj)      # za plecami: przez bark ku kamerze
	var neck := LURK_NECK * _lurk_k() + SNIFF_NECK * smoothstep(0.0, 1.0, _sniff_w)
	if neck > 0.01:
		_rot_world(_b["Neck"], Vector3.BACK, -deg_to_rad(neck))          # szyja wysunięta; twarz i tak trzyma cel (`_gaze_head`)
	var shrug := SNIFF_SHRUG * _sniff_w * _sniff_pulse() + SCENT_SHRUG * _scent_w * _scent_pulse()
	if _clip == "attack" and _motion_name in COWERS:
		shrug += COWER_SHRUG * _motion_weight * smoothstep(0.05, 0.25, _clip_t) * (1.0 - smoothstep(1.45, 1.75, _clip_t))
	if shrug > 0.0001:
		for side in ["Left", "Right"]:
			if _b.has(side + "Shoulder"):
				_rot_world(_b[side + "Shoulder"], Vector3.RIGHT, (shrug if side == "Left" else -shrug))

## Zdrowie z kontraktu widoku (rany Wołka, V1): rany rosną, gdy spada, a poniżej `low` zaczyna się zadyszka.
func _set_hp_frac(f: float) -> void:
	f = clampf(f, 0.0, 1.0)
	if absf(f - _hp_frac) < 0.0001:
		return
	var cfg: Dictionary = _spec.get("wounds", {})
	if f >= 1.0 and not _dead and cfg.get("skinned", false) and _resets < 0:      # kto ma licznik restartów (Kapłan), tego czyści `motion_context`
		_clear_pins()                         # żywy z pełnym zdrowiem to restart misji (enemy.gd `reset_enemy`): zaczyna bez ran
	_hp_frac = f
	var low: Array = cfg.get("low", [0.0, 0.0])
	low_hp = 1.0 - smoothstep(float(low[0]), float(low[1]), f) if float(low[1]) > float(low[0]) else 0.0
	for m in _mats:
		(m as ShaderMaterial).set_shader_parameter("wound_grow", 1.0 + float(cfg.get("grow", 0.0)) * (1.0 - f))

## Krew z pyska po ugryzieniu. Jedzący przy zwłokach dostaje swoją od nowa w `_gore_update`.
func _clean_maw() -> void:
	if _maw > 0:
		_maw = 0
		for m in _mats:
			(m as ShaderMaterial).set_shader_parameter("gore", Vector4.ZERO)

## Rany w UV (Wołek, Stalker) razem ze strużkami i rozrostem od ubytku zdrowia.
func _clear_wounds() -> void:
	if _wounds.is_empty() and _hp_frac >= 1.0:
		return
	_set_hp_frac(1.0)                              # także `wound_grow`: bez tego pierwsza rana po restarcie była od razu tak duża jak przed śmiercią
	_wounds.clear()
	_wound_dirs.clear()
	_wound_full.clear()
	_wound_age.clear()
	_wound_run0.clear()
	_drip_grow = false
	_wound_ring = 0
	_push_wounds()

func _clear_pins() -> void:
	if _pins != null:
		_pins.clear(_wound_mats)
		_pin_skin.clear()
	_late_due = {}
	_wound_due = {}
	if _mole != null:
		_mole.chips.clear()
		_mole.push(_sk, _plate_mats)

## Rana w punkcie trafienia `at` (px świata względem stóp, `hit_at` z serwera). Zwraca, czy znalazła skórę.
## `zone` i `from_side` jak w `hit`; `from_side` liczy się tylko z SPEC `wounds.skull`.
## `shot`: kula z serwera, a nie dokładny punkt (SPEC `wounds.core`): z miejsc obok wygrywa to, które widać z kamery (`_core_seen`).
func add_wound(at: Vector2, zone := 0, from_side := 0.0, shot := false) -> bool:
	var cfg: Dictionary = _spec.get("wounds", {})
	var core: bool = shot and cfg.has("core") and (not zone & HIT_HEAD or bool(cfg.get("skull_seen", false)))      # `skull_seen`: także na głowie miejsce widoczne z kamery
	if cfg.is_empty() or _mesh == null or _sk == null:
		return false
	if _vein_rig != null and float(_vein_info.get("sink", 0.0)) > 0.05:
		return false                                 # Żyła w ziemi: punkt trafienia liczy się od stóp, a model jest niżej
	var data := _wound_data()
	if data.is_empty():
		return false
	var me := global_transform if is_inside_tree() else transform      # poza drzewem (narzędzia) — układ rodzica
	var part: Array = []                           # miękkie miejsce Łupacza: rana tylko na tych kościach, bo łapy i bark wiszą bliżej kamery
	var on_back := _mole_sp == EnemyDefs.Mole.SP_BELLY       # stan z tej klatki: klip bywa o klatkę spóźniony, a poza kadrem stary
	if cfg.has("belly") and zone & HIT_BELLY and not on_back and (is_finite(_motion_remaining) or _burrow_clip == "attack"):
		part = ["Hips", "Spine", "Chest"]          # zamach: lufa jest na wysokości łba, a odsłonięty i widoczny także na zwłokach jest brzuch pod nim
		at.y = maxf(at.y, -float(cfg["belly"]))
	elif cfg.has("belly") and zone & HIT_BELLY and not on_back:
		part = ["Head", "Neck"]                    # po uniku: wychylony łeb sięga przed strefę trafień, na której kula się zatrzymała
	if cfg.has("bare") and _shell != 7 and not zone & (HIT_HEAD | HIT_BELLY) and -at.y > float(cfg["bare"]):
		at.y = -float(cfg["bare"])                   # kula doszła do bryły, której już nie ma: rana na odartym boku, a nie na samej krawędzi grzbietu, której kamera nie widzi
	var hit_w := me.origin + Vector3(at.x * WOUND_IN * PX, -at.y * PX, 0.0)
	if part.has("Head"):
		hit_w = me * _transform_under(_sk, self) * _gp(_sk.find_bone("Head")).origin
	var only := -1                                 # sama kość głowy: obok czaszki bliżej kamery bywa kark i ręka
	if zone & HIT_HEAD and cfg.has("skull"):
		only = _b["Head"]
		hit_w = _skull_spot(data, hit_w, from_side, float(cfg["skull"]))
	var toward := Vector3.BACK                     # kamera patrzy wzdłuż −z świata
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null and cam.global_position.distance_to(hit_w) > 0.5:
		toward = (cam.global_position - hit_w).normalized()
	# Komplet ran: szukanie skóry (kilka ms na kulę) nic już nie da. Ostatnie miejsce czeka na czaszkę, żeby trafienie w głowę zostawiło ślad także pod koniec walki.
	if _pins != null and bool(cfg.get("near", false)) and _pins.count() >= _pins.shots() - int(only < 0 and not _pins.has_bone(_b["Head"])):
		_pins.deepen_near(_sk, hit_w, toward)
		wounds_added += 1
		return true
	var to_w := me * _transform_under(_sk, self)
	var soft := _skin_spot(data["soft"], hit_w, toward, to_w, zone & HIT_HEAD != 0) if data.has("soft") else {}
	var best := -INF
	var uv := Vector2(-1.0, -1.0)
	var best_bone := -1
	var best_surf := 0                             # powierzchnia wybranej próbki: 0 ciało, 1–3 mięso po płycie Łupacza
	var best_v := -1                               # numer wierzchołka: UV się powtarza (rzeznik.glb: 10 próbek ma bliźniaka do 2,3 m dalej)
	var best_at := Vector3.ZERO
	var tight := float(cfg.get("tight", 4.0))      # kara za odległość od promienia: Ślepiec ma ręce daleko przed tułowiem, przy 4 rana z brzucha uciekała na przedramię
	var arms: float = float(cfg.get("arms", 0.0)) * PX     # w tej odległości od promienia skóra tułowia wygrywa z ręką, która wisi przed nim
	var on_body := false
	var flex: Array = data.get("flex", [])         # skóra niesiona przez kilka kości (`flexed`): sama najcięższa kość myli się w rozkroku o pół metra
	var reach := WOUND_LAT if flex.is_empty() else WOUND_FLEX
	var slots: Array[Transform3D] = []
	if not flex.is_empty():
		for b: Array in data["slots"]:
			slots.append(to_w * _gp(int(b[0])) * (b[1] as Transform3D))
	var front := {}                                # `core`: najbliższa kamery próbka skóry w każdym oczku siatki wokół trafienia
	var last := -1
	var bone_w := Transform3D.IDENTITY
	var bn := -1
	var best_rest := Transform3D.IDENTITY          # siatka w spoczynku → świat dla kości wybranej próbki (kierunek „w dół” dla spływu)
	var skinned: bool = cfg.get("skinned", false)
	var exact := []                                # `face`: skóra trójkąta w miejscu, w które weszła kula (jak `_skin_sample`), a nie najbliższy wierzchołek
	var picks := []                                # `skinned`: najlepsza próbka każdej kości [kość, wierzchołek]
	if not soft.is_empty():
		uv = soft["uv"]
		best_bone = int((soft["skin"] as Array)[0][0])
		best_at = soft["at"]
	for bind in _skin_binds(data) if soft.is_empty() else []:
		bn += 1
		if int(bind[10]) > 0 and _shell & (1 << (int(bind[10]) - 1)):
			continue                                 # cała płyta Łupacza: rana idzie w ciało obok, nigdy w kamień
		var bi := int(bind[0])
		if only >= 0 and bi != only and bi != _chin or not part.is_empty() and not _sk.get_bone_name(bi) in part:
			continue                                 # obok łeb, łapa albo bark
		if bi != last:
			last = bi
			bone_w = to_w * _gp(bi)
		var xf := bone_w * (bind[1] as Transform3D)
		var c := xf * (bind[4] as Vector3)
		var dc := c - hit_w
		if core and not (flex[bn][bind[8]] as Array).is_empty():
			var by: Array = flex[bn][bind[8]]
			dc = -hit_w
			for k in range(1, by.size(), 3):
				dc += slots[int(by[k])] * (by[k + 1] as Vector3) * float(by[k + 2])
		dc -= toward * dc.dot(toward)
		var wide := float(bind[5]) * _scale
		if dc.length() > (CORE_WIN.x if core else reach) + wide or (core and absf(dc.y) > CORE_WIN.y + wide):
			continue                                 # cała grupa próbek tej kości daleko od promienia
		var arm := arms > 0.0 and only < 0 and _is_forearm(bi)
		if arm and on_body and not core:
			continue
		var pts: PackedVector3Array = xf * (bind[2] as PackedVector3Array)
		var uvs: PackedVector2Array = bind[3]
		var facing := PackedVector3Array()
		if core:
			facing = Transform3D(xf.basis, Vector3.ZERO) * (bind[9] as PackedVector3Array)
		if skinned:
			best = -INF
			best_v = -1
		for j in pts.size():
			if core and facing[j].dot(toward) < CORE_FACE * _scale:
				continue                               # tył ciała
			var d := pts[j] - hit_w
			var along := d.dot(toward)
			var lat := (d - toward * along).length()
			if lat > reach:
				continue
			if not flex.is_empty():
				var by: Array = flex[bn][j]
				if core and absf(d.y) - (0.0 if by.is_empty() else float(by[0])) > CORE_WIN.y:
					continue
				if not by.is_empty():
					var err: float = by[0]                 # najdalej tak daleko od miejsca liczonego jedną kością; bez szans na wygraną nie liczymy
					if only >= 0 and err > 0.4 * WOUND_FLEX:
						continue                             # skóra, którą głowa dzieli z karkiem (waga < 0,6), to już nie czaszka
					if lat - err > (CORE_WIN.x if core else WOUND_LAT) or (not core and along + err - tight * maxf(lat - err, 0.0) <= best and (on_body or arm or lat - err > arms)):
						continue
					d = -hit_w
					for k in range(1, by.size(), 3):
						d += slots[int(by[k])] * (by[k + 1] as Vector3) * float(by[k + 2])
					along = d.dot(toward)
					lat = (d - toward * along).length()
			if lat > (CORE_WIN.x if core else WOUND_LAT):
				continue
			if core:
				var cell := Vector2i(roundi(d.x / (CORE_CELL * PX)), roundi(d.y / (CORE_CELL * PX)))
				if not front.has(cell) or float(front[cell][0]) < along:
					front[cell] = [along, arm, uvs[j], xf * (bind[6] as Transform3D), bi, pts[j]]
				continue
			if arms > 0.0 and not arm and not on_body and lat <= arms:
				on_body = true
				best = -INF                            # tułów jest na promieniu: ręka z wcześniejszych kości odpada
			var score := along - tight * lat           # najbliżej kamery i promienia: widoczna strona ciała
			if score > best:
				best = score
				uv = uvs[j]
				best_rest = xf * (bind[6] as Transform3D)
				best_bone = bi
				best_surf = int(bind[10])
				best_v = bind[7][j]
				best_at = pts[j]
		if best_v >= 0 and skinned:
			picks.append([bi, best_v])
	if core:
		var seen := _core_seen(front, float(cfg.get("level", 0.9)))      # człowiek jest drobny: brzeg kaptura 6 cm przed twarzą to już zasłona
		if not seen.is_empty():
			uv = seen[2]
			best_rest = seen[3]
			best_bone = seen[4]
			best_at = seen[5]
	if uv.x < 0.0:
		return core and bool(cfg.get("always", false)) and add_wound(at, zone, from_side)      # wąska talia Żercy bywa obok osi kręgosłupa: najbliższa skóra
	if skinned:                                    # jedna kość to przybliżenie: przy barku i łokciu skóra leży do 0,5 m dalej, więc wybiera miejsce z pełnych wag
		best = -INF
		var poses := {}
		var spots := []
		for pick: Array in picks:
			var p := _slot_point(int(pick[1]), data, slots) if cfg.has("face") else to_w * _hull_point(_skin_sample(pick[1], data), poses)
			spots.append(p)
			var d := p - hit_w
			var along := d.dot(toward)
			var score := along - tight * (d - toward * along).length()
			if score > best:
				best = score
				best_bone = pick[0]
				best_v = pick[1]
				best_at = p
		var spot := _face_spot(data, picks, spots, hit_w, toward, slots, float(cfg["face"]) * _scale) if cfg.has("face") else {}
		if spot.is_empty() and cfg.has("face"):    # tor mija siatkę o włos: przez najbliższą próbkę, bo sama bywa z tyłu uda albo na dalekiej nodze
			spot = _face_spot(data, picks, spots, best_at, toward, slots, float(cfg["face"]) * _scale)
		if not spot.is_empty():
			best_v = spot["v"]
			best_bone = spot["bone"]
			best_at = spot["at"]
			exact = spot["by"]
		uv = (data["uv"] as PackedVector2Array)[best_v]
	if _pins != null:
		var spill: Array = cfg["drip"]
		var pick := float(hash([life_seed, kind, _pins.added]) % 1000) / 1000.0
		var run := float(hash([_pins.added, life_seed, "run"]) % 1000) / 1000.0 if cfg.has("vary") else pick      # wielkość i długość strużki osobno: rany nie wyglądają jak stemple
		var hold := _skin_hold(data, uv) if bool(cfg.get("flexed", false)) else (soft["skin"] as Array if not soft.is_empty() else [])
		if not hold.is_empty() and soft.is_empty():
			best_at = _sk.global_transform * BodyWounds.held(_sk, hold)
		var had := _pins.count()
		_pins.hit(_sk, best_bone, best_at, toward, float(cfg["r"]) * (float(cfg.get("skull_r", 1.0)) if only >= 0 else (float(cfg["limb_r"]) if cfg.has("limb_r") and _is_limb(best_bone) else 1.0)) * _scale * (1.0 + float(cfg.get("vary", 0.3)) * (pick - 0.5)), 0.85 + 0.15 * pick, lerpf(float(spill[0]), float(spill[1]), run))
		if _pins.count() > had:
			var plate := best_surf - 1 if best_surf > 0 else _plate_over(data, best_v, float(cfg["r"]) * (1.0 + float(cfg.get("grow", 0.0))))
			if plate >= 0:
				(_pins._list[-1] as Dictionary)["plate"] = plate      # odrośnięta płyta zabiera ją ze sobą
			if best_v >= 0 and data.has("ats"):
				(_pins._list[-1] as Dictionary)["v"] = best_v
				(_pins._list[-1] as Dictionary)["bind"] = (data["bind_of"][best_bone] as Transform3D).basis
		if skinned and _pins.count() > _pin_skin.size():
			_pin_skin.append(_skin_sample(best_v, data) if exact.is_empty() else exact)
		if skinned:
			for w: Dictionary in _pins._list:      # setka kul w te same trzy rany: strużka nie dłuższa niż DRIP_MAX najdłuższej świeżej
				w["to"] = minf(float(w["to"]), float(spill[1]) * DRIP_MAX * float(w["r0"]) / float(w["r"]))
		if not hold.is_empty() and _pins.count() > had:
			_pins.hold(hold)
		wounds_added += 1
		last_wound_uv = uv
		return true
	var r := float(cfg.get("r", 0.03)) * float(data["uv_m"])
	var drip: Array = cfg.get("drip", [])
	wounds_added += 1
	last_wound_uv = uv
	var heals := float(cfg.get("heal", 0.0)) > 0.0
	for i in _wounds.size():
		var w: Vector4 = _wounds[i]
		if Vector2(w.x, w.y).distance_to(uv) < w.z * 0.9:
			var base: Vector4 = _wound_full[i] if heals else w                           # zasklepiająca się rana otwiera się od nowa (ST1.1)
			_wounds[i] = Vector4(base.x, base.y, minf(base.z * 1.12, r * 2.0), minf(base.w + 0.2, 1.0))      # ta sama rana: głębsza i szersza
			_wound_full[i] = _wounds[i]
			_wound_age[i] = 0.0
			var od: Vector4 = _wound_dirs[i]
			if heals:
				od.w = _wound_run0[i]
			if od.w > 0.0:
				var room := _drip_room(data, Vector2(w.x, w.y), Vector2(od.x, od.y), _wounds[i].z * (1.0 + float(cfg.get("grow", 0.0))), float(drip[1]) * 1.3)
				od.w = maxf(od.w, minf(od.w + 0.5, room))                               # i dłuższa strużka (dalej tylko po tej samej skórze)
				_wound_run0[i] = od.w
				_wound_dirs[i] = od
				_drip_grow = true
			_push_wounds()
			return true
	var jit := float(hash([life_seed, kind, wounds_added]) % 1000) / 1000.0
	var nw := Vector4(uv.x, uv.y, r * (0.8 + 0.4 * jit), 0.8 + 0.15 * jit)
	var dd := _drip_dir(data, uv, nw.z, best_rest) if drip.size() >= 3 else Vector2.ZERO
	var nd := Vector4.ZERO
	if dd != Vector2.ZERO:
		var want := lerpf(float(drip[0]), float(drip[1]), fmod(jit * 7.31, 1.0))
		var room := _drip_room(data, uv, dd, nw.z * (1.0 + float(cfg.get("grow", 0.0))), float(drip[1]) * 1.3)
		if room >= 0.8:
			nd = Vector4(dd.x, dd.y, 0.0, minf(want, room))
	if _wounds.size() < WOUND_MAX:
		_wounds.append(nw)
		_wound_dirs.append(nd)
		_wound_full.append(nw)
		_wound_age.append(0.0)
		_wound_run0.append(nd.w)
	else:
		_wounds[_wound_ring] = nw
		_wound_dirs[_wound_ring] = nd
		_wound_full[_wound_ring] = nw
		_wound_age[_wound_ring] = 0.0
		_wound_run0[_wound_ring] = nd.w
		_wound_ring = (_wound_ring + 1) % WOUND_MAX
	_drip_grow = _drip_grow or nd.w > 0.0
	_push_wounds()
	return true

## Zasklepianie ran (ST1.1, SPEC `wounds.heal` s; Stalker, decyzja D1 a): siła rany maleje do zera, brzeg ściąga się do WOUND_SHRINK
## promienia, a strużka mazi cofa się razem z nią. Zamknięta rana wypada z tablic — po ostatniej shader nie liczy ran wcale.
func _heal_step(delta: float) -> void:
	var heal := float((_spec.get("wounds", {}) as Dictionary).get("heal", 0.0))
	var i := _wounds.size() - 1
	while i >= 0:
		_wound_age[i] += delta
		var k := 1.0 - smoothstep(0.0, heal, _wound_age[i])
		if k <= 0.0:
			_wounds.remove_at(i)
			_wound_dirs.remove_at(i)
			_wound_full.remove_at(i)
			_wound_age.remove_at(i)
			_wound_run0.remove_at(i)
		else:
			var f: Vector4 = _wound_full[i]
			_wounds[i] = Vector4(f.x, f.y, f.z * lerpf(WOUND_SHRINK, 1.0, k), f.w * k)
			var d: Vector4 = _wound_dirs[i]
			if d.w > 0.0:
				d.w = _wound_run0[i] * k
				d.z = minf(d.z, d.w)
				_wound_dirs[i] = d
		i -= 1
	_wound_ring = 0 if _wounds.size() < WOUND_MAX else _wound_ring
	_push_wounds()

## Kierunek spływu krwi w UV od rany `uv0` (V1): wierzchołki tej samej wyspy UV wokół rany (do 3 promieni `r_uv`; w spoczynku najwyżej
## tak daleko, jak wynika z drogi w UV) — średnia kierunków w UV do tych, które leżą niżej, ważona tym, jak stromo w dół. „W dół” to pion
## świata przeniesiony do siatki w spoczynku przez bieżącą pozę kości rany (`rest_w`). Zero, gdy w dół nie ma skóry albo kierunki się znoszą.
func _drip_dir(data: Dictionary, uv0: Vector2, r_uv: float, rest_w: Transform3D) -> Vector2:
	var v0 := _uv_vertex(data, uv0, r_uv)
	if v0 < 0 or r_uv <= 0.0:
		return Vector2.ZERO
	var down := (rest_w.basis.inverse() * Vector3.DOWN).normalized()
	var rest: PackedVector3Array = data["rest"]
	var uvs: PackedVector2Array = data["uv"]
	var grid: Dictionary = data["grid"]
	var cell := float(data["cell"])
	var uv_m := float(data["uv_m"])
	var lim := r_uv * 3.0
	var n := ceili(lim / cell)
	var cx := floori(uv0.x / cell)
	var cy := floori(uv0.y / cell)
	var acc := Vector2.ZERO
	var sum := 0.0
	for gx in range(cx - n, cx + n + 1):
		for gy in range(cy - n, cy + n + 1):
			var key := gx * 100003 + gy
			if not grid.has(key):
				continue
			for vi in grid[key]:
				var du: Vector2 = uvs[vi] - uv0
				var lu := du.length()
				if lu < r_uv * 0.25 or lu > lim:
					continue
				var dp: Vector3 = rest[vi] - rest[v0]
				var l := dp.length()
				if l < 0.001 or l > 1.6 * lu / uv_m + 0.005:
					continue                               # inna wyspa UV (blisko w UV, daleko na ciele)
				var dn := dp.dot(down) / l
				if dn <= 0.3:
					continue
				var wgt := dn * dn * dn
				acc += du / lu * wgt
				sum += wgt
	return acc.normalized() if sum > 2.0 and acc.length() > 0.3 * sum else Vector2.ZERO

## Ile promieni rany (`r_uv` — największy promień w UV, z `wound_grow` przy zdrowiu 0) strużka może biec w UV wzdłuż `dir`, zanim zejdzie
## z wyspy UV: co pół promienia najbliższy wierzchołek w UV (siatka `grid` z `_wound_data`) musi leżeć blisko w UV i na siatce w spoczynku
## dalej od rany najwyżej tyle, ile wynika z drogi w UV (×1,6). Atlas Wołka jest pocięty na drobne wyspy: bez tego strużka za brzegiem
## wyspy malowała kreskę w innym miejscu ciała.
func _drip_room(data: Dictionary, uv0: Vector2, dir: Vector2, r_uv: float, max_r: float) -> float:
	var v0 := _uv_vertex(data, uv0, r_uv)
	if v0 < 0:
		return 0.0
	var rest: PackedVector3Array = data["rest"]
	var uv_m := float(data["uv_m"])
	var ok := 0.0
	var t := 0.5
	while t <= max_r + 0.001:
		var vi := _uv_vertex(data, uv0 + dir * r_uv * t, r_uv * 0.5)
		if vi < 0 or rest[vi].distance_to(rest[v0]) > 1.6 * t * r_uv / uv_m + 0.01:
			break
		ok = t
		t += 0.5
	return ok

## Wierzchołek najbliższy w UV punktowi `uv` w promieniu `lim` (siatka komórek `cell` z `_wound_data`); −1, gdy nie ma.
func _uv_vertex(data: Dictionary, uv: Vector2, lim: float) -> int:
	var cell := float(data["cell"])
	var grid: Dictionary = data["grid"]
	var uvs: PackedVector2Array = data["uv"]
	var cx := floori(uv.x / cell)
	var cy := floori(uv.y / cell)
	var n := ceili(lim / cell)
	var best := lim
	var out := -1
	for gx in range(cx - n, cx + n + 1):
		for gy in range(cy - n, cy + n + 1):
			var key := gx * 100003 + gy
			if not grid.has(key):
				continue
			for vi in grid[key]:
				var d := uvs[vi].distance_to(uv)
				if d < best:
					best = d
					out = vi
	return out

## Pchnięcie sprężyny osiadania (SPEC `plant`, A4): `k` 1 — stopa, `plant[3]` — kostki dłoni w galopie. Prędkość tak dobrana, że
## pojedyncze pchnięcie daje szczyt `plant[0]` stopni; seria w galopie najwyżej dwa szczyty.
func plant_kick(k := 1.0) -> void:
	var pl: Array = _spec.get("plant", [])
	if pl.size() < 4 or _dead or _airborne:
		return
	var w := float(pl[1])
	var z := clampf(float(pl[2]), 0.05, 0.95)
	var wd := w * sqrt(1.0 - z * z)
	var tp := atan2(wd, z * w) / wd
	var peak := exp(-z * w * tp) * sin(wd * tp) / wd            # szczyt odpowiedzi na jednostkowe pchnięcie
	_pl_v += deg_to_rad(float(pl[0])) * k / peak
	_pl_v = clampf(_pl_v, -2.0 * deg_to_rad(float(pl[0])) / peak, 2.0 * deg_to_rad(float(pl[0])) / peak)
	plant_kicks += 1

func _plant_step(delta: float) -> void:
	var pl: Array = _spec.get("plant", [0.0, 15.0, 0.3, 0.0])
	var w := float(pl[1])
	var z := float(pl[2])
	var n := maxi(1, ceili(delta / Char3D.AIM_STEP))
	var h := delta / float(n)
	for i in n:
		_pl_v += (-w * w * _pl_x - 2.0 * z * w * _pl_v) * h
		_pl_x += _pl_v * h
	var lim := 2.0 * deg_to_rad(float(pl[0]))
	_pl_x = clampf(_pl_x, -lim, lim)
	if absf(_pl_x) < 0.0005 and absf(_pl_v) < 0.005:
		_pl_x = 0.0
		_pl_v = 0.0

## Strużki krwi rosną do długości docelowej (SPEC `wounds.drip[2]` promieni/s).
func _drip_step(delta: float) -> void:
	var rate := float((_spec.get("wounds", {}).get("drip", [0.0, 0.0, 1.0]) as Array)[2])
	var growing := false
	for i in _wound_dirs.size():
		var d: Vector4 = _wound_dirs[i]
		if d.z < d.w:
			d.z = minf(d.w, d.z + rate * delta)
			_wound_dirs[i] = d
			growing = growing or d.z < d.w
	_drip_grow = growing
	_push_wound_dirs()

func _push_wounds() -> void:
	var arr: Array[Vector4] = _wounds.duplicate()
	while arr.size() < WOUND_MAX:
		arr.append(Vector4.ZERO)
	for m in _mats:
		(m as ShaderMaterial).set_shader_parameter("wounds", arr)
		(m as ShaderMaterial).set_shader_parameter("wound_n", _wounds.size())
	_push_wound_dirs()

func _push_wound_dirs() -> void:
	var arr: Array[Vector4] = _wound_dirs.duplicate()
	while arr.size() < WOUND_MAX:
		arr.append(Vector4.ZERO)
	for m in _mats:
		(m as ShaderMaterial).set_shader_parameter("wound_dir", arr)

## Przedramię, dłoń i pazury: wiszą przed tułowiem, więc bez SPEC `wounds.arms` zbierały rany po kulach w brzuch i wyglądały na zakrwawione ciosem.
func _is_forearm(bone: int) -> bool:
	var n := String(_sk.get_bone_name(bone))
	return n.contains("ForeArm") or n.contains("Hand") or n.contains("Claw")

func _is_limb(bone: int) -> bool:
	var n := String(_sk.get_bone_name(bone))
	return _is_forearm(bone) or n.ends_with("Arm") or n.contains("Leg") or n.contains("Foot") or n.contains("Toe")

## Punkt trafienia na ciele (SPEC `wounds.core`; wymaga też `flexed` i `step`). Kula daje brzeg prostokąta strefy, czyli tylko wysokość i stronę, a w postawie Ślepca jest tam przed
## brzuchem luźna pętla przepaski: rana lądowała na niej i ciało po pierwszych kulach było czyste (runda 2 krytyka etapu 4). Wysokość zostaje,
## a w poziomie punkt schodzi na oś najbliższego tułowia, uda albo goleni w bieżącej pozie; miejsce widoczne z kamery wybiera obok niego `_core_seen`.
const CORE := [["Hips", "Spine2"], ["Spine2", "Head"], ["Hips", "RightUpLeg"], ["Hips", "LeftUpLeg"], ["RightUpLeg", "RightLeg"], ["RightLeg", "RightFoot"], ["LeftUpLeg", "LeftLeg"], ["LeftLeg", "LeftFoot"]]
const CORE_CELL := 0.4                      ## px: oczko siatki, w której szukamy miejsca widocznego z kamery
const CORE_WIN := Vector2(0.2, 0.12)       ## m świata: połowa tej siatki w poprzek i w pionie
const CORE_FACE := 0.1                      ## próbki odwrócone od kamery (iloczyn normalnej i kierunku ku niej) odpadają od razu
const CORE_BOX := 0.1                       ## m modelu: kostka gęstych próbek (SPEC `wounds.step`), odrzucana w całości, gdy jest daleko
## Z próbek skóry najbliższych kamery (`add_wound`: oczko → [głębokość, ręka, …]) ta, wokół której widać najwięcej skóry na tej samej
## głębokości: rana pod przepaską, w fałdzie brzucha albo za zwieszoną dłonią była niewidoczna. Wysokość trafienia zostaje w granicach 1 px.
func _core_seen(front: Dictionary, level := 0.9) -> Array:
	var best := -INF
	var out := []
	for c: Vector2i in front:
		var it: Array = front[c]
		if bool(it[1]) or absf(c.y) * CORE_CELL > 0.9 or absf(c.x) * CORE_CELL > 2.4:
			continue
		var n := 0.0
		for x in range(-2, 3):
			for y in range(-2, 3):
				var o := c + Vector2i(x, y)
				if x * x + y * y < 7 and front.has(o) and absf(float(front[o][0]) - float(it[0])) < level * PX:
					n += 1.0
		var score := n / 21.0 - 0.1 * Vector2(c).length() * CORE_CELL
		if score > best:
			best = score
			out = it
	return out

func _core_spot(at: Vector2, zone: int) -> Vector2:
	if not (_spec.get("wounds", {}) as Dictionary).has("core") or zone & HIT_HEAD or _sk == null:
		return at
	var to_px := (global_transform if is_inside_tree() else transform) * _transform_under(_sk, self)
	var me := global_transform.origin if is_inside_tree() else transform.origin
	var x := at.x * WOUND_IN
	var best := INF
	var out := x
	var tip := Vector2(x, -at.y)                     # koniec osi najbliższy wysokości trafienia: strefa sięga wyżej niż zgarbione plecy
	var miss := INF
	for c in CORE:
		var a := (to_px * _gp(_b[c[0]]).origin - me) / PX
		var b := (to_px * _gp(_b[c[1]]).origin - me) / PX
		if absf(a.y - b.y) < 0.01 or (-at.y - a.y) * (-at.y - b.y) > 0.0:
			for p: Vector3 in [a, b]:                    # odcinek nie przechodzi przez tę wysokość
				if absf(p.y + at.y) < miss:
					miss = absf(p.y + at.y)
					tip = Vector2(p.x, p.y)
			continue
		var on := lerpf(a.x, b.x, (-at.y - a.y) / (b.y - a.y))
		if absf(on - x) < best:
			best = absf(on - x)
			out = on
	return Vector2(out / WOUND_IN, at.y) if best < INF else Vector2(tip.x / WOUND_IN, -tip.y)

## Trafienie w głowę (SPEC `wounds.skull`: część promienia czaszki): strefa z serwera stoi nad stopami, a pochylona czaszka wychodzi w marszu przed nią,
## więc kula z przodu zostawiała ranę na potylicy. Rana siada na czaszce od strony strzału, najwyżej o tę część promienia od jej środka.
func _skull_spot(data: Dictionary, hit_w: Vector3, from_side: float, part: float) -> Vector3:
	var to_w := (global_transform if is_inside_tree() else transform) * _transform_under(_sk, self)
	var c := Vector3.ZERO
	var n := 0
	var far := 0.0
	for bind in data["binds"]:
		var bone := int(bind[0])
		if bone == _b["Head"] or bone == _chin:      # żuchwa liczy się do czaszki: bez niej przy otwartej paszczy rana z przodu siadała za połową czaszki
			var many := (bind[2] as PackedVector3Array).size()
			c += to_w * _gp(bone) * (bind[4] as Vector3) * many
			n += many
			if bone == _b["Head"]:
				far = float(bind[5]) * _scale * part
	if n == 0:
		return hit_w
	c /= n
	return Vector3(c.x + signf(from_side) * far, clampf(hit_w.y, c.y - far, c.y + far), hit_w.z)

## Wierzchołek skóry w świecie z pełnych wag i gotowych przekształceń kości (`slots` z `add_wound`).
func _slot_point(v: int, data: Dictionary, slots: Array[Transform3D]) -> Vector3:
	var bones: PackedInt32Array = data["bones"]
	var weights: PackedFloat32Array = data["weights"]
	var rest: PackedVector3Array = data["rest"]
	var at := rest[v]
	@warning_ignore("integer_division")
	var per := bones.size() / rest.size()
	var p := Vector3.ZERO
	for i in range(v * per, v * per + per):
		if weights[i] > 0.0:
			p += (slots[bones[i]] * at) * weights[i]
	return p

## Miejsce, w którym tor kuli od strony kamery wchodzi w skórę: trójkąty przy najlepszych próbkach, liczone z pełnych wag. Pusty słownik, gdy tor mija
## siatkę (brzeg strefy trafień) — wtedy zostaje najbliższa próbka. Trójkąty ozdób nie wchodzą do spisu (`_wound_data`).
func _face_spot(data: Dictionary, picks: Array, spots: Array, hit_w: Vector3, toward: Vector3, slots: Array[Transform3D], wide: float) -> Dictionary:
	var first: PackedInt32Array = data["tri_first"]
	var of: PackedInt32Array = data["tri_of"]
	var idx: PackedInt32Array = data["tri_idx"]
	var weld: PackedInt32Array = data["weld"]
	var from := hit_w + toward * 8.0
	var seen := PackedByteArray()
	@warning_ignore("integer_division")
	seen.resize(idx.size() / 3)
	var at := {}
	var out := {}
	var best := -INF
	var todo := []                                 # [miejsce siatki (`weld`), głębia ku kamerze]: od najlepszych próbek po siatce wokół toru
	var asked := PackedByteArray()
	asked.resize(weld.size())
	for i in picks.size():
		var d: Vector3 = spots[i] - hit_w
		var lat := (d - toward * d.dot(toward)).length()
		var place := weld[int(picks[i][1])]
		if lat < wide and not asked[place]:
			todo.append([place, d.dot(toward)])
			asked[place] = 1
	todo.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))      # od strony kamery: po pierwszym trafieniu dalsze ścianki odpadają
	var n := -1
	while n + 1 < todo.size():
		n += 1
		if float(todo[n][1]) < best - wide:
			continue
		for k in range(first[todo[n][0]], first[todo[n][0] + 1]):
			var t := of[k]
			if seen[t / 3]:                        # ten sam trójkąt widać z trzech rogów
				continue
			seen[t / 3] = 1
			for c in 3:
				if not at.has(idx[t + c]):
					at[idx[t + c]] = _slot_point(idx[t + c], data, slots)
				var place := weld[idx[t + c]]
				if not asked[place]:
					var side: Vector3 = at[idx[t + c]] - hit_w
					var lat := (side - toward * side.dot(toward)).length()
					if lat < wide:
						asked[place] = 1
						todo.append([place, side.dot(toward)])
			var hit: Variant = Geometry3D.ray_intersects_triangle(from, -toward, at[idx[t]], at[idx[t + 1]], at[idx[t + 2]])
			if hit == null or (hit as Vector3 - hit_w).dot(toward) <= best:
				continue
			best = (hit as Vector3 - hit_w).dot(toward)
			var v := idx[t]
			for c in [1, 2]:
				if (at[idx[t + c]] as Vector3).distance_squared_to(hit) < (at[v] as Vector3).distance_squared_to(hit):
					v = idx[t + c]
			out = {"at": hit, "v": v, "t": t}
	if not out.is_empty():                         # wagi trzech rogów według położenia w trójkącie: rana zostaje na siatce w każdej pozie
		var t: int = out["t"]
		var part := Geometry3D.get_triangle_barycentric_coords(out["at"], at[idx[t]], at[idx[t + 1]], at[idx[t + 2]])
		part = part.clamp(Vector3.ZERO, Vector3.ONE)      # bardzo wąski trójkąt liczy się niedokładnie: punkt i tak zostaje na nim
		part = part / (part.x + part.y + part.z) if part.x + part.y + part.z > 0.5 else Vector3(1.0, 0.0, 0.0)
		out["at"] = at[idx[t]] * part.x + at[idx[t + 1]] * part.y + at[idx[t + 2]] * part.z
		var by := []
		var sum := {}
		for c in 3:
			for h: Array in _skin_sample(idx[t + c], data):
				by.append([h[0], h[1], float(h[2]) * part[c]])
				sum[h[0]] = float(sum.get(h[0], 0.0)) + float(h[2]) * part[c]
		out["by"] = by
		out["bone"] = sum.keys().reduce(func(a: int, b: int) -> int: return b if float(sum[b]) > float(sum[a]) else a)      # oś rozdarcia i spływu obraca kość, która niesie to miejsce
	return out

## Kości, które niosą wierzchołek skóry o tym UV: [[kość, waga, punkt w układzie kości], …] (SPEC `wounds.flexed`; Rzeźnik ma własne `wounds.skinned` z `_pin_skin`).
func _skin_hold(data: Dictionary, uv: Vector2) -> Array:
	var v := _uv_vertex(data, uv, 0.001)
	if v < 0:
		return []
	var bones: PackedInt32Array = data["bones"]
	var weights: PackedFloat32Array = data["weights"]
	var rest: Vector3 = (data["rest"] as PackedVector3Array)[v]
	var skin := _mesh.skin
	@warning_ignore("integer_division")
	var per := bones.size() / (data["rest"] as PackedVector3Array).size()
	var out := []
	for k in range(v * per, v * per + per):
		if weights[k] > 0.0:
			var bone := skin.get_bind_bone(bones[k])
			out.append([bone if bone >= 0 else _sk.find_bone(skin.get_bind_name(bones[k])), weights[k], skin.get_bind_pose(bones[k]) * rest])
	return out

## Próbki skóry rodzaju (raz na rodzaj): co WOUND_STEP-ty wierzchołek pierwszej powierzchni przy kości o największej wadze, z UV;
## środek i promień grupy (odrzucenie dalekich kości jednym testem); UV na metr siatki z pól trójkątów (promień rany w UV); wszystkie
## wierzchołki w siatce komórek UV z pozycją w spoczynku (`_drip_room`: strużka nie wychodzi za brzeg wyspy UV). Bez wierzchołków z kafla UV
## `chain_uv` (łańcuchy Rzeźnika): leżą nad skórą, bliżej kamery, więc rana przypinała się do ogniwa zamiast do ciała.
func _wound_data() -> Dictionary:
	var of := "human|" + _model.scene_file_path if _human else kind      # wstający nosi model zwłok albo kolegi, więc próbki są osobne dla modelu
	var out: Dictionary = _wound_cache.get(of, {})
	if _wound_cache.has(of) and not out.has("late"):
		return out
	var mesh := _mesh.mesh
	var skin := _mesh.skin
	if mesh == null or skin == null or mesh.get_surface_count() < 1:
		_wound_cache[of] = out
		return out
	var arr := _human_arrays() if _human else mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var surf := PackedInt32Array()                 # powierzchnia wierzchołka: Łupacz (`wounds.plates`) ma płyty osobno, reszta tylko pierwszą
	surf.resize(verts.size())
	if bool((_spec.get("wounds", {}) as Dictionary).get("plates", false)):
		for s in range(1, mesh.get_surface_count()):
			var more := mesh.surface_get_arrays(s)
			var from := surf.size()
			verts.append_array(more[Mesh.ARRAY_VERTEX])
			uvs.append_array(more[Mesh.ARRAY_TEX_UV])
			bones.append_array(more[Mesh.ARRAY_BONES])
			weights.append_array(more[Mesh.ARRAY_WEIGHTS])
			surf.resize(verts.size())
			for i in range(from, verts.size()):
				surf[i] = s
	if out.has("late"):                            # próbki z pliku (model_data.gd): z siatki dochodzą tylko tablice, których plik nie powtarza
		var own := {"rest": verts, "uv": uvs, "bones": bones, "weights": weights, "tri_idx": idx}
		for key: String in out["late"]:
			out[key] = own[key] if own.has(key) else _break_shapes(verts)
		out.erase("late")
		return out
	var sewn := _human_sewn(arr) if _human else PackedInt32Array()
	var under := _human_gear(arr, sewn) if _human else {}
	var bag := []
	if not sewn.is_empty():
		var box := AABB(verts[sewn[0]], Vector3.ZERO)
		for i in sewn:
			box = box.expand(verts[i])
		var half := box.size * 0.5 + Vector3.ONE * 0.002
		for b in skin.get_bind_count():
			if skin.get_bind_name(b) == "gear_mask":      # [kość, siatka w spoczynku → pudełko torby −1..1]: krwi na niej nie ma (`pin_bag`)
				bag = [_sk.find_bone("gear_mask"), Transform3D(Basis.from_scale(Vector3.ONE / half), -box.get_center() / half) * skin.get_bind_pose(b).affine_inverse()]
	if verts.is_empty() or uvs.size() != verts.size() or bones.is_empty():
		_wound_cache[of] = out
		return out
	var nb := bones.size() / verts.size()
	var groups := {}
	var steel: Rect2 = _spec.get("chain_uv", Rect2())
	var flexed := bool((_spec.get("wounds", {}) as Dictionary).get("flexed", false))
	var dense: bool = (_spec.get("wounds", {}) as Dictionary).has("step")
	var skip := {}                                 # wiązania ozdób (SPEC `wounds.skip`, Kapłan): kula w kości u pasa zostawia ranę na szacie pod nimi
	for b in skin.get_bind_count():
		var bone_name := String(skin.get_bind_name(b)) if skin.get_bind_bone(b) < 0 else _sk.get_bone_name(skin.get_bind_bone(b))
		for prefix: String in (_spec.get("wounds", {}) as Dictionary).get("skip", []):
			if bone_name.begins_with(prefix):
				skip[b] = true
	var every := int((_spec.get("wounds", {}) as Dictionary).get("step", WOUND_STEP))
	var ball: Array = (_spec.get("wounds", {}) as Dictionary).get("skip_ball", [Vector3.ZERO, 0.0])      # ozdoba bez własnej kości (kula na piersi, [środek, promień] w m modelu): rana na ciele za nią
	var skull := []                                # czaszka i żuchwa zostają w jednym kawałku: ich środek i promień mierzy `_skull_spot`
	for b in skin.get_bind_count():
		var bone := skin.get_bind_bone(b) if skin.get_bind_bone(b) >= 0 else _sk.find_bone(skin.get_bind_name(b))
		if bone >= 0 and (bone == _b.get("Head", -2) or bone == _chin):
			skull.append(b)
	var trinket := PackedByteArray()               # wierzchołki ozdób
	trinket.resize(verts.size())
	for i in verts.size() if not skip.is_empty() or float(ball[1]) > 0.0 else 0:
		var heavy := i * nb
		for j in range(i * nb + 1, i * nb + nb):
			if weights[j] > weights[heavy]:
				heavy = j
		trinket[i] = 1 if skip.has(bones[heavy]) else 2 * int(verts[i].distance_to(ball[0]) < float(ball[1]))
	for i in verts.size():
		if i % every != 0 or steel.has_point(uvs[i]) or trinket[i] > 0:
			continue
		if _human and under.has(Vector3i((verts[i] / HUMAN_COVER).floor())):
			continue
		var top := 0
		for j in range(1, nb):
			if weights[i * nb + j] > weights[i * nb + top]:
				top = j
		if flexed and weights[i * nb + top] < WOUND_FIRM and i % (2 * every) != 0:
			continue                                 # co druga: miejsce tej próbki liczy się z kilku kości, czyli kilka razy drożej
		var b := Vector4i(bones[i * nb + top], surf[i], 0, 0)
		if dense and not b.x in skull:                    # gęste próbki w kostkach: trafienie odrzuca naraz wszystkie dalekie
			var at := Vector3i((verts[i] / CORE_BOX).floor())
			b = Vector4i(b.x, at.x, at.y, at.z)
		if not groups.has(b):
			groups[b] = []                             # indeksy (tablice Packed* to wartości — `append` na kopii by przepadł)
		(groups[b] as Array).append(i)
	var binds := []
	var flex := []
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if dense else PackedVector3Array()
	var bp_all: Array[Transform3D] = []
	for b in skin.get_bind_count():
		bp_all.append(skin.get_bind_pose(b))
	var order := groups.keys()
	if dense:
		order.sort()                               # kostki tej samej kości obok siebie
	for g: Vector4i in order:
		var b := g.x
		var bone := skin.get_bind_bone(b)
		if bone < 0:
			bone = _sk.find_bone(skin.get_bind_name(b))
		if bone < 0:
			continue
		var pts := PackedVector3Array()
		var guv := PackedVector2Array()
		var out_n := PackedVector3Array()
		for i in groups[g]:
			if dense:
				out_n.append(bp_all[b].basis * norms[i])
			pts.append(verts[i])
			guv.append(uvs[i])
		if flexed:
			var by_all := []
			for i in groups[g]:
				var by := [0.0]                           # [błąd jednej kości, m; kość, punkt, waga; …]
				var top := 0.0
				var sum := 0.0
				for k in range(i * nb, i * nb + nb):
					top = maxf(top, weights[k])
					if weights[k] > 0.03:
						sum += weights[k]
						by.append_array([bones[k], verts[i], weights[k]])
				for k in range(3, by.size(), 3):
					by[k] /= sum
				by[0] = (1.0 - top) * WOUND_FLEX
				by_all.append(by if top < WOUND_FIRM else [])
			flex.append(by_all)
		var bp := skin.get_bind_pose(b)
		var local: PackedVector3Array = bp * pts
		var c := Vector3.ZERO
		for p in local:
			c += p
		c /= float(local.size())
		var rad := 0.0
		for p in local:
			rad = maxf(rad, p.distance_to(c))
		var mid := 0                                  # próbka najbliżej środka: po niej wiadomo, gdzie naprawdę jest cała kostka
		for k in local.size():
			if local[k].distance_squared_to(c) < local[mid].distance_squared_to(c):
				mid = k
		binds.append([bone, Transform3D.IDENTITY, local, guv, c, rad, bp, PackedInt32Array(groups[g]), mid, out_n, 0 if dense else g.y])
	var a3 := 0.0
	var a2 := 0.0
	for t in range(0, idx.size() - 2, 3 * 7):
		var p0 := verts[idx[t]]
		var p1 := verts[idx[t + 1]]
		var p2 := verts[idx[t + 2]]
		var u0 := uvs[idx[t]]
		var u1 := uvs[idx[t + 1]]
		var u2 := uvs[idx[t + 2]]
		a3 += (p1 - p0).cross(p2 - p0).length() * 0.5
		a2 += absf((u1 - u0).cross(u2 - u0)) * 0.5
	var uv_m := sqrt(a2 / a3) if a3 > 0.0 else 1.0
	var cell := 0.02 * uv_m                            # komórka siatki UV ≈ 2 cm skóry (zasięg strużki w `_drip_room`)
	var grid := {}
	var skinned: bool = (_spec["wounds"] as Dictionary).get("skinned", false)
	for i in range(0, 0 if skinned else uvs.size(), every if _human else 1):             # rany przypięte do skóry siatki UV nie czytają (pierwszy Rzeźnik zjawia się też w trakcie misji)
		var key := floori(uvs[i].x / cell) * 100003 + floori(uvs[i].y / cell)
		if not grid.has(key):
			grid[key] = []
		(grid[key] as Array).append(i)
	for key in grid:
		grid[key] = PackedInt32Array(grid[key])        # zwarte: tysiące małych tablic czytają się z pliku kilka razy dłużej
	out = {"binds": binds, "uv_m": uv_m, "cell": cell, "grid": grid, "rest": verts, "uv": uvs}
	if not bag.is_empty():
		out["bag"] = bag
	var bind_of := {}                                  # kość → pozycja wiązania
	for bind: Array in binds:
		bind_of[int(bind[0])] = bind[6]
	out["bind_of"] = bind_of
	if bool((_spec.get("wounds", {}) as Dictionary).get("plates", false)) and _mesh.get_blend_shape_count() > 0:
		_break_data(out, verts)
	if flexed:
		var slots := []
		for b in skin.get_bind_count():
			var bone := skin.get_bind_bone(b)
			slots.append([bone if bone >= 0 else _sk.find_bone(skin.get_bind_name(b)), skin.get_bind_pose(b)])
		out["flex"] = flex
		out["slots"] = slots
	if (_spec["wounds"] as Dictionary).has("face"):       # trójkąty przy każdym miejscu siatki, bez ozdób (`_face_spot`)
		# szew UV dzieli wierzchołek na kilka w tym samym punkcie: bez sklejenia droga po siatce kończyła się na szwie i rana lądowała na tylnej ściance
		var weld := PackedInt32Array()
		weld.resize(verts.size())
		var spot := {}
		for i in verts.size():
			weld[i] = spot.get_or_add(verts[i], i)
		var first := PackedInt32Array()
		first.resize(verts.size() + 1)
		var plain := PackedInt32Array()
		for t in range(0, idx.size() - 2, 3):
			var kinds := [trinket[idx[t]], trinket[idx[t + 1]], trinket[idx[t + 2]]]
			if not kinds.has(1) and kinds.count(2) < 3:      # brzeg kuli (część rogów na piersi) zostaje: bez niego wokół kuli byłaby dziura na wylot
				plain.append(t)
				for k in 3:
					first[weld[idx[t + k]] + 1] += 1
		for i in verts.size():
			first[i + 1] += first[i]
		var fill := first.duplicate()
		var tri_of := PackedInt32Array()
		tri_of.resize(plain.size() * 3)
		for t in plain:
			for k in 3:
				tri_of[fill[weld[idx[t + k]]]] = t
				fill[weld[idx[t + k]]] += 1
		out["tri_first"] = first
		out["tri_of"] = tri_of
		out["tri_idx"] = idx
		out["weld"] = weld
	if skinned or flexed:
		out["bones"] = bones
		out["weights"] = weights
	var cfg: Dictionary = _spec.get("wounds", {})
	if cfg.has("spare"):
		out["soft"] = _soft_skin(verts, uvs, bones, weights, cfg["spare"], cfg.get("apart", []))
	_wound_cache[of] = out
	return out

## Skóra i strój modelu gracza jako jedna siatka: skiny wszystkich siatek jednego modelu mają te same kości w tej samej kolejności. UV kolejnych
## siatek są przesunięte o 10, bo `_skin_hold` szuka wierzchołka po UV.
func _human_arrays() -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedVector2Array()
	var b := PackedInt32Array()
	var w := PackedFloat32Array()
	for name: String in HUMAN_SKIN:
		var mi := _model.find_child(name, true, false) as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var a := mi.mesh.surface_get_arrays(0)
		v.append_array(a[Mesh.ARRAY_VERTEX])
		n.append_array(a[Mesh.ARRAY_NORMAL])
		b.append_array(a[Mesh.ARRAY_BONES])
		w.append_array(a[Mesh.ARRAY_WEIGHTS])
		t.append_array(Transform2D(0.0, Vector2(10.0 * HUMAN_SKIN.find(name), 0.0)) * (a[Mesh.ARRAY_TEX_UV] as PackedVector2Array))
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = n
	out[Mesh.ARRAY_TEX_UV] = t
	out[Mesh.ARRAY_BONES] = b
	out[Mesh.ARRAY_WEIGHTS] = w
	return out

## Sprzęt w siatce stroju: torba na maskę na biodrze scava wisi na własnej kości sprężyny `gear_mask` (tools/glb_gear_springs.py).
func _human_sewn(arr: Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	var skin := _mesh.skin
	var own := -1
	for b in skin.get_bind_count():
		if skin.get_bind_name(b) == "gear_mask":
			own = b
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	if own < 0 or not own in bones:
		return out
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	@warning_ignore("integer_division")
	var nb := bones.size() / (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for i in range(0, bones.size(), nb):
		if bones[i] == own and weights[i] > 0.5:
			@warning_ignore("integer_division")
			out.append(i / nb)
	return out

## Kratki HUMAN_COVER zajęte przez sprzęt, który zostaje na nim po demaskacji (kamizelka, ładownice, manierka, hełm, szkło), z sąsiednimi.
## `arr`: skóra i strój (`_human_arrays`), `sewn`: wierzchołki sprzętu z tej samej siatki co strój (`_human_sewn`).
func _human_gear(arr: Array, sewn: PackedInt32Array) -> Dictionary:
	var own := {}
	for i in sewn:
		own[Vector3i(((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)[i] / HUMAN_COVER).floor())] = true
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or String(mi.name) in HUMAN_SKIN or String(mi.name) in DROP_GEAR or String(mi.name) in HUMAN_FACE:
			continue
		for p: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			own[Vector3i((p / HUMAN_COVER).floor())] = true
	var out := {}
	for c: Vector3i in own:
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					out[c + Vector3i(x, y, z)] = true
	return out

## Punkt siatki w spoczynku na skroni (WOUND_TEMPLE od któregoś oka).
func _on_temple(v: Vector3, eyes: PackedVector3Array) -> bool:
	var rise := (v.y - eyes[0].y) * _scale
	if rise < WOUND_TEMPLE.z or rise > WOUND_TEMPLE.y:
		return false
	var gap := minf(v.distance_to(eyes[0]), v.distance_to(eyes[1])) * _scale
	return gap > WOUND_TEMPLE.x and gap < WOUND_TEMPLE.y

## Próbki skóry ciała z pełnymi wagami: bez kości `spare` (nazwy częściowe) i nie bliżej niż WOUND_CLEAR od `apart` w spoczynku.
## `first[i]` .. `first[i + 1]` — wpisy próbki i w `bone`, `w`, `at` (punkt w układzie kości), od najcięższego.
func _soft_skin(verts: PackedVector3Array, uvs: PackedVector2Array, bones: PackedInt32Array, weights: PackedFloat32Array, spare: Array, apart: Array) -> Dictionary:
	var skin := _mesh.skin
	var nb := bones.size() / verts.size()
	var ids := PackedInt32Array()
	var off := PackedByteArray()
	var ear := PackedByteArray()
	for b in skin.get_bind_count():
		var bone := skin.get_bind_bone(b)
		if bone < 0:
			bone = _sk.find_bone(skin.get_bind_name(b))
		var bone_name := _sk.get_bone_name(bone)
		ids.append(bone)
		off.append(1 if spare.any(func(s: String) -> bool: return bone_name.contains(s)) else 0)
		ear.append(1 if apart.any(func(s: String) -> bool: return bone_name.contains(s)) else 0)
	var clear := WOUND_CLEAR / _scale
	var near := {}                                 # komórka → wierzchołki uszu
	var picks := PackedInt32Array()
	var veil_bone := PackedInt32Array()            # uszy jako zasłona (sztywno za kością o największej wadze)
	var veil_at := PackedVector3Array()
	var eyes := PackedVector3Array([_eye_rest(-1.0), _eye_rest(1.0)])
	for i in verts.size():
		var brow := _on_temple(verts[i], eyes)     # skroń to kilkanaście wierzchołków: bierzemy wszystkie
		if i % WOUND_SOFT != 0 and i % 3 != 0 and not brow:
			continue
		var part := 0.0
		var ear_part := 0.0
		for j in nb:
			part += weights[i * nb + j] * off[bones[i * nb + j]]
			ear_part += weights[i * nb + j] * ear[bones[i * nb + j]]
		if ear_part > 0.3:
			var key := Vector3i((verts[i] / clear).floor())
			if not near.has(key):
				near[key] = PackedVector3Array()
			var cell: PackedVector3Array = near[key]
			cell.append(verts[i])
			near[key] = cell
			var top := 0
			for j in nb:
				if weights[i * nb + j] > weights[i * nb + top]:
					top = j
			veil_bone.append(ids[bones[i * nb + top]])
			veil_at.append(skin.get_bind_pose(bones[i * nb + top]) * verts[i])
		elif part <= 0.3 and (i % WOUND_SOFT == 0 or brow):
			picks.append(i)
	var first := PackedInt32Array([0])
	var bone := PackedInt32Array()
	var w := PackedFloat32Array()
	var at := PackedVector3Array()
	var uv := PackedVector2Array()
	var open := PackedByteArray()                  # skroń: miejsce na ranę od strzału w głowę
	for i in picks:
		var v := verts[i]
		var c := Vector3i((v / clear).floor())
		var free := true
		for k in 27:
			var cell: PackedVector3Array = near.get(c + Vector3i(k % 3 - 1, k / 3 % 3 - 1, k / 9 - 1), PackedVector3Array())
			for p in cell:
				if p.distance_squared_to(v) < clear * clear:
					free = false
					break
			if not free:
				break
		if not free:
			continue
		var row := []
		var sum := 0.0
		for j in nb:
			if weights[i * nb + j] > 0.02:
				row.append([weights[i * nb + j], bones[i * nb + j]])
				sum += weights[i * nb + j]
		if row.is_empty():
			continue
		row.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		for e in row:
			bone.append(ids[int(e[1])])
			w.append(float(e[0]) / sum)
			at.append(skin.get_bind_pose(int(e[1])) * v)
		first.append(bone.size())
		uv.append(uvs[i])
		open.append(int(_on_temple(v, eyes)))
	return {"first": first, "bone": bone, "w": w, "at": at, "uv": uv, "open": open, "veil_bone": veil_bone, "veil_at": veil_at}

## Punkt skóry ciała najbliżej promienia kuli i kamery, liczony jak siatka: ze wszystkich wag. Zwraca {at (świat), uv, skin: [[kość, waga, punkt w układzie kości], ...]}
## albo pusty, gdy w WOUND_REACH nie ma ciała. `head` — trafienie w strefę głowy: rana na czaszce tam, gdzie nie zasłania jej ucho (głowa wychyla się
## przed punkt trafienia, więc najbliższa skóra to kark pod uchem).
func _skin_spot(soft: Dictionary, hit_w: Vector3, toward: Vector3, to_w: Transform3D, head := false) -> Dictionary:
	var first: PackedInt32Array = soft["first"]
	var bone: PackedInt32Array = soft["bone"]
	var w: PackedFloat32Array = soft["w"]
	var at: PackedVector3Array = soft["at"]
	var xf: Array[Transform3D] = []
	for b in _sk.get_bone_count():
		xf.append(to_w * _gp(b))
	var skull := int(_b.get("Head", -1)) if head else -1
	var open: PackedByteArray = soft["open"]
	var right := Vector3.UP.cross(toward).normalized()
	var up := toward.cross(right)
	var veil := {}                                 # komórka w płaszczyźnie kamery → najbliższe kamerze ucho
	if skull >= 0:
		var veil_bone: PackedInt32Array = soft["veil_bone"]
		var veil_at: PackedVector3Array = soft["veil_at"]
		for i in veil_bone.size():
			var d := xf[veil_bone[i]] * veil_at[i] - hit_w
			var key := Vector2i(floori(d.dot(right) / WOUND_VEIL), floori(d.dot(up) / WOUND_VEIL))
			veil[key] = maxf(d.dot(toward), veil.get(key, -INF))
	var best := -INF
	var pick := -1
	var spot := Vector3.ZERO
	for i in first.size() - 1:
		if skull >= 0 and open[i] == 0:
			continue
		var p := Vector3.ZERO
		for j in range(first[i], first[i + 1]):
			p += xf[bone[j]] * at[j] * w[j]
		var d := p - hit_w
		var along := d.dot(toward)
		var lat := (d - toward * along).length()
		var score := along - (4.0 if skull < 0 else WOUND_FACE) * lat
		if lat >= (WOUND_REACH if skull < 0 else WOUND_HEAD_REACH) or score <= best:
			continue
		if skull >= 0:
			var c := Vector2i(floori(d.dot(right) / WOUND_VEIL), floori(d.dot(up) / WOUND_VEIL))
			var hidden := false
			for k in 9:
				hidden = hidden or float(veil.get(c + Vector2i(k % 3 - 1, k / 3 - 1), -INF)) > along
			if hidden:
				continue
		best = score
		pick = i
		spot = p
	if pick < 0:
		return _skin_spot(soft, hit_w, toward, to_w) if head else {}
	var rows := []
	for j in range(first[pick], first[pick + 1]):
		rows.append([bone[j], w[j], at[j]])
	return {"at": spot, "uv": (soft["uv"] as PackedVector2Array)[pick], "skin": rows}

## Krok sprężyny reakcji (podkroki jak w char3d.gd), z limitami serii trafień; sprężyna głowy i zegar kroku ratunkowego (A6).
func _hit_step(delta: float) -> void:
	if _hr_step_t >= 0.0:
		_hr_step_t += delta
		if _hr_step_t >= _hr_step_dur or _dead or _airborne:
			_hr_step_t = -1.0
	var z := Char3D.HIT_ZETA
	var n := maxi(1, ceili(delta / Char3D.AIM_STEP))
	var h := delta / float(n)
	if _hd_x != Vector2.ZERO or _hd_v != Vector2.ZERO:
		var wh := HEAD_OMEGA
		for i in n:
			_hd_v += (-wh * wh * _hd_x - 2.0 * z * wh * _hd_v) * h
			_hd_x += _hd_v * h
		for i in 2:
			if absf(_hd_x[i]) > HEAD_MAX[i]:
				_hd_x[i] = signf(_hd_x[i]) * HEAD_MAX[i]
				if signf(_hd_v[i]) == signf(_hd_x[i]):
					_hd_v[i] = 0.0
		if _hd_x.abs().dot(Vector2.ONE) < 0.002 and _hd_v.abs().dot(Vector2.ONE) < 0.02:
			_hd_x = Vector2.ZERO
			_hd_v = Vector2.ZERO
	if _hr_x == Vector4.ZERO and _hr_v == Vector4.ZERO:
		_hr_cap = 1.0
		return
	var w := Char3D.HIT_OMEGA
	for i in n:
		_hr_v += (-w * w * _hr_x - 2.0 * z * w * _hr_v) * h
		_hr_x += _hr_v * h
	for i in 4:
		var cap := HIT_MAX[i] * _hr_cap
		if absf(_hr_x[i]) > cap:
			_hr_x[i] = signf(_hr_x[i]) * cap
			if signf(_hr_v[i]) == signf(_hr_x[i]):
				_hr_v[i] = 0.0
	if _hr_x.abs().dot(Vector4(1.0, 100.0, 100.0, 100.0)) < 0.01 and _hr_v.abs().dot(Vector4(1.0, 100.0, 100.0, 100.0)) < 0.05:
		_hr_x = Vector4.ZERO
		_hr_v = Vector4.ZERO
		_hr_cap = 1.0

## Przesunięcie stopy w kroku ratunkowym (A6, oś szkieletu, m modelu): wychodzi z uniesieniem, stoi, wraca. `leg`: długość nogi.
func _hit_step_off(side: String, leg: float) -> Vector3:
	if _hr_step_t < 0.0 or side != _hr_step_side or _dead:
		return Vector3.ZERO
	var t := _hr_step_t / maxf(_hr_step_dur, 0.01)
	var k := 1.0
	var lift := 0.0
	if t < HIT_STEP_PHASE.x:
		var u := t / HIT_STEP_PHASE.x
		k = smoothstep(0.0, 1.0, u)
		lift = sin(PI * u)
	elif t >= HIT_STEP_PHASE.y:
		var u := clampf((t - HIT_STEP_PHASE.y) / (1.0 - HIT_STEP_PHASE.y), 0.0, 1.0)
		k = 1.0 - smoothstep(0.0, 1.0, u)
		lift = sin(PI * u)
	return Vector3(_hr_step * k, HIT_STEP_LIFT * leg * lift, 0.0)

## Siła reakcji na trafienie: SPEC `hit_amp` (Kapłan 1,4 — przegląd ruchu E7: 10 trafień wychylało głowę o ok. 15 cm, tyle co oddech),
## inaczej `clip_amp`.
func _hit_amp() -> float:
	return float(_spec.get("hit_amp", _spec.get("clip_amp", 1.0)))

## 0..1: jak mocno trwa reakcja sprężyną (warstwa spoczynku i nasłuch ustępują jak przy klipie „hit”).
func _hit_busy() -> float:
	return clampf(absf(_hr_x.x) / (HIT_REACT.x * 0.25) + absf(_hr_x.z) / (HIT_REACT.z * 0.25), 0.0, 1.0)

## Sprężyna reakcji na pozie dwunożnego (`_pose_biped`, po klipach i ciosie).
func _apply_hit_spring(p: Dictionary, x: Vector4) -> void:
	var amp := HIT_REACT.x * _hit_amp()
	p["lean"] = float(p["lean"]) - x.x
	p["drop"] = float(p["drop"]) + absf(x.y)
	p["hk"] = float(p["hk"]) - 0.9 * clampf(absf(x.x) / maxf(amp, 0.001), 0.0, 1.0)     # głowa dostaje szarpnięcie z opóźnieniem tułowia
	var arms := Vector3(-x.z, 0.6 * absf(x.z), 0.0)
	p["hR"] = (p["hR"] as Vector3) + arms
	p["hL"] = (p["hL"] as Vector3) + arms
	p["shift"] = float(p["shift"]) - x.w

## Śmierć: odtwarza upadek, potem leży, zapada się i `finished` = true. Modele bez klipów kończą od razu.
## `from_side`: −1 / +1 strona świata, z której przyszło zabójcze trafienie (`hit_from` z kontraktu widoku), 0 = nieznana — wtedy upadek
## z profilu SPEC. Szarpnięcie idzie od strony trafienia, kierunek upadku wybiera `_death_flips` / DEATH_RUN_PX; do tego rozrzut osobnika
## z ziarna `life_seed` (ten sam wróg u każdego gracza pada tak samo).
## `drop`: m do gruntu pod stopami (view3d.gd, promień w świecie 2D), `fall_vy`: px/s w dół w chwili śmierci — zwłoki spadają (CORPSE_G).
## Modele deformowane (poza Ćmą, która opada wolno: MOTH_FALL) i Łupacz w tunelu (leży w nim) nie spadają.
func die(from_side := 0.0, drop := 0.0, fall_vy := 0.0) -> void:
	if _dead or _spec.get("immortal", false):
		return
	_capture_death_pose()
	_rest_side = 0.0
	_rest_past = false
	_rest_anew()
	_rest_fist.clear()
	_death_hanging = kind == "skoczek" and _inv_w > 0.5
	_death_charge = kind == "wolek" and _sp == 2
	_death_support_x = NAN
	_death_side = -1.0 if (hash([life_seed, kind]) & 1) == 0 else 1.0
	_let_go = (1.0 if _face >= 0.0 else -1.0) if _drag_w > 0.3 else 0.0
	if _foot_locks.size() == 1:
		_death_side = 1.0 if _foot_locks.has("Right") else -1.0
	_death_slide = clampf(_fwd_speed * PX * 0.065, -0.24, 0.46)
	_death_hit = false
	_death_rest = false
	_rest_at = INF
	_lie_from = 0.0
	var in_tunnel: bool = _spec.get("burrow_clips", false) and (_dig_dir != Vector2.ZERO or _cling)
	var moth := kind == "cma"
	var falls: bool = drop > 0.01 and (moth or not _is_non_mixamo()) and not in_tunnel
	_drop_total = drop if falls else 0.0
	_drop_v0 = maxf(fall_vy, 0.0) * PX if falls else 0.0
	_land_t = (sqrt(_drop_v0 * _drop_v0 + 2.0 * CORPSE_G * _drop_total) - _drop_v0) / CORPSE_G if falls else 0.0
	if moth:
		_moth_w0 = wing_deg
		_moth_lay = Vector3.ZERO
		if falls:
			_moth_fall = MOTH_FALL * lerpf(MOTH_FALL_VARY.x, MOTH_FALL_VARY.y, _vary_pick(34))
			_land_t = _drop_total / _moth_fall + MOTH_FALL_TAU
			for i in 4:                                                    # `death_drop` == _drop_total także przy krótkim upadku, w którym nie zdąży się rozpędzić
				var left := exp(-_land_t / MOTH_FALL_TAU)
				_land_t -= (_land_t - MOTH_FALL_TAU * (1.0 - left) - _drop_total / _moth_fall) / maxf(1.0 - left, 0.01)
	if in_tunnel or _is_non_mixamo():
		_death_slide = 0.0
	elif wall.is_valid() and absf(_death_slide) > 0.001:
		var dir := signf(_death_slide) * (-1.0 if _face < 0.0 else 1.0)
		var room := float(wall.call(dir, 1.0, 7.0, absf(_death_slide) / PX + 5.0))
		_death_slide = signf(_death_slide) * minf(absf(_death_slide), maxf(0.0, room - 5.0) * PX)
	if _spec.get("burrow_clips", false):
		_burrow_death_start(in_tunnel)
	_dead_from = _last_p.duplicate()
	for key in ["hR", "hL"]:
		if _squeeze_by != Vector3.ZERO and _dead_from.has(key):
			_dead_from[key] = (_dead_from[key] as Vector3) + _squeeze_by      # śmierć pod niskim stropem zaczyna się od obniżonych dłoni
	_dead_spring = _hr_x
	_hr_x = Vector4.ZERO
	_hr_v = Vector4.ZERO
	_hd_x = Vector2.ZERO
	_hd_v = Vector2.ZERO
	_hr_step_t = -1.0
	_hr_cap = 1.0
	_pl_x = 0.0
	_pl_v = 0.0
	_dead = true
	_dead_t = 0.0
	_clip = ""
	if _hull_mask != 7 & ~_shell and not _breaks.is_empty():
		_break_hull()                                  # przed ragdollem: jego kule i punkty podparcia biorą się z tej otoczki
	if kind != "corpse":
		_rag_land = INF
		_rag_edge = INF
		_rag_drop_v = 0.0
		_ragdoll = null
		# organizmy z deformacją mają dwa punkty bez kolizji — zawsze; pełne ciało tylko przy wolnym miejscu (tłum: Space.max_active,
		# Space.max_starts — wybuch kładzie wielu naraz, a dopasowanie do skóry rozkłada się na kolejne klatki)
		_rag_kick = Vector3(_death_slide * 3.0 - signf(from_side) * 1.3, 0.32, _death_side * 0.54)
		_rag_wait = not _is_non_mixamo() and rag_space != null and not rag_space.has_room()
		if not _rag_wait and not _spec.has("rig"):
			_start_ragdoll(_rag_kick)
	if _wolf != null:
		_wolf.die()
	_death_rel = signf(from_side) * (1.0 if _face >= 0.0 else -1.0)
	var dk: Dictionary = _spec.get("death", {})
	_death_dir = float(dk.get("dir", -1.0))
	if _death_rel != 0.0 and _death_flips():
		_death_dir = -1.0 if _death_rel < 0.0 or _fwd_speed > DEATH_RUN_PX else 1.0
	_death_var = Vector3(0.0, 0.0, 1.0)
	if not dk.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([kind, life_seed])
		_death_var = Vector3(rng.randf_range(-1.0, 1.0) * DEATH_JITTER.x, rng.randf_range(-1.0, 1.0) * DEATH_JITTER.y, 1.0 + rng.randf_range(-1.0, 1.0) * DEATH_JITTER.z)
	if not _spec.get("clips", false) and not _spec.has("death_dur"):
		finished = true

## Profil śmierci na plecy bez ręcznie ułożonych rąk, stóp i bioder ani broni w dłoni — kierunek upadku może wybrać strona trafienia.
func _death_flips() -> bool:
	var dk: Dictionary = _spec.get("death", {})
	if dk.is_empty() or _spec.has("death_blade") or float(dk.get("dir", -1.0)) < 0.0:
		return false
	for key in ["hands", "shift", "straighten"]:
		if dk.has(key):
			return false
	# upadek na kolana (`kpole`, Kapłan) trzyma stopy za biodrami w obu kierunkach, a na twarz DEATH_PRONE i tak podmienia `feet` —
	# bez tego wyjątku kula w plecy kładła go na plecy, w stronę strzelca
	return not dk.has("feet") or dk.has("kpole")

## Poza z chwili śmierci (DEATH_BLEND): lokalne pozy kości oraz przechył i obrót modelu, zanim zgasną IK, kotwice i sprężyna trafienia.
## Kości łańcuchów sprężyn pomijamy — prowadzi je symulator, a ich poza po nim nie jest celem.
func _capture_death_pose() -> void:
	_death_rot.clear()
	_death_pos = PackedVector3Array()
	if _tilt != null:
		_death_tilt0 = _tilt.transform
	if _pivot != null:
		_death_pivot0 = _pivot.transform
	if _sk == null or _is_non_mixamo():
		return
	var n := _sk.get_bone_count()
	if _death_skip.size() != n:
		_death_skip.resize(n)
		_death_skip.fill(0)
		for s in _spring_list():
			var root := _sk.find_bone(String(s[0]))
			var bone := _sk.find_bone(String(s[1]))
			while bone >= 0 and root >= 0:
				_death_skip[bone] = 1
				if bone == root:
					break
				bone = _sk.get_bone_parent(bone)
	for i in n:
		_death_rot.append(_sk.get_bone_pose_rotation(i))
		_death_pos.append(_sk.get_bone_pose_position(i))

## Ragdoll od tej chwili śmierci (`_rag_t0`): pchnięcie `kick` w układzie wroga, promienie ze skóry bieżącej pozy (`_fit_ragdoll`).
## Pijawka go nie ma: osuwa się do wody pozami kręgosłupa. Ćma też nie: ugięcie miękkiej bryły jest stałe (ok. 3 cm), czyli pół jej tułowia, i wbijało głowę w grunt.
func _start_ragdoll(kick: Vector3) -> void:
	if _leech != null or kind == "cma":
		return
	var soft: bool = _spec.has("deform")
	_ragdoll = Ragdoll.new(kind, null if soft else _sk, kick, _model_h * _scale, null if soft else rag_space)
	_rag_t0 = _dead_t
	_ragdoll.world_ok = _bdeath_frame == Transform3D.IDENTITY        # Łupacz w tunelu i na zboczu wykopu: kafle wykopu nie są ścianami
	if not soft and not _ragdoll.valid():
		_ragdoll = null
	elif not soft and is_inside_tree():
		_fit_ragdoll()

## Pełny ragdoll na pozie upadku (enemy_ragdoll.gd): korekta tułowia na `_tilt`, kości łańcuchów, na końcu otoczka skóry na gruncie
## układu — na innych zwłokach albo pomoście tylko w górę. Napęd tułowia słabnie po kontakcie z gruntem (RAG_TORSO_K); Łupacz
## w kłębku trzyma pozę (kula jest sztywna).
func _apply_ragdoll() -> void:
	var t0 := Time.get_ticks_usec()
	_ragdoll_step()
	stat_rag_usec += Time.get_ticks_usec() - t0

static var stat_rag_usec := 0              ## dev (--perfkill): łączny czas ragdolli zwłok w µs

func _ragdoll_step() -> void:
	if _rag_wait and _sk != null and is_inside_tree() and rag_space != null and rag_space.has_room():
		_rag_wait = false
		# dołącza w locie: po klatce czy dwóch (limit startów) z pchnięciem trafienia, później ruch niesie już poza upadku
		_start_ragdoll(_rag_kick if _dead_t <= RAG_KICK_LATE else Vector3.ZERO)
	if _ragdoll == null or not _ragdoll.valid() or _sk == null or not is_inside_tree():
		_rest_blade()
		return
	_ragdoll.solid = not finished
	if float((_spec.get("death", {}) as Dictionary).get("back", 0.0)) > 0.0:
		# szeroki Rzeźnik: kamera po stronie +z, gdy patrzy w prawo. Co klatkę: zabity w odwrocie dostaje nowy zwrot dopiero w pierwszej pozie zwłok
		_ragdoll.depth = REST_BLADE_DEPTH if _face_goal > 0.0 else Vector2(-REST_BLADE_DEPTH.y, -REST_BLADE_DEPTH.x)
		if _ragdoll.pos.is_empty() and _dead_t - _pose_dt > RAG_KICK_LATE:      # pierwszy krok fizyki w trakcie upadku albo po nim (tłum, poza
			_ragdoll.own_px = RAG_OWN_PX                 # kadrem): sam klip wpadł w mur całym ciałem, a teraz mur je wypycha
			_ragdoll.impulse = Vector3.ZERO              # bez pchnięcia sprzed kilku sekund
			_rag_t0 = _dead_t
			if _lie_from == _dead_t:                     # dopiero wchodzi w kadr: od pierwszej klatki poza z fizyki, bez wychodzenia z muru na oczach gracza
				_rag_t0 -= RAG_SLIDE
				_ragdoll.warm = RAG_WARM
			_lie_from = _dead_t
	var frame := _bdeath_frame if kind == "lupacz" else Transform3D.IDENTITY
	var rag_t := _dead_t - _rag_t0               # udział fizyki rośnie od startu ragdolla — spóźniony nie przeskakuje z pozy klipu
	var late: bool = _ragdoll.own_px < INF       # w tłumie, na oczach gracza: wysuwa się z muru, a nie przeskakuje
	var weight := smoothstep(0.0, RAG_SLIDE if late else 0.12, rag_t)
	var torso_k := RAG_TORSO_K.x
	var free := 0.0
	var limb := 1.0
	var hold := false
	if kind == "lupacz" and _bdeath_mode == "ball":
		weight *= 0.12
	else:
		# upadek na zwłoki albo pomost kończy się wcześniej niż na gruncie z animacji: dalsza choreografia (i poza odniesienia stawów)
		# zepchnęłaby ciało z podpory, więc od lądowania prowadzi poza z jego chwili
		var anim := _land_t if _land_t > 0.0 else _contact_at() * _death_dur()
		var contact := minf(anim, minf(_rag_land, _rag_edge))
		hold = _rag_land < anim
		free = smoothstep(contact, contact + RAG_RELAX, _dead_t)
		limb = 1.0 - smoothstep(contact + RAG_RELAX, contact + RAG_RELAX + RAG_FADE, _dead_t)
		torso_k = lerpf(RAG_TORSO_K.x, RAG_TORSO_K.y, free) * limb
	_ragdoll.apply(self, _sk, _tilt, frame, _pose_dt, weight, weight if late else smoothstep(0.0, 0.08, rag_t), _dead_t < _land_t, torso_k, free, limb, hold)
	if _ragdoll.supported:
		_rag_land = minf(_rag_land, _dead_t)
	if _ragdoll.over_drop:
		_rag_edge = minf(_rag_edge, _dead_t)
	# Resztę skóry pod gruntem (poza punktami skóry z fizyki) wyrównuje otoczka: ciało w górę, a na gołym gruncie także w dół.
	# Przy uskoku wysokość liczy się nad podporą pod każdym punktem skóry (ragdoll `ground_y`), nie nad gruntem pod stopami.
	_rag_full_t -= _pose_dt
	var low := _hull_lowest_in(frame, true, _ragdoll if _ragdoll.edge else null)
	if is_finite(low):
		var lift := 0.003 - low
		if _ragdoll.supported or (_ragdoll.edge and low > RAG_PULL):
			lift = maxf(lift, 0.0)
		# w górę od razu (skóra nie wchodzi w grunt), w dół nie szybciej niż swobodny spadek: wróg zabity w locie kroku (Mimik w marszu
		# ma obie stopy w górze) opada, a nie przeskakuje na grunt w jednej klatce
		_rag_drop_v = _rag_drop_v + 9.81 * _pose_dt if lift < 0.0 else 0.0
		lift = maxf(lift, -_rag_drop_v * _pose_dt)
		_tilt.position += frame.basis.y * lift
	if _ragdoll.propped() and _spec.has("skirt"):
		_lay_cloth()
	_rest_blade()                                # po podparciu skóry (broni nie liczy): inaczej podniesione ciało zabrałoby tasak w powietrze

## Przejście z pozy z chwili śmierci w pozę upadku (DEATH_BLEND), potem rozpęd, ragdoll i spoczynek (`_finish_death_pose`).
func _blend_death_entry() -> void:
	if not _dead or _tilt == null or _pivot == null:
		return
	if _dead_t < DEATH_BLEND:
		var k := smoothstep(0.0, DEATH_BLEND, _dead_t)
		if _sk != null and _death_rot.size() == _sk.get_bone_count():
			for i in _death_rot.size():
				if _death_skip[i] == 1:
					continue
				_sk.set_bone_pose_rotation(i, _death_rot[i].slerp(_sk.get_bone_pose_rotation(i), k))
				_sk.set_bone_pose_position(i, _death_pos[i].lerp(_sk.get_bone_pose_position(i), k))
		_tilt.transform = _death_tilt0.interpolate_with(_tilt.transform, k)
		_pivot.transform = _death_pivot0.interpolate_with(_pivot.transform, k)
		# podparcie otoczką skóry liczyła funkcja pozy dla pozy upadku, a mieszanka z pozą z chwili śmierci (kończyny z IK przy gruncie, przechył
		# bez podparcia) schodziła pod podłogę (Skoczek ok. 10 cm, Mimik w marszu 8 cm) — jeszcze raz, pełnym przebiegiem (Łupacz ma własne)
		if _spec.get("death_floor", false) and not _spec.get("burrow_clips", false) and is_inside_tree():
			_tilt.position.y += _floor_penetration(false, true)
	if not _is_non_mixamo():
		_finish_death_pose()

## s od śmierci, po których zwłoki leżą: koniec upadku albo lądowanie, jeśli spadały dłużej.
func _settle_t() -> float:
	return maxf(_death_dur(), _land_t)

## …a gdy fizyka Rzeźnika dołączyła później albo wrócił w kadr, zanim zastygł (`_lie_from`): ta chwila. Od niej ciało ma czas na ułożenie i dopiero potem leży.
func _calm_t() -> float:
	return maxf(_settle_t(), _lie_from)

## s od śmierci, od których liczą się `corpse_hold` i CORPSE_SINK: koniec upadku, a z ragdollem — zastygnięcie zwłok, najpóźniej RAG_FALL_MAX
## po upadku. Ciało spadające z kładki leci dłużej niż animacja i nie może zacząć znikać w powietrzu.
func _lie_t() -> float:
	var settle := _calm_t()
	if _ragdoll == null or _is_non_mixamo():
		return settle
	return minf(maxf(settle, _rest_at), settle + RAG_FALL_MAX)

## m, o ile zwłoki są już niżej niż w chwili śmierci (view3d.gd odejmuje to od pozycji modelu).
func death_drop() -> float:
	if not _dead or _drop_total <= 0.0:
		return 0.0
	if kind == "cma":
		return minf(_moth_fall * (_dead_t - MOTH_FALL_TAU * (1.0 - exp(-_dead_t / MOTH_FALL_TAU))), _drop_total)
	return minf(_drop_v0 * _dead_t + 0.5 * CORPSE_G * _dead_t * _dead_t, _drop_total)

## Łupacz: jak pada (z kłębka, z grzbietu czy na nogach) i w jakim układzie gruntu leży.
func _burrow_death_start(in_tunnel: bool) -> void:
	var Mole = EnemyDefs.Mole
	_bdeath_lift = 0.0
	_bdeath_frame = Transform3D.IDENTITY
	if _ball_sp == Mole.SP_CURL or _ball_sp == Mole.SP_ROLL:
		_bdeath_mode = "ball"
		_bdeath_clip_t = _qlen("curl") if _ball_sp == Mole.SP_ROLL else minf(_t - _ball_t0, _qlen("curl"))
		return
	if _ball_sp == Mole.SP_BELLY:
		_bdeath_mode = "back"
		_bdeath_clip_t = fmod(_t - _ball_t0, _qlen("belly_up")) if _qhas("belly_up") else 0.0
		return
	_bdeath_mode = "stand"
	_bdeath_clip_t = 0.0
	if _dig_shown and (in_tunnel or _surf != Vector2.ZERO):
		# ten sam układ co `_lean_to` (bez pchnięcia po ciosie): stopy modelu na ścianie tunelu albo na zboczu
		var b := Basis(Vector3.BACK, _dig_pitch)
		var mid := Vector3(0.0, DIG_MID_PX * PX, 0.0)
		_bdeath_frame = Transform3D(b, mid - b * mid + b * Vector3(0.0, -_dig_sink * PX, 0.0))

## Śmierć Łupacza (zob. BURROW_DEATH_TIP): szarpnięcie od kuli, przewrót na kopułę skorupy (oś SPEC `belly_y` jak w SP_BELLY), łapy młócą
## (`belly_up`) coraz wolniej i zamierają; zwinięty kłębek zostaje kłębkiem. Najniższy punkt skóry leży na gruncie układu z chwili śmierci.
func _pose_burrow_death() -> void:
	if _hull_mask != 7 & ~_shell:                    # u klienta wiadomość o pękniętej płycie bywa o klatkę później niż śmierć
		_break_hull()
		if _ragdoll != null and is_inside_tree():
			_fit_ragdoll()
	var dd := _death_dur()
	var u := clampf(_dead_t / dd, 0.0, 1.0)
	_pivot.basis = Basis.from_scale(Vector3.ONE * _scale)
	var body := Transform3D.IDENTITY
	var clip := "belly_up"
	if _bdeath_mode == "ball":
		clip = "curl"
		_bdeath_clip_t = minf(_bdeath_clip_t + _pose_dt, _qlen("curl"))         # zwijał się: dokończa zwijanie
		body = _death_tilt0
		var brake := clampf(_dead_t / 0.42, 0.0, 1.0)
		body.basis = Basis(Vector3.BACK, -_death_slide * 2.0 * brake * (2.0 - brake)) * body.basis
	else:
		var tip := 1.0 if _bdeath_mode == "back" else smoothstep(BURROW_DEATH_TIP.x, BURROW_DEATH_TIP.y, u)
		var flail := 1.0 - smoothstep(BURROW_DEATH_FLAIL.x, BURROW_DEATH_FLAIL.y, u)
		var c := Vector3(0.0, float(_spec.get("belly_y", 0.4)) * _scale, 0.0)
		var on_side := _bdeath_mode == "stand" and _drop_total == 0.0 and absf(_fwd_speed) < 20.0 and _bdeath_frame == Transform3D.IDENTITY
		var arc := deg_to_rad(112.0) if on_side else PI
		var rebound := sin(PI * smoothstep(0.37, 0.63, u)) - 0.32 * sin(PI * smoothstep(0.63, 0.88, u))
		var b := Basis(Vector3.BACK, BELLY_WOBBLE * sin(_dead_t * 9.0) * tip * flail) * Basis(Vector3.BACK, _bare_lean() * tip) * Basis(Vector3.RIGHT, _death_side * (arc * tip + 0.17 * rebound))
		body = Transform3D(b, c - b * c)
		_bdeath_clip_t += _pose_dt * flail
	_tilt.transform = _bdeath_frame * body
	if _qhas(clip):
		_ap.assigned_animation = clip
		_ap.seek(fmod(_bdeath_clip_t, _qlen(clip)) if clip == "belly_up" else _bdeath_clip_t, true)
	# szarpnięcie od kuli: grzbiet garbi się, łeb odskakuje od strony trafienia (z przodu — w górę)
	var jerk := smoothstep(0.0, 0.06, _dead_t) * (1.0 - smoothstep(0.06, 0.32, _dead_t))
	if jerk > 0.0 and _bdeath_mode != "ball":
		_burrow_rig()
		if _burrow_bones[0] >= 0 and _burrow_bones[1] >= 0:
			_rot_world(_burrow_bones[0], Vector3.BACK, BURROW_DEATH_JERK.x * jerk)
			_rot_world(_burrow_bones[1], Vector3.BACK, -BURROW_DEATH_JERK.y * jerk)
		if _burrow_bones[2] >= 0:
			_rot_world(_burrow_bones[2], Vector3.BACK, BURROW_DEATH_JERK.z * jerk * (1.0 if _death_rel >= 0.0 else -1.0))
	# podparcie: najniższy punkt skóry na gruncie (y = 0 układu gruntu) — w ruchu co klatkę, leżące zwłoki stoją, więc wartość zostaje
	if is_inside_tree() and (_dead_t <= dd + _pose_dt or _bdeath_lift == 0.0):
		var lowest := _hull_lowest_in(_bdeath_frame)
		if is_finite(lowest):
			_bdeath_lift = -lowest
	_tilt.position += _bdeath_frame.basis.y * _bdeath_lift
	_sink(_dead_t - _settle_t())
	_tilt.position.y += _sink_y

## Najniższy punkt otoczki skóry w układzie `frame` (przestrzeń węzła wroga): y wzdłuż osi y układu (INF bez otoczki).
## fast: pełny przebieg co RAG_FULL_EVERY s, pomiędzy tylko próbki do RAG_BAND nad najniższą, najwyżej RAG_CAND najniższych
## (ragdoll w każdej klatce upadku); kandydaci uniesieni ponad RAG_STALE — ciało obróciło się szybciej — od razu pełny przebieg.
## ground: ragdoll przy uskoku — wysokość punktu nad podporą pod nim (`ground_y`), nie nad y = 0.
func _hull_lowest_in(frame: Transform3D, fast := false, ground: Ragdoll = null) -> float:
	if _hull.is_empty():
		_prepare_hull()
	var skin := _skin_in(frame.affine_inverse() * global_transform.affine_inverse() * _sk.global_transform)
	var lowest := INF
	if fast and not _rag_cand.is_empty() and _rag_full_t > 0.0:
		if ground == null:
			lowest = skin.lowest_of(_rag_cand)
		else:
			for i in _rag_cand:
				var q := skin.at(i)
				lowest = minf(lowest, q.y - ground.ground_y(q))
		if lowest < RAG_STALE:
			return lowest
		lowest = INF
	# broń zwłok leży sama (`_rest_blade`), nie podpiera ciała; tkanina — gdy ciało oparło się o stopień albo ścianę
	var light := _light_skin if _ragdoll != null and _ragdoll.propped() and _light_skin.size() == _hull.size() else _weapon_skin
	if not fast and ground == null:
		return skin.lowest(light)
	var ys := skin.heights(light)
	for i in ys.size():
		if ground != null and ys[i] != INF:
			ys[i] -= ground.ground_y(skin.at(i))
		lowest = minf(lowest, ys[i])
	if fast:
		_rag_full_t = RAG_FULL_EVERY
		_rag_cand.clear()
		var band := []
		for i in ys.size():
			if ys[i] < lowest + RAG_BAND:
				band.append(i)
		if band.size() > RAG_CAND:
			band.sort_custom(func(a: int, b: int) -> bool: return ys[a] < ys[b])
			band.resize(RAG_CAND)
		for i: int in band:
			_rag_cand.append(i)
	return lowest

## Próbki otoczki, na których nie stoją zwłoki oparte o stopień albo ścianę (`_light_skin`): broń, ogon i tkanina SPEC `skirt`. Klip kładzie ciało
## płasko, a tu tułów zostaje wyżej, obrócony, i wciska rąbek pod kolana: liczony jak ciało trzymał Rzeźnika przy stopniu do 0,46 m nad ziemią,
## a Kapłana pod ścianą do 1,2 m. Tkaninę kładzie na podłodze `_lay_cloth`.
func _mark_light_skin(mains: PackedInt32Array) -> void:
	if not _light_cache.has(_hull_key):
		var marks := PackedByteArray()
		marks.resize(_hull.size())
		marks.fill(0)
		var cloth := PackedInt32Array()
		var skirt := String((_spec.get("skirt", {}) as Dictionary).get("name", ""))
		for i in marks.size():
			if skirt != "" and String(_sk.get_bone_name(mains[i])).begins_with(skirt + "_"):
				cloth.append(i)
				marks[i] = 1
			elif i < _weapon_skin.size() and _weapon_skin[i] == 1:
				marks[i] = 1
		_light_cache[_hull_key] = [marks, cloth]
	_light_skin = _light_cache[_hull_key][0]
	_cloth = _light_cache[_hull_key][1]

## Tkanina SPEC `skirt` zwłok opartych o stopień albo ścianę na podłodze, a nie pod nią: tułów obrócony fizyką wciskał ją w grunt już po
## `_chains_above_floor`, a brzeg płata jest grubszy niż jego kości, więc łańcuchy idą w górę, aż się zmieści.
func _lay_cloth() -> void:
	var up := 0.0
	for n in CLOTH_TRIES:
		_chains_above_floor(up)
		var deep := -_skin_in(global_transform.affine_inverse() * _sk.global_transform).lowest_of(_cloth)
		if deep <= 0.0:
			return
		up += deep

## Promienie ragdolla ze skóry w chwili śmierci (enemy_ragdoll.gd `fit_skin`): otoczka w układzie gruntu i główna kość każdej próbki.
func _fit_ragdoll() -> void:
	if _hull.is_empty():
		_prepare_hull()
	var frame := _bdeath_frame if kind == "lupacz" else Transform3D.IDENTITY
	var to := frame.affine_inverse() * global_transform.affine_inverse() * _sk.global_transform
	var skin := _skin_in(to)
	var points := PackedVector3Array()
	points.resize(_hull.size())
	for i in _hull.size():
		points[i] = skin.at(i)
	var mains := _hull_mains()
	# metrowe ostrze liczone jak skóra dłoni podpierało rękę: prawa leżała na plecach zwłok, a tasak sterczał w górę (`_weapon_skin`)
	_ragdoll.fit_skin(_sk, to, points, mains, _death_skip, _weapon_skin)
	_mark_light_skin(mains)
	_rag_cand.clear()

## Powrót do życia (respawn / reset wroga).
func revive() -> void:
	_paw_at = -1.0
	moth_snap = kind == "cma"
	moth_sit = 0.0
	moth_lamp = Vector4.ZERO
	moth_up = Vector3.ZERO
	moth_fwd = Vector3.ZERO
	if _wolf != null:
		_wolf = WolfMotion.new(self)
	if _blind != null:
		_blind = BlindMotion.new(self)
	if _vein_rig != null:
		_vein_rig.reset()
	_run_t = 0.0
	_clear_pins()
	_shell = 7                                     # model z puli: skorupa cała, dopóki stan nie powie inaczej
	for i in _plate_mats:
		(_plate_mats[i] as ShaderMaterial).set_shader_parameter("raw_amt", 0.0)
	_clean_maw()
	_calm_hands()
	_let_go = 0.0
	if _spec.has("edge_feet"):
		_drag_forget()
	_break_snap = true
	if _hull_mask != 0:
		_shell = 7
		_break_hull()
	if _claw_hits != [0, 0]:
		_claw_hits = [0, 0]
		for m in _mats:
			(m as ShaderMaterial).set_shader_parameter("claw_gore", PackedVector4Array([Vector4.ZERO, Vector4.ZERO]))
	_ragdoll = null
	_rag_wait = false
	_hr_x = Vector4.ZERO
	_hr_v = Vector4.ZERO
	_hd_x = Vector2.ZERO
	_hd_v = Vector2.ZERO
	_hr_step_t = -1.0
	_hr_cap = 1.0
	_pl_x = 0.0
	_pl_v = 0.0
	_chop_prev = -1.0
	_low_w = Vector2.ZERO
	_cleave_need = 0.0
	_blade_was = Vector3.ZERO
	_blade_side = Vector3.ZERO
	_blade_flip = 0.0
	_wall_w = 1.0
	_sq_room = INF
	_sq_fb = 0.0
	_sq_wall = 0.0
	_sq_v = 0.0
	_blade_turn = 0.0
	_react_reset()
	_climb_reset()
	if _spec.has("ears"):                 # zabity w zapowiedzi albo krzyku: po restarcie uszy i oczy od spokoju
		_calm_ears()
	_clear_wounds()
	_death_hanging = false
	_death_dir = 0.0
	corpse_hold = CORPSE_HOLD
	_death_hit = false
	_death_rest = false
	_rest_at = INF
	_lie_from = 0.0
	_death_slide = 0.0
	_fade_corpse(0.0)
	_death_rel = 0.0
	_death_var = Vector3(0.0, 0.0, 1.0)
	_death_rot.clear()
	_death_pos = PackedVector3Array()
	_drop_total = 0.0
	_drop_v0 = 0.0
	_land_t = 0.0
	_bdeath_mode = ""
	_bdeath_frame = Transform3D.IDENTITY
	_bdeath_lift = 0.0
	_back_level = -1.0
	_back_lift = Vector3.ZERO
	_back_up = 0.0
	_ball_sp = 0
	_ball_ang = 0.0
	_roll_exit_age = INF
	_burrow_clip = ""
	_burrow_previous = ""
	_burrow_sub_time = 0.0
	_grab_warned = false
	_grab_miss = 0.0
	_roll_drop = false
	_burrow_from.clear()
	_burrow_gait = "walk"
	_burrow_turn = 0.0
	_tunnel_phase = 0.0
	_tunnel_move = 0.0
	_dig_shown = false
	_dig_locks.clear()
	_landing_t = 10.0
	_landing_strength = 0.0
	_drop_fall = false
	_climb_on = false
	_hop_on = false
	_lj_t = 10.0
	_lj_w = 0.0
	_motion_name = ""
	_motion_wind_clock = 0.0
	_motion_remaining = NAN
	_motion_duration = 0.0
	_motion_weight = 0.0
	_motion_values.clear()
	_motion_pending = ""
	_throw_boulder = false
	_throw_crate_rel = Vector2.ZERO
	if _throw_rock != null:
		_throw_rock.visible = false
	_contact_frame = false
	_grounded_hint = -1
	_target_world_y = NAN
	_airborne = false
	_air_w = 0.0
	_foot_locks.clear()
	_q_anchor.clear()
	_steps.clear()
	_foot_ease.clear()
	_foot_world.clear()
	_wake_t = INF
	_wake_start = false
	_eye_open = 1.0
	_dead_spring = Vector4.ZERO
	_dead = false
	_dead_t = 0.0
	_clip = ""
	finished = false
	_tilt.basis = Basis.IDENTITY
	_tilt.position = Vector3.ZERO
	_burn_on = false
	_char_amt = 0.0
	if _spec.get("morph", false):
		_morph_reset()

## Oczy Mimika: dwie świecące kulki przy głowie (model gracza nie ma świecących pikseli w teksturze).
## Lampa na skorupie (SPEC `back_lamp`): punkt z pozy spoczynkowej kości przeniesiony do jej bieżącej pozy; płomień benzyny lekko
## migocze. Po rozbiciu płyty zadu (lampa pęka, grzbiet płonie — enemy_mole.gd) i po śmierci dogasa przez BACK_LAMP_FADE s.
func _place_back_lamp(delta: float) -> void:
	_back_t += delta
	var rest := _sk.get_bone_global_rest(_back_bone)
	var pose := _sk.get_bone_global_pose(_back_bone)
	var spot: Vector3 = _spec["back_lamp"]["at"]
	if not _breaks.is_empty():
		spot = spot.lerp(_spec["back_lamp"]["bare"], _broken(2))      # zad odpadł: resztka benzyny pali się na odartym grzbiecie, a nie w powietrzu nad nim
	var at: Vector3 = _sk.global_transform * (pose * (rest.affine_inverse() * spot))
	var lit := _back_on and not _dead
	if _back_level < 0.0:
		_back_level = 1.0 if lit else 0.0
	else:
		_back_level = move_toward(_back_level, 1.0 if lit else 0.0, delta / (BACK_LAMP_RISE if lit else BACK_LAMP_FADE))
	_back_lamp.visible = _back_level > 0.0
	_back_glow.visible = _back_level > 0.0 and (_breaks.is_empty() or _shell & 4 != 0)      # klosz odpadł z bryłą: dogasa samo światło
	var up := clampf(-_tilt.basis.y.y, 0.0, 1.0) if _ball_sp == EnemyDefs.Mole.SP_BELLY and not _dead else 0.0      # zabity: bez podniesienia, inaczej gasnąca lampa rozbłyskiwała w upadku
	var hip := _sk.get_bone_global_pose(_back_bone).origin
	var chest := _sk.get_bone_global_pose(_back_chest).origin
	_back_rear = (chest - hip).normalized().y
	var rear := smoothstep(0.35, 0.65, _back_rear) if is_finite(_motion_remaining) and not _dead and _sp == 0 else 0.0
	_back_lift = _back_lift.lerp(BACK_LAMP_BELLY * up + BACK_LAMP_REAR * Vector3(signf(_face), 1.0, 1.0) * rear, 1.0 - exp(-14.0 * delta))
	_back_up = lerpf(_back_up, up, 1.0 - exp(-14.0 * delta))
	_back_lamp.omni_range = lerpf(BACK_LAMP_RANGE, BACK_LAMP_BELLY_RANGE, _back_up)
	_back_lamp.global_position = at + _back_lift
	if (_burrow_clip == "grip" and _burrow_sub_time == 0.0) or _grab_miss > 0.0:      # wraca pod ziemię: światło schodzi z nim
		_back_lamp.global_position.y = maxf(_back_lamp.global_position.y, global_position.y + BACK_LAMP_GROUND)
	_back_dark = move_toward(_back_dark, 0.0, delta / BACK_LAMP_FADE) if _dead else 1.0 - _back_level
	_back_glow.global_position = at
	var k := pow(_back_level, 1.4)
	if not lit:
		k *= 1.0 - 0.45 * smoothstep(0.0, 0.2, 1.0 - _back_level) * (0.5 + 0.5 * sin(_back_t * 27.0))      # resztka benzyny: płomień rwie się coraz niżej
	(_back_glow.material_override as StandardMaterial3D).emission_energy_multiplier = 2.5 * k
	var jolt := DIG_LAMP_DIP * exp(-_dig_age * 9.0) * (0.75 + 0.25 * sin(_back_t * 61.0)) if _sp < 0 and _dig_dir != Vector2.ZERO else 0.0
	k *= 1.0 + BACK_LAMP_UP * _back_up
	_back_lamp.light_energy = BACK_LAMP_ENERGY * (0.86 + 0.1 * sin(_back_t * 9.3) + 0.06 * sin(_back_t * 23.1)) * (1.0 - jolt) * k     # cios: płomień szarpie się z grzbietem

## Światło własne skóry (`sil`) i surowego ciała bez lampy: rośnie, gdy ona dogasa. Na zwłokach wraca do zwykłej, ledwie widocznej sylwetki.
func _back_sil() -> float:
	var cfg: Dictionary = _spec["back_lamp"]
	var k := _back_dark if _back_level >= 0.0 else 0.0 if _back_on else 1.0
	for i in _plate_mats:
		(_plate_mats[i] as ShaderMaterial).set_shader_parameter("raw_sil", float(cfg["raw"]) * k)
	return lerpf(0.06, float(cfg["sil"]), k) + BACK_LAMP_BELLY_SIL * _back_up

## Pod ziemią nic nie widać, więc nic się nie dopala: wychodzi z lampą zgodną ze stanem płyty i od razu w swoją stronę (view3d.gd).
func burrow_gone() -> void:
	_paw_at = -1.0
	_break_snap = true
	_burrow_clip = ""
	_back_level = -1.0
	_back_lift = Vector3.ZERO
	_back_up = 0.0

## Miejsce lampy na grzbiecie w świecie: stąd pali się ogień po jej rozbiciu (view3d.gd `mirror_burning`).
func back_point() -> Vector3:
	return _back_glow.global_position if _back_glow != null and _back_glow.is_inside_tree() else global_position

## Połysk jednego oka (`side` −1 / 1), wspólny dla modelu wroga i leżącego ciała (corpse3d.gd).
static func make_glint(side: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * GLINT_HALF * 2.0
	mi.mesh = quad
	var sm := ShaderMaterial.new()
	sm.shader = PipeWarm.shader(GLINT_SHADER)
	sm.set_shader_parameter("bias", GLINT_BIAS)
	sm.set_shader_parameter("facing", GLINT_FACE)
	sm.set_shader_parameter("gain", GLINT_LIT)
	mi.material_override = sm
	mi.extra_cull_margin = 0.2
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("side", side)
	return mi

## Małe światło oczu bez cienia (SPEC `eye_light`) — wspólne dla modelu wroga i wstającego ciała (corpse3d.gd `_rise_glow`).
static func make_eye_light(cfg: Dictionary, col: Color) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.omni_range = float(cfg.get("range", EYE_LIGHT_RANGE))
	l.omni_attenuation = float(cfg.get("atten", 1.0))
	l.light_volumetric_fog_energy = float(cfg.get("fog", 1.0))
	l.light_energy = 0.0
	l.shadow_enabled = false
	l.visible = false
	return l

## Stawia połysk w punkcie `at` widocznego oka (układ szkieletu w spoczynku). `to`: ten układ w pozie → rodzic plamki; `size` — skala.
static func put_glint(g: Node3D, to: Transform3D, at: Vector3, size := 1.0) -> void:
	var sight := Basis.looking_at(Vector3(-1.0, 0.0, -GLINT_SIDE * float(g.get_meta("side"))))      # +Z węzła = kierunek, w którym patrzy oko
	g.transform = Transform3D((to.basis.orthonormalized() * sight).scaled(Vector3.ONE * size), to * at)

## Ile połysku widać z kierunku `to_cam` (od oka do kamery): 0 — oko odwrócone, 1 — pełny. Ta sama reguła co w GLINT_SHADER, dla testów.
static func glint_face(g: Node3D, to_cam: Vector3) -> float:
	var at: Vector2 = ((g as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("facing")
	return smoothstep(at.x, at.y, g.global_basis.z.normalized().dot(to_cam.normalized()))

## Oczy, które widać na modelu postaci gracza: [strona −1, strona +1] względem kości głowy w spoczynku (`origin`). Twarz Meshy (od 1.7.939) ma oczy
## na skórze (`body`), 2 cm przed schowanymi w głowie gałkami `low-poly` (`eyes`), a maska hazmatu — szkła (`visor_glass`). Bez nich: `eyes`.
static func glint_points(model: Node3D, eyes: Array, origin: Vector3, key: String) -> Array:
	if _glints_of.has(key) or eyes.size() != 2:
		return _glints_of.get(key, eyes)
	var out := eyes.duplicate()
	var glass := model.find_child("visor_glass", true, false) as MeshInstance3D
	var skin := model.find_child("body", true, false) as MeshInstance3D
	if glass != null and glass.mesh != null:
		var box := [AABB(), AABB()]
		var seen := [false, false]
		for s in glass.mesh.get_surface_count():
			for v: Vector3 in glass.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var p := glass.transform * v - origin
				var i := 1 if p.z > 0.0 else 0
				box[i] = (box[i] as AABB).expand(p) if seen[i] else AABB(p, Vector3.ZERO)
				seen[i] = true
		for i in 2:
			if seen[i]:
				out[i] = (box[i] as AABB).get_center() + Vector3.RIGHT * GLINT_OUT
	elif skin != null and skin.mesh != null:
		var tri := skin.mesh.generate_triangle_mesh()
		var inv := skin.transform.affine_inverse()
		for i in 2:
			var e: Vector3 = eyes[i]
			var hit := tri.intersect_ray(inv * (origin + Vector3(0.5, e.y, e.z)), inv.basis * Vector3.LEFT) if tri != null else {}
			if not hit.is_empty():
				out[i] = Vector3((skin.transform * (hit["position"] as Vector3)).x - origin.x + GLINT_OUT, e.y, e.z)
	_glints_of[key] = out
	return out

## Obrót głowy przebranego (świat) `t` s od chwili, gdy padł na niego snop: najpierw patrzy w światło, potem odwraca twarz. `f` — przód ciała
## (poziomo), `face` — dokąd patrzy twarz w tej pozie; w światło patrzy na wprost, choć nad opuszczoną bronią głowa jest schylona.
static func light_turn(t: float, back: bool, f: Vector3, face: Vector3) -> Quaternion:
	var to := _aside(f, LOOK_BACK_YAW if back else LOOK_YAW, 0.0)
	var yaw := Quaternion(f, to)                  # osobno wokół pionu, osobno w górę: jeden obrót schylonej twarzy przechylał głowę na bark
	var look := Quaternion((yaw * face).normalized(), to) * yaw
	var away := Quaternion(f, _aside(f, -AVERT_YAW, -AVERT_PITCH))
	var q := Quaternion.IDENTITY.slerp(look, smoothstep(0.0, LOOK_IN, t)).slerp(away, smoothstep(LOOK_END, LOOK_END + LOOK_OUT, t))
	return q if q.w >= 0.0 else -q                # kąt zawsze poniżej 180°

## Błysk oczu przebranego, 0..1: dopiero gdy głowa zwróci się do światła. Od pierwszej klatki, z twarzą jeszcze bokiem, plamka wystawała za nos.
static func light_flash(t: float) -> float:
	return smoothstep(LOOK_IN * 0.5, LOOK_IN, t)

## `f` obrócone o `yaw`° ku kamerze i `pitch`° w górę.
static func _aside(f: Vector3, yaw: float, pitch: float) -> Vector3:
	var a := deg_to_rad(yaw)
	var b := deg_to_rad(pitch)
	return ((f * cos(a) + Vector3.BACK * sin(a)).normalized() * cos(b) + Vector3.UP * sin(b)).normalized()

## Przód gałek ocznych modelu postaci gracza (siatka `low-poly`, schowana w głowie): [strona −1, strona +1] względem kości głowy w spoczynku.
## Każdy strój ma je gdzie indziej. Od nich liczą się skronie dla ran (`_on_temple`) i widoczne oczy (`glint_points`). Bez siatki oczu: [].
static func human_eyes(model: Node3D, sk: Skeleton3D, head: int, key: String) -> Array:
	if _eyes_of.has(key):
		return _eyes_of[key]
	var out := []
	var mi := model.find_child("low-poly", true, false) as MeshInstance3D
	if mi != null and mi.mesh != null:
		var o := sk.get_bone_global_rest(head).origin
		var lo := [Vector3.INF, Vector3.INF]
		var hi := [-Vector3.INF, -Vector3.INF]
		for s in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var p := mi.transform * v - o
				var i := 1 if p.z > 0.0 else 0
				lo[i] = (lo[i] as Vector3).min(p)
				hi[i] = (hi[i] as Vector3).max(p)
		if (lo[0] as Vector3).is_finite() and (lo[1] as Vector3).is_finite():
			for i in 2:
				var c: Vector3 = ((lo[i] as Vector3) + (hi[i] as Vector3)) * 0.5
				out.append(Vector3((hi[i] as Vector3).x - EYE_SET, c.y, c.z))
	_eyes_of[key] = out
	return out

## Kolor żaru oczu i światła z pyska: SPEC `eye_color` [r, g, b] albo domyślny pomarańczowy.
func _eye_color(fallback: Color) -> Color:
	var c: Array = _spec.get("eye_color", [])
	return Color(float(c[0]), float(c[1]), float(c[2])) if c.size() == 3 else fallback

## Środek oka w pozie spoczynkowej szkieletu (`side`: −1 / 1).
func _eye_rest(side: float) -> Vector3:
	if _human_eyes.size() == 2:
		return _sk.get_bone_global_rest(_eye_bone).origin + (_human_eyes[1 if side > 0.0 else 0] as Vector3)
	var off: Array = _spec.get("eye_off", [0.085, 0.115, 0.035])
	var mid := float(off[3]) if off.size() > 3 else 0.0                  # środek między oczami w bok od kości (głowa modelu poza osią kości)
	return _sk.get_bone_global_rest(_eye_bone).origin + _eye_fwd * float(off[0]) + Vector3.UP * float(off[1]) + _eye_side * (mid + float(off[2]) * side)

func _place_eyes() -> void:
	# oczy: przesunięcie względem kości głowy (`_eye_bone`) w pozie spoczynkowej (przód, góra, rozstaw modelu — osie `_eye_fwd` / `_eye_side`),
	# obracane razem z głową, przeliczone z przestrzeni szkieletu do węzła modelu (szkielet w GLB może mieć własną transformację)
	var hp := _sk.get_bone_global_pose(_eye_bone)
	var rest := _sk.get_bone_global_rest(_eye_bone)
	var rel := _model.global_transform.affine_inverse() * _sk.global_transform
	# ST2.1: w pasie odsłaniania ciało jest już lite, a głowa pochylona w marszu zasłaniałaby oczy — zanim się domknie, oczy są bliżej kamery
	# na tej samej linii wzroku (ten sam punkt na ekranie), potem wracają w oczodoły
	var through := VEIL_EYES.x * (1.0 - smoothstep(VEIL_EYES.y, VEIL_EYES.z, _veil)) if _veiled else 0.0
	if _act != null and _edge.kind == Climb.WALL_OUT:
		through = maxf(through, VEIL_EYES.x * (1.0 - smoothstep(Climb.OUT_T - 0.4, Climb.OUT_T, _act_t)))      # z muru wychodzi czołem naprzód: oczy są pierwszym, co widać
	var cam := get_viewport().get_camera_3d() if through > 0.0 and is_inside_tree() else null
	for e in _eyes:
		var mi := e as MeshInstance3D
		var sd := float(mi.get_meta("side"))
		if _human and _glint_at.size() == 2:
			put_glint(mi, rel * hp * rest.affine_inverse(), rest.origin + (_glint_at[1 if sd > 0.0 else 0] as Vector3),
					1.0 + MORPH_EYE * _morph_w)          # po przemianie oczy większe i jaśniejsze (M7)
		else:
			mi.position = rel * (hp * (rest.affine_inverse() * _eye_rest(sd)))
		# kulki oczu nie mają progu krawędzi przenikania: w murze i za stropem chowa je ta sama głębokość co głowę (ST2.3)
		var sunk := phase_on and is_inside_tree() and phase_depth_px(Vector2(mi.global_position.x, -mi.global_position.y) / PX) > 0.0
		if cam != null:
			mi.global_position = mi.global_position.move_toward(cam.global_position, through)
		mi.visible = (not _dead or _dead_t < 0.35) and not sunk and (maxf(_eye_a, _eye_flash()) > 0.003 or not _spec.get("eye_fade", false))     # zgaszone oczy nie sterczą z ciała
		if _spec.get("eye_shine", false):
			# przebrany: tylko połysk w snopie latarki (blady, zielonkawy — jak oczy zwierzęcia); zdemaskowany: stały żółty żar
			var shine := maxf(_lit_w * light_flash(_beam_t), 1.0 - _disguise_w)
			(mi.material_override as ShaderMaterial).set_shader_parameter("col", Color(SHINE.lerp(Color(1.0, 0.8, 0.25), 1.0 - _disguise_w).lerp(Color(1.0, 0.96, 0.62), _morph_w), shine))
			(mi.material_override as ShaderMaterial).set_shader_parameter("gain", lerpf(GLINT_BARE, GLINT_LIT, _disguise_w))
			mi.visible = mi.visible and shine > 0.02
	if _eye_light != null:
		var el: Dictionary = _spec.get("eye_light", {})
		_eye_light.visible = _lamp_w > 0.01
		_eye_light.light_energy = float(el.get("energy", EYE_LIGHT_ENERGY)) * _lamp_w * _eye_k * (0.85 + 0.15 * sin(_t * 24.0))
		if _wolf != null:
			_eye_light.light_energy *= 1.0 - 0.8 * _wolf.board_w     # L10: kurz z drapanych desek, 20 cm od lampy, palił się jak kula ognia
		if _drag_w > 0.0 or _spec.has("veil"):
			_eye_light.omni_range = lerpf(float(el.get("range", EYE_LIGHT_RANGE)), DRAG_LAMP_R, _drag_w)      # ciągnie: światło sięga ofiary, nie tylko pyska
		if _eye_light.visible and is_inside_tree():
			# przed pyskiem, by światło padało na ręce i grunt, a nie od środka głowy; Stalker (SPEC `eye_light.at`: m świata w przód, w górę
			# i ku kamerze) — tuż przed twarzą i bliżej kamery, żeby krótki zasięg oświetlał twarz, pierś i dłonie od widocznej strony
			var eyes_at: Vector3 = ((_eyes[0] as Node3D).global_position + (_eyes[1] as Node3D).global_position) * 0.5
			var forward := (global_transform.basis * Vector3(1.0, 0.0, 0.0)).normalized()
			var at: Array = el.get("at", [0.25, 0.0, 0.0])
			if _spec.has("gaze"):
				# głowa schylona ku ofierze (ST4.2) nie zabiera światła spod uniesionych dłoni: oczy liczone jak przy twarzy na wprost
				eyes_at = _sk.global_transform * hp.origin + (forward * GAZE_LAMP.x + Vector3.UP * GAZE_LAMP.y) * _scale
			_eye_light.global_position = eyes_at + forward * float(at[0]) + Vector3.UP * float(at[1]) + Vector3.BACK * float(at[2])
			if _drag_w > 0.0:
				_eye_light.global_position += (forward * DRAG_LAMP_AT.x + Vector3.UP * DRAG_LAMP_AT.y + Vector3.BACK * DRAG_LAMP_AT.z) * _drag_w
	if _hand_light != null:
		_hands_glow()

## Oczy w geście (SPEC `gesture_eyes`, Kapłan): moc i barwa żaru oraz światła oczu przechodzą płynnie; poza gestem jak dotąd.
func _gesture_eyes(lamp: float, anim: String, delta: float) -> float:
	var on := not _dead and (anim == "windup" or (_clip == "attack" and _motion_weight > 0.05))      # zapowiedź od pierwszej klatki, zanim poza nabierze wagi
	var gesture := _motion_pending if anim == "windup" and _motion_pending != "" else _motion_name      # `_motion_name` zmienia się dopiero dalej w tej klatce
	var g: Array = (_spec["gesture_eyes"] as Dictionary).get(gesture, []) if on else []
	var want := float(g[0]) if not g.is_empty() else 1.0
	_eye_k = move_toward(_eye_k, want, delta * 6.0) if _lamp_w > 0.02 else want      # zgaszone oczy nie mają z czego schodzić: bez błysku na starcie wezwania
	if _eye_light != null:
		_eye_light.light_color = _eye_light.light_color.lerp(g[1] if not g.is_empty() else _eye_color(Color(1.0, 0.45, 0.15)), 1.0 - exp(-14.0 * delta))
	_hand_dt = delta
	return lamp * _eye_k

## Nowe życie: bez światła dłoni i barwy oczu z gestu, w którym zginął.
func _calm_hands() -> void:
	_hand_w = 0.0
	_hand_cold = false
	hand_glow.clear()
	_channel_hurt = 0.0
	_heal_left = 0.0
	_eye_k = 1.0
	_lamp_w = 0.0
	if _hand_light != null:
		_hand_light.visible = false
	if _eye_light != null:
		_eye_light.visible = false
	if _eye_light != null and _spec.has("gesture_eyes"):
		_eye_light.light_color = _eye_color(Color(1.0, 0.45, 0.15))

## Światło z dłoni (SPEC `hand_light`, Kapłan; raport Kaplan-AAA etap 2): w wezwaniu zimne, narasta przez cały gest i przygasa z każdym trafieniem
## (`channel_hurt`), w leczeniu zielone, w prawej dłoni. Lampa świeci tylko na ciało i graczy, jak światło oczu; poświatę przy dłoniach i drobiny
## rysuje priest_fx.gd z `hand_glow`: [punkt świata, barwa, siła 0..1].
func _hands_glow() -> void:
	hand_glow.clear()
	var hl: Dictionary = _spec["hand_light"]
	var want := 0.0
	var calling := _prev_anim == "windup" and _motion_name == "summon" and _clip != "attack" and is_finite(_motion_remaining)
	if _dead:
		want = 0.0
	elif calling:
		var prog := clampf(1.0 - _motion_remaining / maxf(_motion_duration, 0.001), 0.0, 1.0)
		want = (0.25 + 0.75 * smoothstep(0.0, 0.7, prog)) * (1.0 - 0.8 * _channel_hurt)
		_hand_cold = true
	elif _heal_left > 0.0 and not (_hand_cold and _motion_name == "summon_break" and _clip == "attack" and _clip_t < 0.34):      # błysk pękającego światła ma pierwszeństwo
		want = smoothstep(0.0, 0.25, _heal_left)
		_hand_cold = false
	var burst := want == 0.0 and _hand_cold and not _dead and _motion_name == "summon_break" and _clip == "attack"
	if burst:
		_hand_w = 1.0 - smoothstep(0.0, 0.34, _clip_t)             # światło pękło: błysk na odrzuconym ciele, poświatę zastępują odłamki (priest_fx.gd)
	else:
		_hand_w = move_toward(_hand_w, want, _hand_dt * 9.0)
	_hand_light.visible = _hand_w > 0.01 and is_inside_tree()
	if not _hand_light.visible:
		return
	var col: Color = hl["cold"] if _hand_cold else hl["heal"]
	var r := palm_world("Right")
	var at := r
	if not burst:
		hand_glow.append([r, col, _hand_w * _hand_dim(r)])
	if _hand_cold:
		var l := palm_world("Left")
		if not burst:
			hand_glow.append([l, col, _hand_w * _hand_dim(l)])
		at = (r + l) * 0.5
	_hand_light.light_color = col
	_hand_light.light_energy = float(hl["energy"]) * _hand_w * (0.92 + 0.08 * sin(_t * 17.0)) * (0.4 + 0.6 * _hand_dim(at))
	_hand_light.global_position = at + Vector3(0.0, 0.05, 0.30)

## Dłoń przy twarzy świeci słabiej: na końcu wezwania ręce schodzą obok kaptura i pełna poświata wypalała go na białą plamę.
func _hand_dim(at: Vector3) -> float:
	if not _b.has("Head"):
		return 1.0
	var head := _sk.global_transform * _gp(_b["Head"]).origin
	return lerpf(0.3, 1.0, smoothstep(0.35, 0.95, Vector2(at.x - head.x, at.y - head.y).length()))

## Światło oczu w zapowiedzi tylko na ciało i graczy (SPEC `eye_light`, ST1.5): siatki modelu dostają dodatkową warstwę EYE_LIT_LAYER,
## a światło widzą obie kamery widoku. Woła view3d.gd po ustawieniu warstw modelu (`_set_layer` zeruje je też światłu).
func eye_light_layers(world_layer: int, actors_layer: int) -> void:
	if _eye_light == null or not (_spec.has("eye_light") or kind == "corpse"):
		return
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers |= EYE_LIT_LAYER
	for li: OmniLight3D in [_eye_light, _hand_light]:
		if li != null:
			li.light_cull_mask = EYE_LIT_LAYER | actors_layer
			li.layers = world_layer | actors_layer

## Wartość z tabeli klatek (liniowo między klatkami; loop: ostatnia łączy się z pierwszą).
func _tab(a: Array, f: float, loop: bool) -> float:
	var n := a.size()
	if n == 1:
		return float(a[0])
	var i := int(floor(f))
	var k := f - float(i)
	var i0 := posmod(i, n) if loop else clampi(i, 0, n - 1)
	var i1 := posmod(i + 1, n) if loop else clampi(i + 1, 0, n - 1)
	return lerpf(float(a[i0]), float(a[i1]), k)

## Poza Żyły na własnym szkielecie `Skeleton3D` (`vein_motion.gd`, Zyla-AAA.md Etap 2–3).
func _pose_vein_rig(delta: float) -> void:
	var out: Dictionary = _vein_rig.step(delta, _vein_face, _vein_info, _dead, _dead_t)
	_sink_y = 0.0
	if _dead:
		_sink(_dead_t - _lie_t() - corpse_hold + CORPSE_HOLD)
	_tilt.basis = Basis.IDENTITY
	_tilt.position = Vector3(float(out["shake"]), _sink_y, 0.0)
	_pivot.rotation = Vector3(0.0, float(out["yaw"]), 0.0)
	_pivot.scale = Vector3(_scale, _scale * float(out["squash"]), _scale)

## Miejsca na ciele Żyły w świecie 3D dla jej efektów (`vein_fx.gd`): gardło, końce szponów i nadgarstki.
func vein_points() -> Dictionary:
	if _vein_rig == null:
		return {}
	var out: Dictionary = _vein_rig.points()
	for k in out:
		out[k] = _sk.global_transform * (out[k] as Vector3)
	return out

## Rany właśnie otwarte zmianą fazy, każda raz (`vein_skin.gd`): z nich `vein_fx.gd` puszcza krew.
func take_vein_opened() -> Array:
	return (_pins as VeinSkin).take_opened(_sk) if _vein_rig != null else []

## Ile wody jeszcze ścieka po Pijawce, 0..1 (krople w `view3d.gd`).
func leech_soak() -> float:
	return (_pins as LeechSkin).soak if _pins is LeechSkin else 0.0

## Rozdarcia Pijawki otwarte zmianą fazy: [[miejsce, na zewnątrz ciała], …] w świecie (krew w `view3d.gd`).
func take_leech_opened() -> Array:
	return (_pins as LeechSkin).take_opened(_sk) if _leech != null else []

func _pose_deform(delta: float, anim: String, fr: float, nfr: int, loop: bool) -> void:
	var d := String(_spec["deform"])
	var n := maxi(nfr, 1)
	var ph := fr / float(n)
	var fh := float(_spec.get("frame_h", 20.0)) * PX
	_pivot.rotation = Vector3.ZERO
	_pivot.position.y = 0.0
	var prm := {}
	match d:
		"cma":
			# machanie z własnego zegara (klatki sprite'a „idle” dawały kilka machnięć na sekundę — ćma wyglądała na ociężałą); szybki
			# ruch w dół, wolniejszy powrót; śpiąca składa skrzydła
			if _wing_ph < 0.0:
				_moth_own.clear()
				for k in 7: _moth_own.append(_vary_pick(31 + k))
				_wing_ph = _moth_own[0]                                 # każda ćma ma własną fazę i tempo, rój nie macha równo
			_wing_ph = fmod(_wing_ph + delta * (WING_HZ_FAST if _sp != 0 else WING_HZ) * lerpf(0.86, 1.14, _moth_own[1]), 1.0)
			wing_deg = _moth_wing(anim)
			prm["wing"] = wing_deg
			if moth_lamp.w > 0.0 or _lamp_on:
				_lamp_on = moth_lamp.w > 0.0
				prm["lamp"] = Vector4(moth_lamp.x, moth_lamp.y, moth_lamp.z, moth_lamp.w * MOTH_LAMP)
				prm["lamp_col"] = moth_lamp_col
			# wisi brzuchem do stropu pod górną krawędzią ramki (sleep) albo leci pośrodku ramki; obrót przy pobudce prowadzi `_moth_aim`
			_moth_c = lerpf(fh * 0.5, fh - MOTH_BELLY * _scale, smoothstep(0.0, 1.0, _inv_w))
			_moth_aim(delta)
		"nest":
			_pivot.rotation.y = deg_to_rad(float(NEST_YAW[posmod(int(global_position.x / PX / 16.0), NEST_YAW.size())])) - rotation.y
			# faza poświaty z nest.gd, nie klatki arkusza: `pulse` to jedyna animacja gniazda, więc jest ustawiona od razu, a `Sprites.play`
			# uruchamia tylko zmianę animacji — gniazdo stało bez ruchu
			ph = _nest_beat if _nest_beat >= 0.0 else fposmod(_t * NEST_RATE / TAU, 1.0)
			var pulse := sin(ph * TAU) * _nest_calm
			prm["pulse"] = pulse
			prm["char_amt"] = _char_amt
			prm["burst"] = 0.0                                        # (śmierć ustawia w `_deform_overlay`; po wskrzeszeniu całe)
			prm["acid"] = 0.0
			prm["H"] = _model_h
			var fade := 1.0 - smoothstep(0.0, 0.35, _dead_t) if _dead else 1.0
			prm["beat"] = Vector2(ph, NEST_BEAT * (1.0 - _char_amt) * _nest_calm * fade)
			if not _dead:                                             # (martwe: oczy gasną w `pose`)
				# pory oddychają z pulsem; zwęglone tracą żar porów (świeci już tylko tlący się węgiel)
				prm["eye_glow"] = float(_spec.get("eye_glow", 1.4)) * (1.0 + NEST_GLOW_PULSE * pulse) * (1.0 - 0.6 * _char_amt)
			if _burn_on:
				prm["ember"] = NEST_EMBER.x * (1.0 + 0.4 * sin(_t * 13.0) + 0.25 * sin(_t * 31.0)) * fade
			else:
				prm["ember"] = NEST_EMBER.y * _char_amt * (0.85 + 0.15 * sin(_t * 1.7)) * fade
		"leech":
			# szkielet i własne pozy (leech_motion.gd): bez przechyłu, zapadania i nakładek z kodu dla brył
			if _dead:
				anim = "death"
				fr = _dead_t                                          # tempo ma `LeechMotion.death_fr`
				loop = false
			var hu := _clip_t / clip_duration("hit") if _clip == "hit" and not _dead else 1.0
			_leech.pose(delta, anim, fr, loop, sin(PI * minf(hu * 1.35, 1.0)) * (1.0 - hu))
			(_pins as LeechSkin).rim(_sk, _mats, LEECH_FURY_RIM * (0.6 + 0.4 * sin(_t * 11.0)) if _fury and not _dead else 0.0)
			_tilt.transform = Transform3D.IDENTITY
			_pivot.scale = Vector3.ONE * _scale
			(_pins as LeechSkin).live(delta, _mats, _leech_phase, false)
			_pins_update(delta)
			return
	_deform_overlay(d, prm, fh)
	if _dead and _ragdoll != null:
		var local := _tilt.transform * _pivot.transform
		local.basis = local.basis.scaled(Vector3.ONE / _scale)
		local.origin.y -= _sink_y
		var offsets := _ragdoll.soft(delta, local, _scale)
		prm["rag_height"] = _model_h
		prm["rag_mid"] = offsets[0]
		prm["rag_tip"] = offsets[1]
	elif _ragdoll == null:
		prm["rag_mid"] = Vector3.ZERO
		prm["rag_tip"] = Vector3.ZERO
	for m in _mats:
		for key in prm:
			(m as ShaderMaterial).set_shader_parameter(key, prm[key])

## Klipy zdarzeń dla modeli deformowanych: Ćma (trafienie: drżenie skrzydeł, atak: nurkowanie, śmierć: spadanie koziołkami), gniazdo (trafienie:
## wstrząs, śmierć: nabrzmiewa i zapada się). Pijawka: szarpnięcie na każde trafienie (też w chwycie), śmierć z własnych klatek.
func _deform_overlay(d: String, prm: Dictionary, fh: float) -> void:
	_tilt.basis = Basis.IDENTITY
	var off := Vector3.ZERO
	var sc := Vector3.ONE
	var roll := 0.0
	var ms := float((_spec["fit"] as Array)[1]) / 18.0 if d == "cma" else 1.0     # przesunięcia Ćmy [m] strojone dla modelu 18 px — skala do obecnej wielkości
	if not _dead:
		_sink_y = 0.0
	if _dead:
		var dd := _death_dur()
		var u := clampf(_dead_t / dd, 0.0, 1.0)
		match d:
			"cma":
				# drogę do gruntu ma `death_drop` (view3d.gd przesuwa cały model); tu kołysanie w locie i zejście ze środka ramki na ziemię
				var flutter := clampf(_dead_t / maxf(_land_t, 0.25), 0.0, 1.0)
				_moth_c = lerpf(_moth_c, MOTH_BELLY * _scale, flutter * flutter)
				var ring := MOTH_SPIRAL * sin(PI * flutter) * minf(_drop_total * 2.0, 1.0)          # przy samej ziemi nie krąży
				off.x = _death_side * ring * sin(_dead_t * MOTH_SPIN.x + _moth_own[5] * TAU)
				off.z = ring * cos(_dead_t * MOTH_SPIN.x + _moth_own[5] * TAU)
				# skrzydła dobijają coraz słabiej i zostają uniesione od ziemi (na grzbiecie w drugą stronę, inaczej wbijałyby się w nią)
				var beat := lerpf(_moth_w0, 18.0 + 40.0 * sin(_dead_t * 27.0) * (1.0 - 0.7 * flutter), smoothstep(0.0, 0.1, _dead_t))
				var laid := 0.0 if _moth_lay == Vector3.ZERO else smoothstep(_moth_settle(), maxf(_land_t, 0.25), _dead_t)
				prm["wing"] = lerpf(beat, (8.0 + 30.0 * _moth_own[2]) * (1.0 if _moth_back > 0.0 else -0.5), laid)
			"nest":
				# napięcie: nabrzmiewa, drży coraz mocniej, kwas przebija spod skóry i pory rozżarzają się; w NEST_BURST_AT pęka — góra
				# rozchyla się płatami i rozpada w strzępy (shader `burst`), bryła odskakuje do zwykłej wielkości, kikut dymi kwasem i gaśnie
				var swell := smoothstep(0.0, NEST_BURST_AT, _dead_t)
				var burst := smoothstep(NEST_BURST_AT, NEST_BURST_AT + 0.22, _dead_t)
				var tense := swell * (1.0 - burst)
				sc = Vector3(1.0 + 0.16 * tense, 1.0 + 0.12 * tense, 1.0 + 0.16 * tense)
				off.x = sin(_dead_t * 90.0) * 0.035 * tense
				off.z = sin(_dead_t * 73.0 + 1.3) * 0.02 * tense
				var collapse := smoothstep(0.25, 0.57, u)
				sc.y *= 1.0 - 0.31 * collapse + 0.055 * sin(PI * smoothstep(0.54, 0.85, u))
				sc.x *= 1.0 + 0.09 * collapse
				prm["pulse"] = float(prm["pulse"]) * (1.0 - swell) + tense        # od bieżącego pulsu, bez skoku wielkości
				prm["burst"] = burst
				prm["H"] = _model_h
				prm["acid"] = swell * (1.0 - 0.75 * smoothstep(NEST_BURST_AT + 0.2, dd, _dead_t))
				prm["eye_glow"] = (float(_spec.get("eye_glow", 1.4)) + 3.5 * tense) * (1.0 - burst)
		_sink(_dead_t - _settle_t())
	elif _clip == "hit":
		var u := _clip_t / clip_duration("hit")
		var k := sin(PI * minf(u * 1.35, 1.0)) * (1.0 - u)
		match d:
			"cma":
				prm["wing"] = float(prm.get("wing", 0.0)) + 35.0 * sin(_clip_t * 75.0) * k
				off.x = -0.12 * ms * k * (-1.0 if _last_flip else 1.0)
				roll = deg_to_rad(18.0) * k * (-1.0 if _last_flip else 1.0)
			"nest":
				# wstrząs: spłaszcza się i rozlewa, pory rozbłyskują, a całość drży
				prm["pulse"] = lerpf(float(prm["pulse"]), 0.9, k)            # od bieżącego pulsu i z powrotem, bez skoku wielkości
				prm["eye_glow"] = float(prm.get("eye_glow", _spec.get("eye_glow", 1.4))) + NEST_HIT_GLOW * k
				sc = Vector3(1.0 + 0.10 * k, 1.0 - 0.14 * k, 1.0 + 0.10 * k)
				off.x = sin(_clip_t * 64.0) * 0.025 * k
	elif _clip == "attack" and d == "cma" and _motion_weight < 0.001:
		var u := _clip_t / clip_duration("attack")
		var snap := smoothstep(0.0, 0.35, u) * (1.0 - smoothstep(0.55, 1.0, u))
		roll = -deg_to_rad(40.0) * snap * (-1.0 if _last_flip else 1.0)
		off.x = 0.22 * ms * snap * (-1.0 if _last_flip else 1.0)
		off.y = -0.14 * ms * snap
	if not _dead and d == "cma" and not _motion_values.is_empty():
		var dir := -1.0 if _last_flip else 1.0                                 # model Ćmy nie jest odbijany lustrem, więc klipy odbijają się tutaj
		roll = lerpf(roll, deg_to_rad(float(_motion_values.get("roll", 0.0))) * dir, _motion_weight)
		off.x = lerpf(off.x, float(_motion_values.get("shift", 0.0)) * ms * dir, _motion_weight)
		off.y = lerpf(off.y, float(_motion_values.get("lift", 0.0)) * ms, _motion_weight)
		prm["wing"] = lerpf(float(prm.get("wing", 0.0)), float(_motion_values.get("wing", 0.0)), _motion_weight * 0.5)     # trzepot nie zamiera przy nurkowaniu
	_tilt.position = Vector3(off.x, off.y + _sink_y, off.z)
	if d == "cma":
		_moth_seat(roll * (1.0 - _inv_w))                                     # (śpiąca pod stropem nie przechyla się)
		return
	_pivot.scale = Vector3(_scale * sc.x, _scale * sc.y, _scale * sc.z)
	if roll != 0.0:
		_pivot.rotation = Vector3(0.0, 0.0, roll)

# ---------------------------------------------------------------- Ćma (raport Cma-AAA etap 2)

const MOTH_BELLY := 0.045                  ## od osi ciała do brzucha [jednostki siatki]: tyle dzieli środek śpiącej od stropu i martwej od ziemi
const MOTH_TURN := 13.0                    ## 1/s: ciało dogania kierunek lotu
const MOTH_TWITCH := Vector2(3.5, 6.0)     ## s: co tyle śpiąca drgnie (rozrzut osobnika)

const MOTH_SPIN := Vector2(11.0, 6.0)      ## rad/s: zabita wiruje wokół pionu i koziołkuje
const MOTH_SPIRAL := 0.10                  ## m: promień spirali, po której spada

## s od śmierci, w której zabita przestaje wirować i układa się na ziemię, żeby leżeć w chwili zetknięcia z gruntem.
func _moth_settle() -> float:
	return maxf(_land_t - 0.24, 0.0)

## Kąt skrzydeł: w locie szeroki, szybki ruch; na szkle półotwarte, z krótkimi dreszczami; we śnie złożone nad grzbietem, z rzadkim drgnięciem.
func _moth_wing(anim: String) -> float:
	var stroke := sin(_wing_ph * TAU + 0.6 * sin(_wing_ph * TAU))
	var fly := 12.0 + 50.0 * stroke
	if anim == "idle" and _inv_w <= 0.0 and moth_sit <= 0.0:
		return fly
	var own := _moth_own[2]
	var rest := lerpf(58.0, 80.0, own) - 26.0 * _moth_twitch() * (0.6 + 0.4 * stroke)
	var shiver := maxf(sin(_t * lerpf(2.1, 3.3, own) + own * TAU), 0.0)
	var seat := lerpf(16.0, 44.0, own) + 16.0 * stroke * shiver
	var awake := lerpf(fly, seat, moth_sit)
	return lerpf(awake, rest, smoothstep(0.0, 1.0, _inv_w)) if anim == "idle" or _inv_w > 0.0 else rest

## 0..1: drgnięcie śpiącej — co kilka sekund, każda w swojej chwili.
func _moth_twitch() -> float:
	var every := lerpf(MOTH_TWITCH.x, MOTH_TWITCH.y, _moth_own[3])
	var u := fposmod(_t / every + _moth_own[4], 1.0) * every
	return sin(PI * u / 0.45) if u < 0.45 else 0.0

## Ułożenie ciała: w locie w stronę ruchu z własnym przechyłem, na szkle brzuchem do niego, we śnie brzuchem do stropu i każda w inną stronę,
## martwa opada na brzuch albo na grzbiet.
func _moth_aim(delta: float) -> void:
	if _moth_at.is_finite() and delta > 0.0:
		var now := ((global_position - _moth_at) / delta).limit_length(12.0)
		_moth_v = now if moth_snap else _moth_v.lerp(now, 1.0 - exp(-delta * 9.0))
	_moth_at = global_position
	var own := _moth_own[5]
	var fwd := Vector3.ZERO
	var up := Vector3.UP
	var quick := MOTH_TURN
	if _dead:
		if _dead_t < _moth_settle():
			# wiruje jak nasiono klonu i koziołkuje; rozpędza się od pozy z chwili śmierci, więc nic nie przeskakuje
			var spin := (Vector3(0.0, MOTH_SPIN.x * _death_side, 0.0) + Vector3(cos(own * TAU), 0.0, sin(own * TAU)) * MOTH_SPIN.y) * smoothstep(0.0, 0.15, _dead_t) * lerpf(0.7, 1.2, _moth_own[1])
			if spin.length() * delta > 0.0001:
				_moth_q = (Quaternion(spin.normalized(), spin.length() * delta) * _moth_q).normalized()
			moth_snap = false                                          # weszła w kadr w locie: położy się płynnie, a nie w jednej klatce
			return
		if _moth_lay == Vector3.ZERO:
			# kładzie się tak, jak akurat leciała: krótszą drogą na brzuch albo na grzbiet
			var now := Basis(_moth_q)
			_moth_back = 1.0 if now.z.y <= 0.0 else -1.0
			_moth_lay = Vector3(now.y.x, 0.0, now.y.z)
			_moth_lay = _moth_lay.normalized() if _moth_lay.length() > 0.1 else Vector3(cos(own * TAU), 0.0, sin(own * TAU))
		fwd = _moth_lay
		up = Vector3.UP * _moth_back
		quick = 22.0 * smoothstep(-0.01, 0.08, _dead_t - _moth_settle())          # bez szarpnięcia przy przejściu z wirowania
	elif _inv_w > 0.5:
		# po drgnięciu ustawia się trochę inaczej
		var n := floorf(_t / lerpf(MOTH_TWITCH.x, MOTH_TWITCH.y, _moth_own[3]) + _moth_own[4])
		var yaw := own * TAU + 0.5 * sin(n * 2.4)
		fwd = Vector3(cos(yaw), 0.0, sin(yaw))
		up = Vector3.DOWN
	elif moth_up != Vector3.ZERO and moth_sit > 0.5:
		fwd = moth_fwd
		up = moth_up
	else:
		if _moth_v.length() < 0.25 and _moth_q == Quaternion.IDENTITY:
			moth_snap = false
			return                                                     # nieruchomy podgląd (kodeks, portret): przodem do kamery
		if _moth_v.length() < 0.25 and moth_snap:
			return                                                     # kierunek lotu znany dopiero z drugiej klatki
		fwd = _moth_v.normalized()
		fwd.y = clampf(fwd.y, -0.75, 0.6) + 0.25                       # w zawisie nosem lekko w górę
		fwd += Vector3(0.15, 0.0, 0.0) + Vector3(0.0, 0.0, 0.8 * sin(_t * lerpf(1.7, 2.9, own) + own * TAU))
		var bank := 0.75 * sin(_t * lerpf(2.3, 3.7, own) + own * 9.0)
		up = Vector3(0.0, cos(bank), sin(bank))
	var q := moth_basis(fwd, up).get_rotation_quaternion()
	_moth_q = q if moth_snap or _moth_q == Quaternion.IDENTITY else _moth_q.slerp(q, 1.0 - exp(-delta * quick))
	moth_snap = false

## Obrót razem z latarką o `a` rad wokół osi kamery (view3d.gd `_moth_place`): siedząca nie kręci się na broni.
func moth_turn(a: float) -> void:
	if _moth_q != Quaternion.IDENTITY:
		_moth_q = (Quaternion(Vector3.BACK, a) * _moth_q).normalized()

## Baza modelu Ćmy: głowa w `fwd`, grzbiet w `up`.
static func moth_basis(fwd: Vector3, up: Vector3) -> Basis:
	var y := fwd.normalized() if fwd.length() > 0.001 else Vector3.RIGHT
	var z := -(up - y * up.dot(y))
	z = z.normalized() if z.length() > 0.001 else (Vector3.BACK if absf(y.z) < 0.9 else Vector3.UP).cross(y).normalized()
	return Basis(y.cross(z), y, z)

## Stawia ciało środkiem w `_moth_c`; `roll` — nakładka klipów wokół osi kamery.
func _moth_seat(roll: float) -> void:
	var b := Basis(Quaternion(Vector3.BACK, roll) * _moth_q)
	_pivot.basis = b.scaled_local(Vector3.ONE * _scale)
	_pivot.position = Vector3(0.0, _moth_c, 0.0) - _pivot.basis * Vector3(0.0, _model_h * 0.5, 0.0)

## Próbka animacji chodu z pliku (rotacje i pozycje kości lokalne) w chwili t.
## Klipy czworonoga w modelu: ruch wilka Quaterniusa (CC0) przeniesiony na rig Trzoska przez `tools/retarget_quad.py`
## (gallop, walk, idle, attack, death, hit_l / hit_r, jump, land, idle_low). Model bez nich (stary GLB z jednym chodem Tripo) idzie
## dawną ścieżką: chód z pliku + nakładki pochylenia z kodu.
const QUAD_ATTACK_CONTACT := 9.0 / 32.0      ## ułamek klipu „attack”: pysk najdalej z przodu (kłapnięcie) — zgrany z kontaktem ciosu w grze
## Wybór chodu: px/s prędkości bezwzględnej — galop powyżej [1], z powrotem stęp poniżej [0] (histereza). Nie ułamek prędkości rodzaju:
## Trzosek spowolniony błotem (×0,58), wodą (×0,72) albo rozpychaniem watahy biegnie dalej galopem, tylko wolniej; stępem idzie
## wataha krążąca w oczekiwaniu (enemy_pack.gd `_hover`: do 0,2 × prędkość ≈ 18 px/s), wilk ruszający i stający oraz każdy cofający się (`_backing`).
const QUAD_GAIT_PX := [18.0, 26.0]
## s: przejście stęp ↔ galop. Klipy mają inną kolejność stawiania łap (żadne przesunięcie fazy ich nie zgrywa), więc mieszanka w tej
## samej fazie to chód, którego wilk nie ma — przy 30–50% galopu przednia łapa zmienia kierunek 6–8 razy na cykl zamiast 2
## („przebieranie” w błocie, zgłoszone 2026-11-17). Dawne mieszanie w całym pasie 0,45–0,8 prędkości rodzaju trzymało wilka w nim na stałe.
const QUAD_GAIT_FADE := 0.15
## px drogi na cykl klipu stępu (prędkość łapy w podporze w klipie: 7–12 px na pętlę, przy szybszym stępie krok się wydłuża)
const QUAD_WALK_STRIDE := 16.0
## Krok galopu: prędkość rodzaju × `cycle` = droga łapy w podporze klipu (E4) przy każdej prędkości. Do 1.7.857 48 px (2 × za długi)
## i skracany jak √ prędkości: tempo w błocie bliskie klipowi, ale łapy sunęły; z krokiem klipu tempo w błocie wynosi 0,9–1,3 × klipu.
const QUAD_JUMP := [0.6, 0.8]                ## ułamki klipu „jump”: wznoszenie (łapy podkulone) → opadanie (wyciągnięty do lądowania)
const QUAD_HIT_W := 0.85                     ## waga klipu trafienia: reakcja z miejsca, nogi biegu zostają po części widoczne
static var _no_sit := "--nosit" in OS.get_cmdline_user_args()
var _run_rate := 1.0                         ## prędkość / prędkość rodzaju (z `pose`)
var _gallop_on := false                      ## wybrany chód czworonoga z klipami (histereza QUAD_GAIT_PX)
var _gallop_w := 0.0                         ## 0..1: waga galopu, dąży do `_gallop_on` w QUAD_GAIT_FADE
var _hit_side := 0                           ## naprzemiennie hit_l / hit_r
var _qguard := 0.0                           ## 0..1: waga postawy bojowej w postoju (`_build_guard`)
var _qlie := 0.0                             ## 0..1: waga leżenia „sfinks” (TRZOSEK_REST_PLAN.md T1)
var _qcurl := 0.0                            ## 0..1: waga leżenia zwiniętego (łeb na ziemi, tułów w łuk)
var _rest_t := 0.0                           ## s czuwania bez celu (idle przy `_rest_ok`) — po REST_LIE_AFTER kładzie się
var _rest_ok := false                        ## z view_info["rest"]: obudzony bez celu i bez śladu (stan AI wraca do domu / nasłuchuje)
var _feed_on := false                        ## z view_info["feed"]: śpi na stanowisku przy zwłokach — je (TRZOSEK_REST_PLAN.md T2)
var _fed := false                            ## z view_info["fed"]: jedzący (krew na pysku także po przebudzeniu)
var _maw := 0                                ## celne ugryzienia od ożywienia, najwyżej 2 (SPEC `maw`: krew na pysku)
var _qeat := 0.0                             ## 0..1: waga klipu `eat`

func _qhas(clip: String) -> bool:
	return _ap != null and _ap.has_animation(clip)

func _qlen(clip: String) -> float:
	return _ap.get_animation(clip).length

## Domknięcie pętli klipu z pliku (ENEMY_POLISH_PLAN.md E4): stęp i galop wilka mają 24 kl./s, `retarget_quad.py` piecze klatki f0..f1,
## a import Godota próbkuje je w 30 kl./s — klip kończy się kluczem po 25/24 s (stęp) i 13/24 s (galop), w 1/4 odstępu kluczy, a ruch
## między kluczami jest równy dla okresu 32 i 17 kluczy. `LOOP_LINEAR` przeskakiwał z tego klucza od razu na pierwszy: łapa skakała raz
## na cykl (galop do 10,5 cm, stęp 4,3 cm w skali szkieletu). Długość do pełnego odstępu kluczy — pętla przechodzi od ostatniego klucza
## do pierwszego w zwykłym tempie. Klipy domknięte (długość = wielokrotność odstępu, np. `idle`) bez zmian; zmiana jest idempotentna
## (zasób klipu jest wspólny dla wszystkich Trzosków; wywołuje `_fix_quad_clips`).
static func _close_loop(a: Animation) -> void:
	if a.step <= 0.0:
		return
	var keys := a.length / a.step
	if keys - floorf(keys) > 0.05 and ceilf(keys) - keys > 0.05:
		a.length = ceilf(keys) * a.step

## Klipy czworonoga z `retarget_quad.py` poprawiane raz na zasób, przy budowie modelu (przed podeszwami i otoczką, które je próbkują;
## ENEMY_POLISH_PLAN.md E4): domknięcie pętli stępu i galopu (`_close_loop`) i skręt ramienia przednich łap (`_untwist`).
func _fix_quad_clips() -> void:
	if _ap == null or _q_limbs.is_empty():
		return
	for n in _ap.get_animation_list():
		var a := _ap.get_animation(n)
		if a.has_meta(&"quad_fixed"):
			continue
		a.set_meta(&"quad_fixed", true)
		if n in ["walk", "gallop"]:
			a.loop_mode = Animation.LOOP_LINEAR          # przed pierwszym `_pose_quad`: odcinek ostatni klucz → koniec pętli
			_close_loop(a)
		var tracks := {}
		for tr in a.get_track_count():
			if a.track_get_type(tr) == Animation.TYPE_ROTATION_3D and not a.track_is_compressed(tr):
				tracks[String(a.track_get_path(tr)).get_slice(":", 1)] = tr
		for key in _q_limbs:
			var chain: Array = _q_limbs[key]
			var upper := String(_sk.get_bone_name(chain[1]))
			var lower := String(_sk.get_bone_name(chain[2]))
			if tracks.has(upper) and tracks.has(lower):
				_untwist(a, tracks[upper], tracks[lower], _sk.get_bone_rest(chain[1]).basis.get_rotation_quaternion(),
						_sk.get_bone_rest(chain[2]).origin.normalized())

## Skręt ramienia: IK przeniesienia w części kluczy obraca `Limb_1` (ramię) o 180° wokół jego osi, a `Limb_2` odkręca to z powrotem —
## w kluczach stawy są na miejscu, ale skóra ramienia jest skręcona o 180° (u Trzoska przednie łapy w stępie, galopie, ataku, skoku,
## lądowaniu, a w śmierci lewa do końca klipu), a między kluczami (skręt w dwóch krokach, 72° + 108°) noga wiruje i łapa zapada się
## na klatkę o 8–10 cm. Skręt `Limb_1` wokół osi do `Limb_2` (`axis`, z pozy spoczynkowej) przechodzi do obrotu `Limb_2`: iloczyn
## obrotów i położenie łokcia bez zmian w każdym kluczu, ramię bez skrętu (jak w kluczach poprawnych — tam skręt wynosi 0°).
## Tylko ścieżki z kluczem skręconym ponad UNTWIST_MIN; klucze obu ścieżek w sumie ich czasów.
const UNTWIST_MIN := 90.0
static func _untwist(a: Animation, t1: int, t2: int, rest_q: Quaternion, axis: Vector3) -> void:
	var flipped := false
	for k in a.track_get_key_count(t1):
		var d: Quaternion = rest_q.inverse() * (a.track_get_key_value(t1, k) as Quaternion)
		if absf(rad_to_deg(2.0 * atan2(Vector3(d.x, d.y, d.z).dot(axis), d.w))) > UNTWIST_MIN:
			flipped = true
			break
	if not flipped:
		return
	var at := {}
	for tr in [t1, t2]:
		for k in a.track_get_key_count(tr):
			at[snappedf(a.track_get_key_time(tr, k), 0.0001)] = true
	var times := at.keys()
	times.sort()
	var q1s: Array[Quaternion] = []
	var q2s: Array[Quaternion] = []
	for t in times:
		var q1 := a.rotation_track_interpolate(t1, t)
		var d := rest_q.inverse() * q1
		var twist := Quaternion(axis, 2.0 * atan2(Vector3(d.x, d.y, d.z).dot(axis), d.w))
		q1s.append(q1 * twist.inverse())
		q2s.append(twist * a.rotation_track_interpolate(t2, t))
	for tr in [t1, t2]:
		for k in range(a.track_get_key_count(tr) - 1, -1, -1):
			a.track_remove_key(tr, k)
	for i in times.size():
		a.rotation_track_insert_key(t1, times[i], q1s[i])
		a.rotation_track_insert_key(t2, times[i], q2s[i])

## Kości, których żaden klip nie zapisuje (Trzosek: `tripo__Spine_3`, śródstopia, palce, końce pyska i kolców) — import pomija ścieżki równe pozie
## spoczynkowej. Klip ich nie cofał, więc obroty z kodu (zwrot, grzbiet, łapa w podporze) sumowały się na nich z klatki na klatkę: do 1.7.914
## wilk po zawrotce w biegu gnał dalej z szyją zgiętą o ok. 60° w bok.
func _still_bones() -> Array:
	if not _still_of.has(kind):
		var moved := {}
		for n in _ap.get_animation_list():
			var a := _ap.get_animation(n)
			for tr in a.get_track_count():
				if a.track_get_type(tr) == Animation.TYPE_ROTATION_3D and a.track_get_path(tr).get_subname_count() > 0:
					moved[String(a.track_get_path(tr).get_subname(0))] = true
		var out: Array = []
		for bi in _sk.get_bone_count():
			if not moved.has(_sk.get_bone_name(bi)):
				out.append([bi, _sk.get_bone_rest(bi).basis.get_rotation_quaternion()])
		_still_of[kind] = out
	return _still_of[kind]

func _sample_quad(t: float, clip := "") -> Array:
	for s in _still:
		_sk.set_bone_pose_rotation(s[0], s[1])
	_ap.assigned_animation = clip if clip != "" else _ap_name
	_ap.seek(t, true)
	return _quad_snapshot()

func _quad_snapshot() -> Array:
	var rots := []
	var poss := []
	for bi in _sk.get_bone_count():
		rots.append(_sk.get_bone_pose_rotation(bi))
		poss.append(_sk.get_bone_pose_position(bi))
	return [rots, poss]

## Ustawia szkielet na próbkę (w = 1) albo miesza bieżącą pozę z próbką kość po kości.
func _mix_quad(sample: Array, w: float) -> void:
	var rs: Array = sample[0]
	var ps: Array = sample[1]
	if w >= 0.999:
		for bi in rs.size():
			_sk.set_bone_pose_rotation(bi, rs[bi])
			_sk.set_bone_pose_position(bi, ps[bi])
		return
	for bi in rs.size():
		_sk.set_bone_pose_rotation(bi, _sk.get_bone_pose_rotation(bi).slerp(rs[bi], w))
		_sk.set_bone_pose_position(bi, _sk.get_bone_pose_position(bi).lerp(ps[bi], w))

## Pochylenie Łupacza przy kopaniu bez kierunku z migawki (stary serwer, testy pozy) wg kodu `_sp` (enemy_mole.gd Dig): płasko, rampa w górę,
## stopień w dół, szyb pod sobą, wspinaczka w szybie (przodem w górę).
const BURROW_DIG_TILT := [0.0, 0.0, 0.24, -0.22, -0.42, 0.75]
## Tunel pod dowolnym kątem (LUPACZ_PLAN.md L6 §4a): model pochylony do osi tunelu wokół środka ciała (DIG_MID_PX nad stopami — ciało 13 × 10
## w kapsule tunelu), wygładzony, bo ruch w skale ma przerwy między ciosami. Klip `dig` (dwa grabnięcia, łapy na zmianę) zgrany
## z ciosem: grabnięcie zaczyna się w chwili zmiany terenu (DIG_RAKE cyklu), pół cyklu na jeden rytm pazura.
const DIG_PITCH_MAX := Vector2(-1.15, 1.25)  ## rad: najmocniej w dół / w górę (szyb: prawie pionowo, łapy przy ścianach)
const DIG_PITCH_RATE := 9.0                  ## 1/s: wygładzanie przechyłu
const DIG_MID_PX := 5.0
## Stopy na ścianie pod brzuchem: model zsuwa się wzdłuż swojej osi „w dół” o (odległość do ściany − DIG_MID_PX), najwyżej DIG_SINK_MAX px —
## w szybie i na skosie kopie leżąc na ścianie tunelu, a nie zawieszony na jego osi (do 1.7.852 ~4 px nad skałą od 45°).
const DIG_SINK_MAX := 6.0
const DIG_SINK_RATE := 10.0                  ## 1/s: wygładzanie (ściana z pikseli strefy ma schodki)
const DIG_RAKE := [0.42, 0.92]               ## część cyklu klipu `dig`, w której łapa zaczyna grabić (rig_lupacz.py DIG_PAW)
const DIG_LAMP_DIP := 0.4
const BURROW_BLEND := 0.10
var _burrow_gait := "walk"
var _burrow_clip := ""
var _burrow_from: Array = []
var _burrow_start := 0.0
var _burrow_previous := ""
var _burrow_sub_time := 0.0
var _burrow_sub_pose := Transform3D.IDENTITY
var _grab_warned := false
var _grab_miss := 0.0
var _roll_drop := false
var _burrow_turn := 0.0
var _tunnel_phase := 0.0
var _tunnel_move := 0.0
var _dig_legs: Array = []
var _dig_locks: Dictionary[int, Vector3] = {}

## Długości cyklu w px z rig_lupacz.py GAITS. Histereza zapobiega migotaniu na granicach.
func _burrow_stride(speed: float) -> float:
	if speed >= 48.0 or (_burrow_gait == "bound" and speed >= 40.0):
		_burrow_gait = "bound"
		return 20.0
	if speed >= 24.0 or (_burrow_gait != "walk" and speed >= 21.0):
		_burrow_gait = "trot"
		return 12.0
	_burrow_gait = "walk"
	return 8.0

## W pustej części tunelu także ruch pionowy przesuwa łapy. Cofnięcie od skały odwraca krok.
func _burrow_step(travel: Vector3, turned: bool, delta: float) -> void:
	_burrow_turn = maxf(0.0, _burrow_turn - delta)
	if turned and _t > delta:
		_burrow_turn = TURN_TIME
	if _dig_dir == Vector2.ZERO or travel.length_squared() > 0.8 * 0.8:
		_tunnel_move = 0.0
		return
	var step := Vector2(travel.x, -travel.y).dot(_dig_dir) / PX
	_tunnel_phase = fposmod(_tunnel_phase + step / 8.0, 1.0)
	_tunnel_move = 0.08 if absf(step) > 0.005 else maxf(0.0, _tunnel_move - delta)

## Zmiana klipu z ostatniej wyświetlonej pozy. Nie opóźniaj kontaktu ani pojawienia się w dołku.
func _burrow_sample(clip: String, time: float) -> void:
	if _burrow_clip != clip:
		var snap := clip in ["emerge", "grip", "dig"] or (clip == "attack" and time >= EnemyDefs.Mole.CONTACT)
		_burrow_from = [] if snap or _burrow_clip == "" else _quad_snapshot()
		_burrow_previous = _burrow_clip
		_burrow_clip = clip
		_burrow_start = _t - _pose_dt
		_dig_locks.clear()
	_ap.assigned_animation = clip
	_ap.seek(time, true)
	if not _burrow_from.is_empty():
		var age := _t - _burrow_start
		var wake := _burrow_previous == "sleep" and (clip == "idle" or clip == "walk")
		var fade := smoothstep(0.0, 0.18 if wake else BURROW_BLEND, age)
		if clip == "attack":
			fade = maxf(fade, smoothstep(0.0, 4.0 / 24.0, time))
		if fade >= 1.0:
			_burrow_from.clear()
		else:
			# Przy pobudce najpierw podnosi nos. Przy hamowaniu łokcie przejmują ciężar przed zadem.
			if wake or (clip == "idle" and _burrow_previous in ["walk", "trot", "bound"]):
				var lead := _sk.find_bone("Head" if wake else "Chest")
				var rot := _sk.get_bone_pose_rotation(lead)
				_mix_quad(_burrow_from, 1.0 - fade)
				_sk.set_bone_pose_rotation(lead, _sk.get_bone_pose_rotation(lead).slerp(rot, smoothstep(0.0, 0.065, age)))
			else:
				_mix_quad(_burrow_from, 1.0 - fade)

## Ostatnia widoczna poza w miejscu wejścia. Nigdy nie śledź ukrytego ciała ani celu pod ziemią.
func burrow_sink(delta: float) -> bool:
	if _burrow_clip == "" or _dead:
		return false
	if _burrow_sub_time == 0.0:
		_burrow_sub_pose = _tilt.transform
	_burrow_sub_time += delta
	var u := clampf(_burrow_sub_time / 0.16, 0.0, 1.0)
	var bend := Basis(Vector3.BACK, -0.66 * sin(PI * u))
	_tilt.basis = bend * _burrow_sub_pose.basis
	_tilt.position = _burrow_sub_pose.origin + Vector3(0.12 * u, -1.6 * smoothstep(0.0, 1.0, u), 0.0)
	if _back_lamp != null:
		_place_back_lamp(delta)
	_pins_place()                                  # rany i odpryski schodzą z ciałem
	if _mole != null and not _mole.chips.is_empty():
		_mole.push(_sk, _plate_mats)
	if u < 1.0:
		return true
	_burrow_clip = ""
	_burrow_from.clear()
	_dig_locks.clear()
	return false

## Klipy z własnego szkieletu. W animacji wyjścia Root zawiera już przesunięcie
## ciała, więc odejmujemy drogę przebytą przez kolizję. Trafienie otwiera klatkę 19.
## Kopanie w pościgu odtwarza jedno grabnięcie na zdarzenie pazura, bez kolejnych uderzeń w pustym tunelu.
func _pose_burrower(anim: String) -> void:
	var clip := "idle"
	var t := fmod(_t, _qlen("idle"))
	_burrow_sub_time = 0.0
	_grab_miss = maxf(0.0, _grab_miss - _pose_dt) if _sp == 0 else 0.0
	# Przy spadnięciu z krawędzi zachowaj zwinięte łapy do lądowania.
	_roll_drop = _airborne and _sp == 0 and (_roll_drop or _ball_sp == EnemyDefs.Mole.SP_ROLL)
	# Wyjście z obrotu z ostatniego kąta kuli.
	if _ball_sp == EnemyDefs.Mole.SP_ROLL and _sp != _ball_sp:
		_roll_exit = _tilt.transform
		_roll_exit_age = 0.0
	_roll_exit_age += _pose_dt
	_tilt.position = Vector3.ZERO
	_tilt.basis = Basis.IDENTITY
	_pivot.basis = Basis.from_scale(Vector3.ONE * _scale)
	if _pose_ball():
		_blend_roll_exit()
		if _ball_sp != EnemyDefs.Mole.SP_BELLY:
			_hr_x = Vector4.ZERO                                 # kula: płyty przyjmują kulę bez wzdrygnięcia (×0,15), po rozwinięciu bez zaległej reakcji
			_hr_v = Vector4.ZERO
		return
	if _grab_hold:
		clip = "grip"
		t = fmod(_t, _qlen(clip))
		_grab_sit(1.0)
	elif _burrow_time >= 0.0:
		clip = "emerge"
		t = _burrow_time
		_tilt.position.x = (EnemyDefs.Mole.ENTRY_TRAVEL - EnemyDefs.Mole.entry_travel(t)) * PX
	elif _clip == "attack" or _swipe_recovery > 0.0:
		clip = "attack"
		t = EnemyDefs.Mole.CONTACT + (_clip_t if _clip == "attack" else EnemyDefs.Mole.RECOVERY - _swipe_recovery)
	elif is_finite(_motion_remaining) and _motion_duration > 0.0:
		clip = "attack"
		# Nawet gdy kolejny pakiet spóźni się o klatkę, kontakt zaczyna dopiero zdarzenie serwera.
		t = EnemyDefs.Mole.CONTACT * clampf(1.0 - _motion_remaining / _motion_duration, 0.0, 0.999)
	elif _grab_miss > 0.0:
		clip = "grip"
		t = 0.16 - _grab_miss
		_grab_sit(1.0)
	elif _roll_drop:
		clip = "curl"
		t = _qlen(clip)
		_tilt.transform = _roll_exit
	elif _cling:
		clip = "cling"
		t = fmod(_t, _qlen(clip))
	elif _sp < 0 and _sp > EnemyDefs.Mole.SP_CURL:
		if _dig_dir == Vector2.ZERO or _dig_age <= _dig_every + 0.04:
			clip = "dig"
			t = _dig_pose()
		elif _tunnel_move > 0.0:
			clip = "walk"
			t = _tunnel_phase * _qlen(clip)
		else:
			clip = "cling"
			t = fmod(_t, _qlen(clip))
	elif anim == "sleep":
		clip = "sleep"
		t = fmod(_lt(), _qlen(clip))
	elif _airborne and _surf == Vector2.ZERO:
		clip = "fall"
		t = clampf(0.5 + _air_vy / 500.0, 0.0, 1.0) * _qlen(clip)
	elif _landing_t < 0.16 and _landing_strength > 0.0:
		clip = "land"
		t = _landing_t / 0.16 * _qlen(clip)
	elif _burrow_turn > 0.0 and anim == "idle":
		clip = "turn"
		t = (1.0 - _burrow_turn / TURN_TIME) * _qlen(clip)
	elif anim == "walk" or anim == "run":
		clip = _burrow_gait
		t = fposmod(_phase / TAU, 1.0) * _qlen(clip)
	if clip == "attack" and _strike != Vector2.ZERO and not _grab_hold:
		_strike_lean(t)
	elif clip not in ["dig", "grip", "curl"]:
		_rest_lean(clip)
	_burrow_sample(clip, t)
	var age := _t - _burrow_start
	if _burrow_previous == "grip" and _grab_miss == 0.0 and clip in ["idle", "land", "walk", "turn"] and age < 0.12:
		_grab_sit(1.0 - smoothstep(0.0, 0.12, age))
	elif _burrow_previous == "idle" and clip in ["walk", "trot", "bound"] and age < 0.14:
		# Krótkie cofnięcie ciężaru przed odbiciem.
		_tilt.position.x -= 0.028 * sin(PI * age / 0.14)
	if clip == "dig" and _dig_dir != Vector2.ZERO:
		_dig_support(t / _qlen(clip))
	elif clip == "attack":
		_strike_tail()
	_blend_roll_exit()
	if low_hp > 0.0 and clip in ["idle", "walk", "trot", "turn", "land"]:
		_burrow_weak()
	_burrow_hit()

## Chwyt spod ziemi: zad z lampą zostaje w dołku, a nad grunt wychodzą łeb i łapy (`k` 0..1 — tyle tej pozy). Płasko opuszczony model
## pokazywał cały pancerz, choć w chwycie płyty nie osłaniają.
func _grab_sit(k: float) -> void:
	_tilt.basis = Basis(Vector3.BACK, deg_to_rad(GRAB_PITCH) * k) * _tilt.basis
	_tilt.position.y -= GRAB_LOWER * PX * k

func _blend_roll_exit() -> void:
	if _roll_exit_age >= BURROW_BLEND:
		return
	if _roll_drop:
		_roll_exit_age = 0.0
		return
	if _burrow_clip in ["attack", "dig", "grip", "emerge", "curl"]:
		_roll_exit_age = INF
		return
	_tilt.transform = _roll_exit.interpolate_with(_tilt.transform, smoothstep(0.0, BURROW_BLEND, _roll_exit_age))

## Przechył i czas klipu `dig`: z kierunku tunelu (ciągły kąt, wygładzony, wokół środka ciała) albo ze starego kodu `_sp`.
## Pchnięcie jest w klipie. Gdy migawka się spóźnia, zatrzymaj łapę przed następnym kontaktem.
func _dig_pose() -> float:
	if _dig_dir == Vector2.ZERO:
		_tilt.basis = Basis(Vector3.BACK, float(BURROW_DIG_TILT[clampi(-_sp, 0, BURROW_DIG_TILT.size() - 1)]))
		return fposmod(_t / (2.0 * maxf(_dig_every, 0.05)), 1.0) * _qlen("dig")
	_lean_to(_dig_dir, DIG_PITCH_MAX, 0.0)
	var rake: float = DIG_RAKE[_dig_n & 1]
	return fposmod(rake + 0.5 * clampf(_dig_age / maxf(_dig_every, 0.05), 0.0, 0.94), 1.0) * _qlen("dig")

## Spoczynek, chód i cios w wyrobisku: ten sam przechył i zsunięcie co w kopaniu, wg ściany, której się trzyma, albo powierzchni pod ciałem —
## do 1.7.851 po ostatnim ciosie model wracał do poziomu i wisiał w skośnym tunelu. W ciosie staje dęba, więc pochyla się mniej.
const ATTACK_PITCH_MAX := Vector2(-0.7, 0.7)
const GRIP_STEEP := 0.8                     ## |y| osi od ok. 53°: tu może tylko wisieć na pazurach, nie stać
func _rest_lean(clip: String) -> void:
	var dir := _dig_dir if _dig_dir != Vector2.ZERO else _surf
	if dir == Vector2.ZERO or clip == "emerge" or _grab_hold:
		_dig_shown = false
		return
	# cios ze zbocza: klip sam staje dęba, więc przechył najwyżej ATTACK_PITCH_MAX; na ścianie szybu (chwyt pazurów) — pełny, cios idzie w górę
	_lean_to(dir, ATTACK_PITCH_MAX if clip == "attack" and absf(dir.normalized().y) < GRIP_STEEP else DIG_PITCH_MAX, 0.0)

## Cios (1.7.853): ciało idzie tam, gdzie serwer sprawdza łapę (enemy_mole.gd `strike_dir`). W zamachu model staje dęba, więc pochyla się
## najwyżej o ATTACK_PITCH_MAX (na ścianie szybu jak w kopaniu), a od STRIKE_AIM_T części zamachu wychyla się w kierunku ciosu. W klatkach
## uderzenia wypada naprzód o tyle, ile brakuje łapie do ciała gracza — w pustkę o cały STRIKE_LUNGE — i wraca w trakcie podparcia.
const STRIKE_AIM_T := 0.55
const STRIKE_OUT := 0.16                    ## s przed klatką kontaktu: początek wypadu
const STRIKE_IN := 0.34                     ## s po niej: powrót
const STRIKE_HOLD := 0.05                   ## s zatrzymania łapy w ciele
const STRIKE_TOUCH := 1.5                   ## px: o tyle łapa wchodzi w widoczne ciało gracza
func _strike_lean(t: float) -> void:
	var hit: float = EnemyDefs.Mole.CONTACT
	var limit := DIG_PITCH_MAX if absf(_strike.y) >= GRIP_STEEP else ATTACK_PITCH_MAX
	if t >= hit * STRIKE_AIM_T:
		limit = EnemyDefs.Mole.STRIKE_PITCH
	var past: float = EnemyDefs.Mole.STRIKE_PAW - EnemyDefs.Mole.SOLID_AXIS - EnemyDefs.Mole.SOLID_R     # px łapy za bryłą ciała
	var want := clampf(_strike_gap - past + EnemyDefs.Mole.STRIKE_SKIN + STRIKE_TOUCH, 0.0, EnemyDefs.Mole.STRIKE_LUNGE)
	if t <= hit - STRIKE_OUT:
		_strike_out = want
	elif t <= hit + 0.001:
		_strike_out = maxf(_strike_out, want)      # gracz odskoczył w ostatniej chwili: łapa sięga po niego do końca
	var k := smoothstep(hit - STRIKE_OUT, hit, t) if t < hit else 1.0 - smoothstep(STRIKE_HOLD, STRIKE_IN, t - hit)
	if t > hit + STRIKE_IN * 0.5 and absf(_strike.y) < GRIP_STEEP:
		_lean_to(_surf if _surf != Vector2.ZERO else Vector2.RIGHT, DIG_PITCH_MAX, k * _strike_out)      # wraca na podłoże przed końcem podparcia
		return
	_lean_to(_strike, limit, k * _strike_out, true)

## Cios w górę z podłoża: ogon zostaje przy nim, zamiast wbijać się w skałę z przechyłem reszty ciała.
func _strike_tail() -> void:
	if _strike == Vector2.ZERO or not _dig_shown:
		return
	var ground := clampf(atan2(-_surf.y, absf(_surf.x)), DIG_PITCH_MAX.x, DIG_PITCH_MAX.y) if _surf != Vector2.ZERO else 0.0
	var over := _dig_pitch - ground
	if over <= 0.02:
		return
	_burrow_rig()
	if _burrow_bones[3] >= 0:
		_rot_world(_burrow_bones[3], Vector3.BACK, -over)

func _burrow_rig() -> void:
	if _burrow_bones.is_empty():
		for n in ["Spine", "Chest", "Head", "Tail"]:
			_burrow_bones.append(_sk.find_bone(n))

## Model wzdłuż `dir` (oś tunelu albo powierzchnia) wokół środka ciała, zsunięty ku skale pod brzuchem; `push` px w przód wzdłuż osi.
## `signed` — `dir` liczone od zwrotu modelu (cios): x < 0 to cel nad nim, po stronie grzbietu.
func _lean_to(dir: Vector2, limit: Vector2, push: float, signed := false) -> void:
	var want := clampf(atan2(-dir.y, dir.x if signed else absf(dir.x)), limit.x, limit.y)
	_dig_pitch = lerpf(_dig_pitch, want, 1.0 - exp(-DIG_PITCH_RATE * _pose_dt)) if _dig_shown else want
	var sink := clampf(_dig_floor - DIG_MID_PX, 0.0, DIG_SINK_MAX) if _dig_floor >= 0.0 else 0.0
	_dig_sink = lerpf(_dig_sink, sink, 1.0 - exp(-DIG_SINK_RATE * _pose_dt)) if _dig_shown else sink
	_dig_shown = true
	var b := Basis(Vector3.BACK, _dig_pitch)
	var mid := Vector3(0.0, DIG_MID_PX * PX, 0.0)
	_tilt.basis = b
	_tilt.position = mid - b * mid + b * Vector3(push * PX, -_dig_sink * PX, 0.0)

## Wypiek zakłada 22 px/s. W wolniejszym ruchu lub przy przeszkodzie tylna łapa
## zostaje na skale przez podporę. Ogranicz korektę przy zmianie kąta i wygaś ją przed oderwaniem.
func _dig_support(phase: float) -> void:
	if _dig_legs.is_empty():
		for side in [".L", ".R"]:
			var hip := _sk.find_bone("Thigh" + side)
			var knee := _sk.find_bone("Shin" + side)
			var foot := _sk.find_bone("Hindpaw" + side)
			_dig_legs.append([hip, knee, foot, _sk.get_bone_rest(knee).origin.length(), _sk.get_bone_rest(foot).origin.length()])
	var to_world := _sk.global_transform
	for i in _dig_legs.size():
		var u := fposmod(phase - 0.30 - 0.5 * i, 1.0)    # rig_lupacz.py: podpora 52% cyklu
		if u >= 0.52:
			_dig_locks.erase(i)
			continue
		var leg: Array = _dig_legs[i]
		var paw := _gp(leg[2])
		if not _dig_locks.has(i):
			_dig_locks[i] = to_world * paw.origin
			continue
		var lock: Vector3 = to_world.affine_inverse() * _dig_locks[i]
		var dx := clampf(lock.x - paw.origin.x, -0.13, 0.13) * (1.0 - smoothstep(0.44, 0.52, u))
		if absf(dx) > 0.001:
			var pole := _gp(leg[1]).origin - _gp(leg[0]).origin
			_two_bone(leg[0], leg[1], leg[2], leg[3], leg[4], paw.origin + Vector3.RIGHT * dx, pole)
			_set_global_basis(leg[2], paw.basis)

## Ranny Łupacz (zdrowie poniżej `wounds.low`): łeb zwisa ku ziemi, a tułów ciężko faluje przy oddechu. Sam obraz: tempo i zapowiedź ciosu bez zmian.
const BURROW_WEAK := Vector3(17.0, 5.0, 1.1)       ## ° zwieszenia łba, ° falowania klatki, oddechów na sekundę
func _burrow_weak() -> void:
	_burrow_rig()
	var puff := sin(_t * TAU * BURROW_WEAK.z)
	if _burrow_bones[1] >= 0:
		_rot_world(_burrow_bones[1], Vector3.BACK, deg_to_rad(BURROW_WEAK.y * puff) * low_hp)
	if _burrow_bones[2] >= 0:
		_rot_world(_burrow_bones[2], Vector3.BACK, -deg_to_rad(BURROW_WEAK.x + 0.8 * BURROW_WEAK.y * puff) * low_hp)

## Reakcja Łupacza na trafienie (ANIM_QUALITY_PLAN.md A6h): sprężyna `_hr_x` (jak u dwunożnych, `hit`) na pozie z klipu. Ciało przechyla się
## od źródła wokół łap po drugiej stronie (z przodu — przód w górę wokół tylnych łap, z tyłu — zad w górę wokół przednich) i odsuwa się od
## źródła, grzbiet garbi się jak na początku zwijania w kulę, łeb szarpie się od źródła. W zapowiedzi i w ciosie połowa siły (`hit`).
const BURROW_HIT := Vector4(0.8, 2.5, 1.2, 2.0)   ## mnożniki sprężyny: przechył (× °), garb (rad / m ugięcia), łeb (rad / m), odsunięcie (×)
## m modelu: oś przechyłu przy podłodze — x pięty tylnej łapy i czubka pazura przedniej (rig_lupacz.py, wariant „predator”); z przodu
## czubki pazurów, bo oś za nimi wbijała je w podłogę przy zadzie w górze
const BURROW_HIT_PIVOT := Vector2(-0.19, 0.66)
var _burrow_bones := PackedInt32Array()           ## Spine, Chest, Head, Tail (−1: brak kości)

func _burrow_hit() -> void:
	if _hr_x == Vector4.ZERO:
		return
	var lean := deg_to_rad(_hr_x.x * BURROW_HIT.x)                   # + = trafienie z przodu
	var c := _tilt.transform * (_pivot.position + Vector3(BURROW_HIT_PIVOT.x if lean > 0.0 else BURROW_HIT_PIVOT.y, 0.0, 0.0) * _scale)
	var r := Basis(Vector3.BACK, lean)
	_tilt.basis = r * _tilt.basis
	_tilt.position = r * (_tilt.position - c) + c + Vector3(-_hr_x.w * BURROW_HIT.w * _scale, 0.0, 0.0)
	_burrow_rig()
	if lean > 0.0 and _burrow_bones[3] >= 0:
		_rot_world(_burrow_bones[3], Vector3.BACK, -1.35 * lean)      # kompensuje też obniżenie nasady ogona za osią tylnych łap
	var hunch := absf(_hr_x.y) * BURROW_HIT.y
	if _burrow_bones[0] >= 0 and _burrow_bones[1] >= 0:
		_rot_world(_burrow_bones[0], Vector3.BACK, hunch)             # grzbiet w górę od bioder
		_rot_world(_burrow_bones[1], Vector3.BACK, -1.6 * hunch)      # i w dół ku barkom: garb, przednie łapy zostają przy ziemi
	if _burrow_bones[2] >= 0:
		_rot_world(_burrow_bones[2], Vector3.BACK, _hr_x.z * BURROW_HIT.z)

const BELLY_FLINCH := 0.6                         ## najwyżej tyle pozy zwiniętej, gdy leżąc na grzbiecie dostanie w brzuch

## Pancerna kula Łupacza (LUPACZ_PLAN.md L4): zwijanie — klip `curl` od zmiany fazy; toczenie — ostatnia klatka `curl` i obrót całego modelu
## wokół środka kłębka (SPEC `ball`) o drogę / promień (bez fizyki 3D); po zderzeniu przewraca się na grzbiet (oś SPEC `belly_y`) i młóci
## łapami (`belly_up`). True — poza ustawiona.
func _pose_ball() -> bool:
	var Mole = EnemyDefs.Mole
	var sp := _sp if _sp == Mole.SP_CURL or _sp == Mole.SP_ROLL or _sp == Mole.SP_BELLY else 0
	if not _qhas("curl") or not _qhas("belly_up"):
		return false                                              # model bez klipów kuli (stary GLB): zwykła poza
	if sp != _ball_sp:
		if sp == Mole.SP_CURL or sp == Mole.SP_BELLY:
			_ball_t0 = _t
		if sp == Mole.SP_CURL or (sp == Mole.SP_ROLL and _ball_sp != Mole.SP_CURL):
			_ball_ang = 0.0
		_ball_sp = sp
		_ball_x = global_position.x
	if sp == 0:
		return false
	var ball: Vector3 = _spec.get("ball", Vector3(0.0, 0.5, 0.5))
	if sp == Mole.SP_BELLY:
		var age := _t - _ball_t0
		var tip := smoothstep(0.0, BELLY_TIP, age)
		# Przy końcu ogłuszenia oprzyj łokieć i wróć przez bok, bez skracania podatności.
		var rise := smoothstep(Mole.BELLY_S - 0.26, Mole.BELLY_S, age)
		tip *= 1.0 - rise
		var c := Vector3(0.0, float(_spec.get("belly_y", 0.4)) * _scale, 0.0)
		_tilt.basis = Basis(Vector3.BACK, BELLY_WOBBLE * sin((_t - _ball_t0) * 7.0) * tip) * Basis(Vector3.BACK, _bare_lean() * tip) * Basis(Vector3.RIGHT, PI * tip)
		_tilt.position = c - _tilt.basis * c
		_burrow_sample("belly_up", fmod(maxf(0.0, age - 0.045), _qlen("belly_up")))
		if _shell != 7 and not _breaks.is_empty() and is_inside_tree():      # bez płyt grzbiet jest niżej: leży na nim, a nie wisi na osi całego pancerza
			if _hull_mask != 7 & ~_shell:
				_break_hull()
			var low := _hull_lowest_in(Transform3D.IDENTITY)
			if is_finite(low):
				_tilt.position.y -= maxf(low, 0.0) * tip
		var flinch := BELLY_FLINCH * clampf(absf(_hr_x.y) / (HIT_REACT.y * HIT_BELLY_K), 0.0, 1.0)
		if flinch > 0.001:                                         # kula w odsłonięty brzuch: na chwilę zwija się wokół rany
			var open := _quad_snapshot()
			_ap.assigned_animation = "curl"
			_ap.seek(_qlen("curl"), true)
			_mix_quad(open, 1.0 - flinch)
		if rise > 0.0:
			var back := _quad_snapshot()
			_ap.assigned_animation = "land"
			_ap.seek(rise * _qlen("land"), true)
			_mix_quad(back, 1.0 - rise)
		return true
	_burrow_sample("curl", _qlen("curl") if sp == Mole.SP_ROLL else minf(_t - _ball_t0, _qlen("curl")))
	if sp == Mole.SP_ROLL:
		var r := maxf(ball.z * _scale, 0.001)
		if is_finite(_ball_x):
			_ball_ang = fmod(_ball_ang + absf(global_position.x - _ball_x) / r, TAU)
		_ball_x = global_position.x
		var c := _pivot.position + Vector3(ball.x, ball.y, 0.0) * _scale
		_tilt.basis = Basis(Vector3.BACK, -_ball_ang)               # w przód (+X modelu): góra kłębka idzie do przodu
		_tilt.position = c - _tilt.basis * c
	return true

func _pose_quad(anim: String, delta: float) -> void:
	var len := 1.0
	if _ap != null and _ap_name == "":
		var names := _ap.get_animation_list()
		if not names.is_empty():
			_ap_name = "walk" if _ap.has_animation("walk") else names[0]
			for n in [_ap_name, "gallop", "idle"]:
				if _ap.has_animation(n):
					_ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	if _ap != null and _ap_name != "":
		len = _ap.get_animation(_ap_name).length
	var clips := _qhas("gallop")
	var idle_t := float(_spec.get("idle_t", 0.0)) * len
	_hop_step(delta)
	var running := (anim == "run" or anim == "walk") and _hop_t < 0.0
	_qw = move_toward(_qw, 1.0 if running else 0.0, delta * (WolfMotion.LAUNCH_IN if running and _wolf != null and _wolf.sprints() else BLEND_RATE * 0.5))
	_gallop_w = move_toward(_gallop_w, (1.0 if _gallop_on else 0.0) if running else _gallop_w, delta / QUAD_GAIT_FADE)
	var sy := 1.0
	if anim == "sleep":                           # zwinięty: spłaszczony, powoli oddycha
		sy = (0.60 if _no_sit else 1.0) + 0.012 * sin(_lt() * 1.7)      # siedzi (siad niżej), oddycha wolniej niż obudzony
	else:
		sy = 1.0 + 0.018 * sin(_lt() * 2.6)
	# próbki klipów zbierane przed składaniem pozy (każda próbka przestawia szkielet)
	var s_run: Array = []
	var s_gallop: Array = []
	var s_air: Array = []
	var s_attack: Array = []
	var s_hit: Array = []
	var s_death: Array = []
	var s_eat: Array = []
	var s_hop: Array = []
	var s_hop2: Array = []
	var attack_clip := false
	var attack_w := _motion_weight
	if _ap != null and _ap_name != "":
		if not _qsamp.has("idle"):
			_qsamp["idle"] = _sample_quad(0.0, "idle") if clips else _sample_quad(idle_t)     # klip idle: cztery łapy na ziemi
		if _wolf != null:
			_wolf.begin()
		if not clips and not _qsamp.has("air"):
			_qsamp["air"] = _sample_quad(float(_spec.get("air_t", 0.25)) * len)       # faza „wyciągnięta” chodu = skok
		var cyc := fposmod(_phase / TAU, 1.0)
		if _qw > 0.001:
			s_run = _sample_quad(cyc * len)
			if clips and _gallop_w > 0.001:
				s_gallop = _sample_quad(cyc * _qlen("gallop"), "gallop")
		if clips and _air_w > 0.002 and _qhas("jump"):
			var f := _wolf.flight_u(_air_vy) if _wolf != null else lerpf(QUAD_JUMP[0], QUAD_JUMP[1], clampf(0.5 + _air_vy / 550.0, 0.0, 1.0))
			s_air = _sample_quad(f * _qlen("jump"), "jump")
		elif _air_w > 0.002:
			s_air = _qsamp["air"]
		if not _dead and _qhas("attack") and (_hop_t >= 0.0 or _motion_weight > 0.001 and _motion_name in ["bite", "snap"]):
			# zapowiedź (do kontaktu) i po pudle odzyskanie równowagi w czasie gry, klip rozciągnięty do obu odcinków; po trafieniu poza kontaktu
			# zostaje (zęby trzymają), a sus w tył bierze klip `land`
			var c := Motion.contact("bite")
			var r := Motion.recovery("bite")
			var al := _qlen("attack")
			var tc := al * QUAD_ATTACK_CONTACT
			var at := tc * clampf(_motion_time / c, 0.0, 1.0) if _motion_time < c else tc + (al - tc) * clampf((_motion_time - c) / r, 0.0, 1.0)
			if _hop_t >= 0.0:
				at = tc
				attack_w = 1.0 - maxf(smoothstep(0.02, 0.22, _hop_v), smoothstep(HOP_WAIT, HOP_WAIT + 0.14, _hop_t))
			elif _clip == "attack":
				attack_w *= 1.0 - _qw * smoothstep(0.15, 0.3, _clip_t)        # po pudle biegnie dalej: nogi biorą bieg
			if _hop_t >= 0.0:
				if _hop_v > 0.0 and _qhas("land"):
					var al2 := _qlen("land")
					s_hop = _sample_quad(lerpf(HOP_TUCK[0], HOP_TUCK[1], minf(_hop_v * 2.0, 1.0)) * al2, "land")
					s_hop2 = _sample_quad(lerpf(HOP_REACH[0], HOP_REACH[1], maxf(_hop_v * 2.0 - 1.0, 0.0)) * al2, "land")
			s_attack = _sample_quad(at, "attack")
			attack_clip = true
		if not _dead and _clip == "hit" and _qhas("hit_l"):
			var hn := "hit_l" if _hit_side % 2 == 0 else "hit_r"
			s_hit = _sample_quad(clampf(_clip_t / clip_duration("hit"), 0.0, 1.0) * _qlen(hn), hn)
		if _dead and _qhas("death"):
			var fall_phase := clampf(_dead_t / _death_dur(), 0.0, 1.0)
			if _wolf != null:
				fall_phase = maxf(fall_phase, _wolf.fallen)          # zabity na leżąco nie wstaje, żeby upaść
			# Szybsze załamanie przodu, więcej czasu na opadanie zadu i ogona.
			var clip_phase := fall_phase + 0.12 * sin(PI * fall_phase)
			s_death = _sample_quad(clip_phase * _qlen("death"), "death")
		# jedzenie (TRZOSEK_REST_PLAN.md T2): nieobudzony na stanowisku przy zwłokach — pętla `eat` zamiast siadu i leżenia
		var want_eat := _feed_on and anim == "sleep" and not _dead and _clip == "" and _air_w < 0.01 and _qhas("eat")
		_qeat = move_toward(_qeat, 1.0 if want_eat else 0.0, delta / (EAT_IN if want_eat else REST_LIE_OUT))
		if _qeat > 0.001:
			s_eat = _sample_quad(fposmod(_lt() + _eat_ph(), _qlen("eat")), "eat")
		# idle i bieg mieszamy kość po kości (płynne wejście i wyjście z biegu, bez przeskoku nóg); chód → galop wraz z prędkością
		_mix_quad(_qsamp["idle"], 1.0)
		if not s_run.is_empty():
			_mix_quad(s_run, _qw)
		if not s_gallop.is_empty():
			_mix_quad(s_gallop, _qw * _gallop_w)
		if not s_eat.is_empty():
			_mix_quad(s_eat, _qeat * _qeat * (3.0 - 2.0 * _qeat))
	# postój: śpiący i obudzony bez celu (`_rest_ok`) siada albo leży, a wilk z celem albo śladem stoi w postawie bojowej — „zauważył cię”, przerwa
	# między ciosami, deski, ściana w ucieczce. Do 1.7.907 siadał także wtedy (raport Trzosek-AAA A1)
	if _qsamp.has("idle") and _qhas("idle_low"):
		_qguard = move_toward(_qguard, 0.0 if _rest_ok or anim == "sleep" or _dead else 1.0, delta / GUARD_IN)
		var g := _qguard * _qguard * (3.0 - 2.0 * _qguard) * (1.0 - _qw)          # bieg zdejmuje ją razem z postojem (`_qw`)
		if g > 0.001:
			_mix_quad(_rest_sample("guard"), g)
	if _qsamp.has("idle"):
		var want_sit := (anim == "sleep" or (anim == "idle" and _rest_ok)) and not _dead and _clip == "" and _air_w < 0.01 and not _no_sit and not (_feed_on and anim == "sleep" and _qhas("eat"))
		_qs = move_toward(_qs, 1.0 if want_sit else 0.0, delta * (3.0 if want_sit else 7.0))
		if _qs > 0.001:
			var k := _qs * _qs * (3.0 - 2.0 * _qs)
			_mix_quad(_rest_sample("sit"), k)
			# spoczynek po siadzie (TRZOSEK_REST_PLAN.md T1): śpiący co trzeci siedzi z łbem w górze i węszy (tik „look”), reszta leży —
			# sfinks albo zwinięty, wybór stały z ziarna egzemplarza; czuwający bez celu kładzie się w sfinksa po REST_LIE_AFTER s
			var rest := _rest_want(anim)
			_rest_t = _rest_t + delta if anim == "idle" and _rest_ok else 0.0
			_qlie = move_toward(_qlie, 1.0 if rest == "lie" else 0.0, delta / (REST_LIE_IN if rest == "lie" else REST_LIE_OUT))
			_qcurl = move_toward(_qcurl, 1.0 if rest == "curl" else 0.0, delta / (REST_LIE_IN if rest == "curl" else REST_LIE_OUT))
			if _qlie > 0.001:
				_mix_quad(_rest_sample("lie"), k * _qlie * _qlie * (3.0 - 2.0 * _qlie))
			if _qcurl > 0.001:
				# zwinięty leży brzuchem i łapami ku kamerze: przy obróconym modelu (zwrot w lewo) próbka lustrzana
				_mix_quad(_rest_sample("curl" if _cam_c >= 0.0 else "curl_m"), k * _qcurl * _qcurl * (3.0 - 2.0 * _qcurl))
		else:
			_qlie = 0.0
			_qcurl = 0.0
	if _wolf != null:
		_wolf.ground_layers()
	if not s_air.is_empty():
		_mix_quad(s_air, _air_w)                  # lot: klip skoku (albo faza „wyciągnięta” chodu) po bazowej pozie idle / bieg
	if not s_hop.is_empty():
		var hop_w := _hop_w()
		var open := smoothstep(HOP_OPEN.x, HOP_OPEN.y, _hop_v)
		_mix_quad(s_hop, hop_w)
		_mix_quad(s_hop2, open if hop_w >= 0.999 else open * hop_w)
	if attack_clip and attack_w > 0.001:
		_mix_quad(s_attack, attack_w)
	if not s_hit.is_empty():
		var u := _clip_t / clip_duration("hit")
		_mix_quad(s_hit, QUAD_HIT_W * minf(1.0, u * 8.0) * (1.0 - smoothstep(0.7, 1.0, u)))
	if _wolf != null and not _dead:
		_wolf.lie_layer()
	if not s_death.is_empty():
		_mix_quad(s_death, minf(1.0, _dead_t / 0.12))
	# nakładki: oddech; bez klipów także trafienie, atak, śmierć i lot (pochylenia z kodu)
	var pitch := 0.0                              # + = nos w górę
	var roll := 0.0
	var shift := 0.0
	var lift := 0.0
	var arch := 0.0                               # rad: wygięcie kręgosłupa (+ = grzbiet w dół, głowa w górę)
	arch += deg_to_rad(1.6) * sin(_lt() * 2.6)
	if _air_w > 0.002 and not clips:              # wznosząc się: nos w górę, spadając: w dół
		pitch += deg_to_rad(22.0) * clampf(-_air_vy / 275.0, -1.0, 1.0) * _air_w
		arch += deg_to_rad(6.0) * clampf(-_air_vy / 275.0, -1.0, 1.0) * _air_w
	if _dead and not s_death.is_empty():
		arch = 0.0
		sy = 1.0
		_sink(_dead_t - _settle_t())
	elif _dead:
		var dd := _death_dur()
		var u := clampf(_dead_t / dd, 0.0, 1.0)
		var yelp := sin(clampf(u / 0.25, 0.0, 1.0) * PI * 0.5)         # 0..1: szarpnięcie głowy w górę
		var fall := smoothstep(0.18, 1.0, u)
		pitch = deg_to_rad(26.0) * yelp * (1.0 - fall) + deg_to_rad(6.0) * fall
		roll = deg_to_rad(-82.0) * fall * fall * (3.0 - 2.0 * fall)
		arch = deg_to_rad(20.0) * yelp * (1.0 - fall) - deg_to_rad(8.0) * fall
		shift = -0.20 * fall
		lift = 0.34 * absf(sin(roll))
		sy = lerpf(1.0, 0.9, fall)
		_sink(_dead_t - _settle_t())
	elif _clip == "hit" and s_hit.is_empty():
		var u := _clip_t / clip_duration("hit")
		var k := sin(PI * minf(u * 1.35, 1.0)) * (1.0 - u)
		pitch = deg_to_rad(15.0) * k
		arch = deg_to_rad(14.0) * k
		shift = -0.14 * k
	elif _clip == "attack" and _motion_weight < 0.001:
		var u := _clip_t / clip_duration("attack")
		var up := smoothstep(0.0, 0.34, u)                               # zamach: nos w górę, zad się zapada
		var snap := smoothstep(0.34, 0.5, u)                             # kłapnięcie: nos gwałtownie w dół
		var back := smoothstep(0.5, 1.0, u)
		pitch = deg_to_rad(20.0) * up * (1.0 - snap) - deg_to_rad(20.0) * snap * (1.0 - back)
		arch = deg_to_rad(10.0) * up * (1.0 - snap) - deg_to_rad(12.0) * snap * (1.0 - back)
		shift = 0.18 * snap * (1.0 - back) - 0.06 * up * (1.0 - snap)
		sy = lerpf(sy, 0.93, up * (1.0 - snap))
	if not _dead and not _motion_values.is_empty() and not attack_clip:
		pitch = lerpf(pitch, deg_to_rad(float(_motion_values.get("pitch", 0.0))), _motion_weight)
		arch = lerpf(arch, deg_to_rad(float(_motion_values.get("arch", 0.0))), _motion_weight)
		shift = lerpf(shift, float(_motion_values.get("shift", 0.0)), _motion_weight)
	if _landing_t < Motion.recovery("landing"):
		var landing := Motion.sample("landing", _landing_t)
		pitch += deg_to_rad(float(landing.get("pitch", 0.0))) * _landing_strength
		sy -= float(landing.get("drop", 0.0)) * _landing_strength
	if _wolf != null and not _dead:
		var b := _wolf.body()
		pitch += b.x
		roll += b.y
		shift += b.z
		lift += b.w
	if attack_clip and not _dead:
		_hop_low = maxf(_paws_low(), 0.0) if _hop_v > 0.0 and _hop_t >= 0.0 else 0.0      # łapy pod ziemią podnosi już podparcie (`_quad_support`)
		var off := _bite_offset()
		shift += off.x
		lift += off.y
		pitch += off.z
	if not _spine.is_empty():
		for bi in _spine:
			_rot_world(bi, Vector3.RIGHT, arch / float(_spine.size()))
	if not _dead:
		_quad_turn()
		_head_shake()
		_cry_step(delta)
	_jaw_step(delta, anim, running)
	var yaw := deg_to_rad(float(_spec.get("yaw", 0.0)))
	_tilt.basis = Basis.IDENTITY
	_pivot.basis = Basis(Vector3.BACK, pitch) * Basis(Vector3.RIGHT, roll) * Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(_scale, _scale * sy, _scale))
	if not _dead:
		_sink_y = 0.0
	_tilt.position = Vector3(shift, lift + _sink_y, _wolf.sway() if _wolf != null and not _dead else 0.0)
	if _qeat > 0.0 and is_inside_tree():
		# jedzący: w głąb sceny (−z świata), nad ciało — zwłoki leżą za płaszczyzną gry; model zwrócony w lewo jest obrócony, więc oś z świata
		_tilt.position += global_transform.basis.inverse() * Vector3(0.0, 0.0, EAT_Z * _qeat * _qeat * (3.0 - 2.0 * _qeat))
	if _wolf != null and not _dead:
		_wolf.head()
	var lying := _qs * maxf(_qlie, _qcurl)
	var down := _wolf.lie_w if _wolf != null and not _dead else 0.0
	if not _dead and _clip == "":
		_apply_heed(_heed_w * _qs * (1.0 - _air_w) * (1.0 - 0.3 * _qs * _qcurl))     # zwinięty obraca łeb słabiej (leży na nim)
		if lying > 0.001 and _life != null and _life.tic != "":
			# leżący co kilka sekund podrywa łeb (tik z IdleLife, rzadszy we śnie) — bez tego wygląda jak martwy
			var hb := _sk.find_bone("tripo__Head_0")
			if hb >= 0:
				var side := (_gp(0).basis * _sk.get_bone_global_rest(0).basis.inverse()).orthonormalized() * Vector3.RIGHT     # oś poprzeczna tułowia (u zwiniętego skręcona)
				_rot_world(hb, side, deg_to_rad(REST_TIC_DEG) * _life.tic_k * lying)
	if _qeat > 0.001 and not _dead:
		_eat_jerk()
	if (_dead or _qs > 0.001 or down > 0.001) and _spec.get("death_floor", false) and is_inside_tree():
		# siad, leżenie (sfinks, zwinięty) i śmierć z klipu schodziły skórą pod grunt (−6 / −15 cm; ENEMY_POLISH_PLAN.md E1): ciało
		# opiera się na otoczce skóry; zapadanie zwłok po CORPSE_HOLD (`_sink_y`) zostaje — to celowe znikanie
		_tilt.position.y -= _sink_y
		# zrywa się: otoczka skóry oddaje tułów łapom (`_quad_support`), których próbki postawy sięgają pod ziemię
		_tilt.position.y += _floor_penetration(true, _dead and _dead_t < _death_dur() or down > 0.001) * (1.0 if _dead or _qs > 0.001 else smoothstep(0.2, 0.8, down)) + _sink_y
	if not _dead and not _airborne and lying < 0.5 and down < 0.4:
		_quad_support()                           # leżący: łapy ułożone w próbce na ziemi, IK stojącego rozprostowałby je
		if _wolf != null:
			_wolf.paws_on_boards()
		if _qs > 0.001 and _spec.get("death_floor", false) and is_inside_tree():
			_tilt.position.y += _floor_penetration(false)     # bezpiecznik: przy siadaniu IK tylnych łap jeszcze działa i może docisnąć staw skokowy
	else:
		_foot_locks.clear()
		_q_anchor.clear()

## Wataha w obrazie (raport Trzosek-AAA V1, L3, S4). `pack_no` — numer z nazwy węzła (view3d), ten sam u każdego gracza i po restarcie; −1 (narzędzia,
## testy) — model wzorcowy bez pasa. Z ziarna egzemplarza: faza kroku, skala i odcień; z numeru: pas i układ blizn, więc sąsiedzi ze znaczników
## mapy zawsze się różnią. Strefa trafień jest u wszystkich ta sama.
const VARY_SCALE := Vector2(0.94, 1.06)
const VARY_LIGHT := Vector2(0.90, 1.08)      ## × jasność skóry…
const VARY_WARM := 0.06                       ## …± przesunięcie między czerwienią a brązem
var pack_no := -1
var _vary := 1.0
## Przewodnik (L8): o 12% większy od średniego wilka (największy zwykły: 6%), z jasnymi kolcami i pyskiem i z dwoma układami blizn. Ustawiać przed `setup`.
const LEAD_SCALE := 1.12
var leader := false

static func pack_number(node_name: String) -> int:
	var i := node_name.length()
	while i > 0 and node_name.unicode_at(i - 1) >= 48 and node_name.unicode_at(i - 1) <= 57:
		i -= 1
	return int(node_name.substr(i)) if i < node_name.length() else hash(node_name) & 0xffff

func _vary_pick(salt: int) -> float:
	return float(hash([life_seed, salt, "vary"]) & 0xffff) / 65535.0

func _vary_material(sm: ShaderMaterial) -> void:
	sm.set_shader_parameter("scar_tex", load(String((_spec["variants"] as Dictionary)["scars"])))
	if pack_no < 0:
		return
	var warm := VARY_WARM * (2.0 * _vary_pick(3) - 1.0)
	sm.set_shader_parameter("tint", Vector3(1.0 + warm, 1.0 - warm, 1.0 - warm) * lerpf(VARY_LIGHT.x, VARY_LIGHT.y, _vary_pick(4)))
	var pick := Vector3.ZERO
	pick[pack_no % 3] = 1.0
	sm.set_shader_parameter("scar_pick", Vector3(1.0, 0.0, 1.0) if leader else pick)
	sm.set_shader_parameter("lead", 1.0 if leader else 0.0)

## Pasy w głębi sceny (SPEC `lanes`, m od płaszczyzny gry): `z` — trzy pasy watahy, `bite` — pas ofiary, do którego schodzi wchodzący na swoją kolej
## i gryzący, `circle` — obieg za plecami gracza (`post`: przy stemplu, przed nim), `deck` — na pomoście, skrzyni i krawędzi, gdzie grunt jest wąski,
## `trench` — na peronie przy torowisku. Do 1.7.913 wszystkie wilki biegły jednym torem, jeden w drugim. Głębia i skręt ciała idą z przebytej drogi,
## nie z zegara: wilk skręca jak w biegu, a stojący nie sunie bokiem. Tylko obraz — symulacja jest płaska.
const LANE_SLOPE := 0.40                      ## m w głąb na metr biegu: skręt najwyżej 22°
const LANE_AIM := 1.0                         ## m drogi: z takiej odległości celuje w pas…
const LANE_TURN := 0.35                       ## …a tyle zajmuje mu skręt ciała (krótszy ślizgał łapy w podporze)
const LANE_JUMP := 2.0                        ## m naraz: to przestawienie, nie bieg
enum Ground { SOLID, NARROW, TRENCH }
var _lane_z := NAN
var _lane_x := 0.0
var _lane_b := 0.0                            ## nachylenie osi ciała: m w głąb na metr w prawo
var _lane_way := 0.0                          ## strona świata, w którą ostatnio się przesunął (w poślizgu inna niż zwrot)

## Krok pasa: `x` — miejsce w m, `ground` — grunt pod wilkiem i tuż przed nim, `post` — stempel obok. Zwraca głębię modelu.
func lane_step(info: Dictionary, x: float, ground: int, post: bool) -> float:
	if _dead and not is_nan(_lane_z):
		return _lane_z                         # ciało zostaje tam, gdzie padło
	if _sp == 4 and bool(_spec.get("crash", false)) and not is_nan(_lane_z):
		_lane_x = x
		return _lane_z                         # ogłuszony odbija się od ściany w swoim pasie: zmiana pasa obracała go w odskoku o kilkanaście stopni
	var l: Dictionary = _spec["lanes"]
	var want := float(l["bite"])
	var arc := bool(info.get("arcing", false))
	if arc:
		want = float(l["post" if post else "circle"])
	elif pack_no >= 0 and not (bool(info.get("at_prey", false)) or bool(info.get("feed", false))):
		want = float((l["z"] as Array)[pack_no % 3])
	if ground == Ground.NARROW:
		want = -float(l["deck"]) if arc else float(l["deck"])
	elif ground == Ground.TRENCH:
		want = minf(want, float(l["trench"]))
	var dx := x - _lane_x
	_lane_x = x
	if absf(dx) > 0.001:
		_lane_way = signf(dx)
	if is_nan(_lane_z) or absf(dx) > LANE_JUMP:
		_lane_z = want
		_lane_b = 0.0
	elif dx != 0.0:
		var b := signf(dx) * clampf((want - _lane_z) / LANE_AIM, -LANE_SLOPE, LANE_SLOPE)
		var k := 1.0 - exp(-absf(dx) / LANE_TURN)
		var z := _lane_z + b * dx + (_lane_b - b) * signf(dx) * LANE_TURN * k      # całka po drodze: tor ten sam przy każdej liczbie klatek
		_lane_b = lerpf(_lane_b, b, k)
		_lane_z = want if (want - _lane_z) * (want - z) < 0.0 else z
	return _lane_z

## Poszczekiwanie („yap”: dwa krótkie, drugie wyżej) i skowyt („yelp”: długi, potem cichszy) — pysk i łeb w rytmie nagrania (`tools/bake_sfx.py`
## `_trzosek_pack`). Licznik z kontraktu widoku; pierwszą wartość model przyjmuje bez reakcji.
const CRIES := {"yap": [[0.0, 0.11, 1.0], [0.165, 0.32, 0.85]], "yelp": [[0.0, 0.24, 1.0], [0.27, 0.42, 0.6]]}     ## [od, do (s), siła]
const CRY_HEAD := {"yap": 11.0, "yelp": 26.0}       ## ° łba w górę
var _cry_seen := -1
var _cry := ""
var _cry_t := 9.0
var _cry_open := 0.0
func _cry_info(info: Dictionary) -> void:
	var n := int(info.get("cry_seq", 0))
	if _cry_seen >= 0 and n > _cry_seen and CRIES.has(String(info.get("cry", ""))):
		_cry = String(info["cry"])
		_cry_t = 0.0
	_cry_seen = n

func _cry_step(delta: float) -> void:
	_cry_open = 0.0
	if _cry_t > 1.0:
		return
	for part in CRIES[_cry]:
		var u := (_cry_t - float(part[0])) / (float(part[1]) - float(part[0]))
		if u > 0.0 and u < 1.0:
			_cry_open = float(part[2]) * smoothstep(0.0, 0.25, u) * (1.0 - smoothstep(0.6, 1.0, u))
	_cry_t += delta
	if _cry_open < 0.01:
		return
	for n in ["tripo__Spine_4", "tripo__Head_0"]:
		var bi := _sk.find_bone(n)
		if bi >= 0:
			_rot_world(bi, Vector3.RIGHT, deg_to_rad(float(CRY_HEAD[_cry])) * 0.5 * _cry_open)

## Kłapnięcie Trzoska (raport Trzosek-AAA L1, A2, A3). Symulacja (enemy_pack.gd): zapowiedź, w ostatniej 0,1 s wypad do ciała gracza, po trafieniu
## 0,12 s przytrzymania i sus w tył na 20 px w 0,3 s, po pudle wyhamowanie. Obraz: przyczajenie z rozwarciem szczęk, wyciągnięcie w wypadzie,
## zęby zamknięte w kontakcie, szarpnięcie łbem, sus w powietrzu (łuk tylko w obrazie, `HOP_LIFT`) i lądowanie w postawie bojowej.
## Sus idzie z drogi modelu, nie z zegara: u klienta pozycja spóźnia się za zdarzeniem ciosu o bufor interpolacji, a sus zatrzymany na krawędzi
## albo ścianie nie odrywa wilka od ziemi.
const HOP_PX := 20.0                          ## px: droga susa (enemy_pack.gd HOP_PX)
const HOP_WAIT := 0.22                        ## s od kontaktu: kto nie ruszył do tyłu, wraca do postawy
const HOP_END := 0.8
const HOP_TUCK := [0.17, 0.305]               ## ułamki klipu `land` w pierwszej połowie susa: odbicie i podkulone łapy…
const HOP_REACH := [0.62, 0.78]               ## …i w drugiej: łapy wyciągnięte do lądowania. Środek klipu (stanie na tylnych łapach) pomijamy: w 0,3 s
const HOP_OPEN := Vector2(0.34, 0.76)         ## lotu tułów unosi się o kilkanaście centymetrów, nie o pół metra. Tu: przejście między nimi (część drogi)
const HOP_LIFT := 0.16                        ## m: najniższa łapa w połowie susa (klip `land` sam leci do pół metra nad ziemią — `_hop_low` to zdejmuje)
const BITE_AIM := 0.1                         ## s: początek wypadu (enemy_pack.gd AIM_LOCK)
const BITE_GATHER := Vector3(-0.12, -0.07, 3.0)      ## przyczajenie przed wypadem: m w przód, m w górę, ° nosa w górę
const BITE_REACH := Vector3(-0.02, -0.02, -2.0)      ## wyciągnięcie w kontakcie: czubek pyska 12 px od środka wilka, kilka centymetrów w nodze gracza (enemy_pack.gd CONTACT)
const BITE_TUG := 0.07                               ## m: …i szarpnięcie do siebie, póki zęby trzymają
var _hop_t := -1.0                            ## s od kontaktu trafionego kłapnięcia; −1 — nie trwa
var _hop_x := -INF                            ## px wzdłuż zwrotu: najdalej w przód od kontaktu
var _hop_v := 0.0                             ## 0..1: przebyta część susa
var _hop_low := 0.0                           ## m nad ziemią: najniższa łapa zmieszanej pozy, zanim podniesie ją łuk susa
## m nad ziemią (w pozie modelu) najniższej z czterech łap bieżącej pozy.
func _paws_low() -> float:
	var low := INF
	for key in _q_limbs:
		var toe := int(_q_limbs[key][4])
		low = minf(low, _gp(toe).origin.y - _sk.get_bone_global_rest(toe).origin.y)
	return low * _scale if is_finite(low) else 0.0

func _hop_step(delta: float) -> void:
	if _hop_t < 0.0:
		return
	_hop_t = _clip_t if _clip == "attack" else _hop_t + delta
	var x := global_position.x / PX * _face_goal
	_hop_x = maxf(_hop_x, x)
	_hop_v = maxf(_hop_v, clampf((_hop_x - x) / HOP_PX, 0.0, 1.0))
	if _dead or _hop_t > HOP_END or _hop_v >= 1.0 or (_hop_v <= 0.0 and _hop_t > HOP_WAIT + 0.14):
		_hop_t = -1.0

func _hop_w() -> float:
	return smoothstep(0.02, 0.2, _hop_v) * (1.0 - smoothstep(0.78, 1.0, _hop_v)) if _hop_t >= 0.0 else 0.0

## Przesunięcie tułowia w kłapnięciu: x — m w przód, y — m w górę, z — rad nosa w górę. Łapy trzyma `_quad_support`.
func _bite_offset() -> Vector3:
	var off := Vector3.ZERO
	if _hop_t >= 0.0:
		off = BITE_REACH - Vector3(BITE_TUG * smoothstep(0.03, 0.12, _hop_t), 0.0, 0.0)
		off *= 1.0 - maxf(smoothstep(0.0, 0.2, _hop_v), smoothstep(HOP_WAIT, HOP_WAIT + 0.14, _hop_t))
		off.y += smoothstep(0.0, 0.12, _hop_v) * (1.0 - smoothstep(0.86, 1.0, _hop_v)) * (HOP_LIFT * 4.0 * _hop_v * (1.0 - _hop_v) - _hop_low)
	elif _clip == "attack":
		off = BITE_REACH * (1.0 - smoothstep(0.1, 0.3, _clip_t))
	else:
		var left := _bite_left()
		var gather := smoothstep(0.0, 1.0, 1.0 - (left - BITE_AIM) / maxf(Motion.contact("bite") - BITE_AIM, 0.01))
		off = (BITE_GATHER * gather).lerp(BITE_REACH, smoothstep(0.0, 1.0, 1.0 - left / BITE_AIM)) * _motion_weight
	off.z = deg_to_rad(off.z)
	return off

## s do kontaktu w zapowiedzi, w czasie klipu (0,28 s): skala trudności skraca albo wydłuża przyczajenie, nie samo zamknięcie szczęk.
func _bite_left() -> float:
	return _motion_remaining if is_finite(_motion_remaining) and _clip != "attack" else maxf(Motion.contact("bite") - _motion_time, 0.0)

## Szarpnięcie łbem: po trafieniu zęby trzymają i rwą na boki, po pudle wilk otrząsa pysk. Szyja i głowa po połowie, w osi tułowia.
func _head_shake() -> void:
	var yaw := 0.0
	var roll := 0.0
	if _hop_t >= 0.0:
		var env := smoothstep(0.0, 0.03, _hop_t) * (1.0 - smoothstep(0.14, 0.30, _hop_t))
		yaw = deg_to_rad(34.0) * sin(TAU * _hop_t / 0.15) * env
		roll = deg_to_rad(16.0) * sin(TAU * _hop_t / 0.15 + 0.6) * env
	elif _clip == "attack" and _motion_name == "snap":
		var env := smoothstep(0.10, 0.16, _clip_t) * (1.0 - smoothstep(0.26, 0.42, _clip_t))
		yaw = deg_to_rad(16.0) * sin(TAU * (_clip_t - 0.10) / 0.14) * env
		roll = deg_to_rad(18.0) * sin(TAU * (_clip_t - 0.10) / 0.14 + 0.9) * env
	if absf(yaw) + absf(roll) < 0.001:
		return
	for n in ["tripo__Spine_4", "tripo__Head_0"]:
		var bi := _sk.find_bone(n)
		if bi >= 0:
			_rot_world(bi, Vector3.UP, yaw * 0.5)
			_rot_world(bi, Vector3.BACK, roll * 0.5)

## Żuchwa (SPEC `jaw`: kość; żaden klip jej nie rusza). Kąt ° od pozy modelu, który ma pysk uchylony: + zamyka, − otwiera.
const JAW_SHUT := 30.0
const JAW_OPEN := -26.0
const JAW_SNAP := 0.05                        ## s przed kontaktem: szczęki zaczynają się zamykać
var _jaw := 20.0
var _jaw_bone := -2                           ## −2: jeszcze nie szukana
var _jaw_axis := Vector3.RIGHT
const PANT_HZ := 3.2                          ## oddechów na sekundę w zadyszce po biegu (pies dyszy szybko i płytko)
func _jaw_step(delta: float, anim: String, running: bool) -> void:
	if _jaw_bone == -2:
		_jaw_bone = _sk.find_bone(String(_spec.get("jaw", "")))
		if _jaw_bone >= 0:
			_jaw_axis = (_sk.get_bone_global_rest(_jaw_bone).basis.orthonormalized().inverse() * Vector3.RIGHT).normalized()
	if _jaw_bone < 0:
		return
	var want := 20.0                              # spokojny: prawie zamknięta
	var rate := 12.0
	if _dead:
		want = -6.0
		rate = 5.0
	elif _wolf != null and _wolf.board_w > 0.5:   # drapie ze szczerzonymi kłami, w ciosie kłapie; kopiący węszy z zamkniętym pyskiem
		want = lerpf(lerpf(13.0, -14.0, _wolf.big_w) + 2.5 * sin(_lt() * 47.0), 22.0, _wolf.low_w)
		rate = 20.0
	elif _hop_t >= 0.0:
		want = JAW_SHUT if _hop_t < 0.17 else 6.0
		rate = 70.0 if _hop_t < 0.17 else 14.0
	elif _clip == "attack":                       # pudło: zęby zderzają się w powietrzu i zaraz znów są widoczne
		want = JAW_SHUT if _clip_t < 0.08 else 0.0
		rate = 70.0 if _clip_t < 0.08 else 14.0
	elif anim == "windup":
		var left := _bite_left()
		want = JAW_SHUT if left <= JAW_SNAP else lerpf(14.0, JAW_OPEN, smoothstep(0.0, 0.55, 1.0 - (left - JAW_SNAP) / maxf(Motion.contact("bite") - JAW_SNAP, 0.01)))
		rate = 70.0 if left <= JAW_SNAP else 30.0
	elif _hit_busy() > 0.3 or _wolf != null and _wolf.lie_w > 0.3:
		want = -18.0
		rate = 30.0
	elif _cry_open > 0.01:
		want = lerpf(22.0, -20.0, _cry_open)
		rate = 45.0
	elif _qeat > 0.01:
		want = 0.0
	elif anim == "sleep" or _qs > 0.5:
		want = 27.0
		rate = 6.0
	elif running:
		want = 14.0 + 7.0 * sin(_phase) * _gallop_w    # zieje w rytmie galopu
	elif _qguard > 0.5 and _pant_t > 0.3:
		want = 8.0 + 8.0 * sin(_lt() * PANT_HZ * TAU)      # po biegu zieje z otwartym pyskiem, dopiero potem zaciska kły
		rate = 24.0
	elif _qguard > 0.5:
		want = 17.0 + 2.5 * sin(_lt() * 61.0) * maxf(sin(_lt() * 2.1), 0.0)      # szczerzy kły, warga drga
	_jaw = lerpf(_jaw, want, 1.0 - exp(-rate * delta))
	# od pozy spoczynkowej: klipy nie mają ścieżki żuchwy, więc próbki niosą jej ostatni kąt i obrót względny by się sumował
	_sk.set_bone_pose_rotation(_jaw_bone, _sk.get_bone_rest(_jaw_bone).basis.get_rotation_quaternion() * Quaternion(_jaw_axis, deg_to_rad(_jaw)))

## Zwrot czworonoga (SPEC `turn_time`): głowa i szyja prowadzą, za nimi barki z przednimi łapami, biodra na końcu; łapy odrywają się i stają
## w nowym miejscu — przednie w pierwszej części obrotu, tylne w drugiej (`_turn_raise`). Do 1.7.912 wilk obracał się cały w 0,16 s, a łapy
## jechały po ziemi.
const QUAD_TURN_LIFT := 0.10                  ## m
func _quad_turn() -> void:
	if _face_chest == _face and _face_head == _face:
		return
	var chest := _turn_lead_yaw(_face_chest)
	var head := _turn_lead_yaw(_face_head) - chest
	for bi in _spine:
		_rot_world(bi, Vector3.UP, chest / float(_spine.size()))
	for n in ["tripo__Spine_4", "tripo__Head_0"]:
		var bi := _sk.find_bone(n)
		if bi >= 0:
			_rot_world(bi, Vector3.UP, head * 0.5)

## m, o ile łapa jest teraz nad ziemią w zwrocie; w biegu łapy niesie klip.
func _turn_raise(key: String) -> float:
	if _face == _face_goal or not _spec.has("turn_time"):
		return 0.0
	var u := 1.0 - 0.5 * absf(_face_goal - _face)
	var from := (0.42 if key.begins_with("tripo__1") else 0.0) + (0.10 if key.contains("Right") else 0.0)
	return QUAD_TURN_LIFT * sin(PI * clampf((u - from) / 0.46, 0.0, 1.0)) * (1.0 - _qw)

## Czy czworonóg idzie tyłem: cofa się przodem do ofiary (enemy_pack.gd). W trakcie obrotu też — ruch jest już w nową stronę, a ciało jeszcze nie.
func _backing() -> bool:
	if _spec.get("backs", false):
		return not _dead and _move_sign < 0.0 and absf(_face - _face_goal) < 0.01 and _sp == 0      # Ślepiec: krok w tył od gracza
	return not _dead and _move_sign < 0.0 and bool(_spec.get("quad", false)) and _spec.has("turn_time") and absf(_face - _face_goal) < 0.01

## Cztery łapy: cele w świecie i IK bez rozciągania kości, także podczas kłapnięcia pyskiem.
## W siadzie tylne nogi zostają z próbki (`_build_sit`: staw skokowy i śródstopie płasko na ziemi) — IK palców wbijał złożony
## staw skokowy w grunt (−1,7 cm; ENEMY_POLISH_PLAN.md E1); przy siadaniu i wstawaniu IK tylnych łap płynnie wygasa.
## Kotwica łapy (E4): gdy tor klipu odjedzie od zakotwiczonej łapy dalej niż QUAD_LOCK_SLACK, kotwica sunie za nim (najwyżej tyle od celu)
## zamiast przeskakiwać — do 1.7.857 przeskok po 0,32 m (35–37 cm w galopie). Podparcie łapy wygasa między QUAD_RELEASE[0] i [1] nad
## gruntem: odrywana łapa przechodzi od kotwicy do toru klipu, stawiana schodzi na grunt (do 1.7.857 cała łapa niżej niż 12 cm stała
## na ziemi i przy oderwaniu skakała o 12 cm w górę). `_foot_locks` — tylko łapy w pełnej podporze (testy, `ground_probes`).
const QUAD_LOCK_SLACK := 0.08
const QUAD_RELEASE := [0.04, 0.12]
var _q_anchor := {}                          ## łańcuch → kotwica łapy w świecie (także w trakcie odrywania)
func _quad_support() -> void:
	var rear_w := 1.0 - smoothstep(0.3, 0.8, _qs)
	for key in _q_limbs:
		var chain: Array = _q_limbs[key]
		var rear := String(key).begins_with("tripo__1")
		if rear and rear_w < 0.001 or not rear and _wolf != null and _wolf.board_w > 0.5:      # przednie na deskach: wolf_motion.gd `paws_on_boards`
			_foot_locks.erase(key)
			_q_anchor.erase(key)
			continue
		var sample := []                         # obroty łańcucha z próbki — do zmieszania z IK przy częściowym siadzie
		if rear and rear_w < 0.999:
			for index in 4: sample.append(_sk.get_bone_pose_rotation(chain[index]))
		var toe := _gp(chain[4])
		var world := _sk.global_transform * toe.origin
		var rest := _sk.global_transform * _sk.get_bone_global_rest(chain[4]).origin
		var foot_delta := toe.origin - _gp(chain[3]).origin
		var height: float = _sole_floor(key, _gp(chain[3]).basis) + (_sk.global_transform.basis * foot_delta).y if _sole_points.has(key) else global_position.y + float((ground_profile.get(key, {}) as Dictionary).get("height", 0.0)) + maxf(rest.y - global_position.y, 0.0)
		var raised := _turn_raise(String(key))   # krok w zwrocie: łapa w górze, choć próbka ma ją na ziemi
		var lift := world.y - height
		if lift > float(QUAD_RELEASE[1]):
			_foot_locks.erase(key)
			_q_anchor.erase(key)
			continue
		if raised > 0.0:
			lift = maxf(lift, 0.0) + raised       # od gruntu: w przysiadzie próbka ma łapy pod ziemią
			world.y = height + lift
		var hold := 1.0 - smoothstep(float(QUAD_RELEASE[0]), float(QUAD_RELEASE[1]), lift)
		var ground_pt := Vector3(world.x, height, world.z)
		var locked: Vector3 = _q_anchor.get(key, ground_pt)
		if hold >= 0.999 or _q_anchor.has(key):           # stawiana łapa (bez kotwicy) schodzi pionowo; kotwica od pełnej podpory
			# wysokość podeszwy zmienia się z obrotem łapy w podporze (i na stopniu): kotwica idzie za nią w pionie; dawne przestawienie
			# na grunt pod łapą przy różnicy > 2 cm przenosiło też zebrany luz — skok o QUAD_LOCK_SLACK w stępie
			locked.y = clampf(locked.y, height - 0.02, height + 0.02)
			if locked.distance_to(ground_pt) > QUAD_LOCK_SLACK:
				locked = ground_pt + (locked - ground_pt).limit_length(QUAD_LOCK_SLACK)
			_q_anchor[key] = locked
		var target := _sk.global_transform.affine_inverse() * world.lerp(locked, hold)
		var ankle_delta := _gp(chain[3]).origin - _gp(chain[2]).origin
		var ankle_basis := _gp(chain[2]).basis
		var foot_basis := _gp(chain[3]).basis
		var a := _gp(chain[0]).origin
		var mid := _gp(chain[1]).origin
		var end := _gp(chain[2]).origin
		var pole := (mid - (a + end) * 0.5).normalized()
		_two_bone(chain[0], chain[1], chain[2], a.distance_to(mid), mid.distance_to(end), target - foot_delta - ankle_delta, pole)
		# Zachowaj orientację stawu skokowego i palców z klipu. Dodatkowe celowanie
		# krótkimi kośćmi stopy skręcało skórę łapy przy prawie prostym kolanie.
		_set_global_basis(chain[2], ankle_basis)
		_set_global_basis(chain[3], foot_basis)
		for correction in 2:
			var penetration := _sole_penetration(key)
			if penetration < 0.001: break
			var world_target := _sk.global_transform * target
			world_target.y += penetration * 1.25
			target = _sk.global_transform.affine_inverse() * world_target
			_two_bone(chain[0], chain[1], chain[2], a.distance_to(mid), mid.distance_to(end), target - foot_delta - ankle_delta, pole)
			_set_global_basis(chain[2], ankle_basis)
			_set_global_basis(chain[3], foot_basis)
			if hold >= 0.999: _q_anchor[key] = world_target
		if not sample.is_empty():
			for index in 4:
				_sk.set_bone_pose_rotation(chain[index], (sample[index] as Quaternion).slerp(_sk.get_bone_pose_rotation(chain[index]), rear_w))
		if not _q_anchor.has(key) or hold < 0.999:
			_foot_locks.erase(key)
		elif (_sk.global_transform * _gp(chain[4]).origin).distance_to(_q_anchor[key]) > 0.02:
			_foot_locks.erase(key)                   # IK nie sięga kotwicy: nowa w następnej klatce
			_q_anchor.erase(key)
		else:
			_foot_locks[key] = _q_anchor[key]

## Postawa bojowa czworonoga (raport Trzosek-AAA A1): klip `idle_low` z modelu (wilk Quaterniusa, do 1.7.907 nieużywany) w chwili GUARD_U — kark
## poniżej barków; do tego przysiad z ciężarem na przodzie, pysk uniesiony z powrotem do poziomu (patrzy na ofiarę, nie w ziemię), uszy po sobie
## i ogon odsunięty od zadu. Łapy dostawia `_quad_support`.
const GUARD_U := 0.42                         ## ułamek klipu
const GUARD_IN := 0.16                        ## s: w czasie reakcji „zauważył cię” (alert 0,4 s) wilk zdąży wstać i zamrzeć
const GUARD_DROP := 0.14                      ## m szkieletu: tułów niżej
const GUARD_BONES := [["", -8.0], ["tripo__Spine_4", -10.0], ["tripo__Head_0", 52.0], ["bone_10", 70.0], ["bone_11", 70.0], ["bone_31", -30.0]]     ## [kość ("" — korzeń), ° wokół osi poprzecznej: + nos w górę, uszy w tył, ogon w dół]
func _build_guard() -> Array:
	_mix_quad(_sample_quad(GUARD_U * _qlen("idle_low"), "idle_low"), 1.0)
	_sk.set_bone_pose_position(0, _sk.get_bone_pose_position(0) + Vector3(0.0, -GUARD_DROP, 0.0))
	for spec in GUARD_BONES:
		var bi := 0 if String(spec[0]) == "" else _sk.find_bone(String(spec[0]))
		if bi >= 0:
			_rot_world(bi, Vector3.RIGHT, deg_to_rad(float(spec[1])))
	return _quad_snapshot()

## Próbka „siad” czworonoga (Trzosek czeka bez celu): budowana raz z pozy idle i zapamiętana jak próbki z animacji, więc `_pose_quad` miesza ją
## kość po kości z postawą stojącą i biegiem. Przestrzeń szkieletu: Y w górę, głowa w −Z, ogon w +Z.
##  - tułów obrócony o SIT_ANGLE wokół osi poprzecznej przez barki (barki zostają na wysokości, zad schodzi do ziemi),
##  - przednie nogi proste, obie łapy równo na ziemi pod barkami (IK; przy starym modelu próbka idle to klatka chodu z jedną łapą w górze),
##  - tylne nogi złożone: kolano w przód przy brzuchu, staw skokowy na ziemi pod zadem, śródstopie płasko w przód,
##  - szyja i głowa odgięte z powrotem (pysk poziomo, czujnie), ogon położony na ziemi za psem.
const SIT_ANGLE := 56.0
func _build_sit(idle: Array) -> Array:
	var ri: Array = idle[0]
	var pi_: Array = idle[1]
	for bi in ri.size():
		_sk.set_bone_pose_rotation(bi, ri[bi])
		_sk.set_bone_pose_position(bi, pi_[bi])
	var fl := [_sk.find_bone("tripo__0_Left_Limb_0"), _sk.find_bone("tripo__0_Right_Limb_0")]
	if fl[0] < 0 or fl[1] < 0:
		return idle
	var ground := 1e9                                     # poziom ziemi = najniższy palec w pozie stojącej
	for pre in ["tripo__0_Left", "tripo__0_Right", "tripo__1_Left", "tripo__1_Right"]:
		var t4 := _sk.find_bone(pre + "_Limb_4")
		if t4 >= 0:
			ground = minf(ground, _gp(t4).origin.y)
	var lens := {}                                        # długości odcinków nóg w pozie stojącej
	for pre in ["tripo__0_Left", "tripo__0_Right", "tripo__1_Left", "tripo__1_Right"]:
		var b0 := _sk.find_bone(pre + "_Limb_0")
		var b1 := _sk.find_bone(pre + "_Limb_1")
		var b2 := _sk.find_bone(pre + "_Limb_2")
		lens[pre] = [_gp(b0).origin.distance_to(_gp(b1).origin), _gp(b1).origin.distance_to(_gp(b2).origin)]
	var sh0 := (_gp(fl[0]).origin + _gp(fl[1]).origin) * 0.5
	# tułów: obrót korzenia i powrót barków na miejsce (lekko niżej — pies siedząc opuszcza przód)
	_rot_world(0, Vector3.RIGHT, deg_to_rad(SIT_ANGLE))
	var sh1 := (_gp(fl[0]).origin + _gp(fl[1]).origin) * 0.5
	_sk.set_bone_pose_position(0, _sk.get_bone_pose_position(0) + (sh0 - sh1) + Vector3(0.0, 0.035, -0.05))
	# szyja i głowa: pysk z powrotem do poziomu
	for spec in [["tripo__Spine_4", -0.22], ["tripo__Head_0", -0.50]]:
		var hb := _sk.find_bone(String(spec[0]))
		if hb >= 0:
			_rot_world(hb, Vector3.RIGHT, deg_to_rad(SIT_ANGLE) * float(spec[1]))
	# ogon: po ziemi do tyłu
	var tb := _sk.find_bone("bone_31")
	if tb >= 0:
		_rot_world(tb, Vector3.RIGHT, deg_to_rad(-SIT_ANGLE - 48.0))          # od 1.7.734 wyżej: koniec ogona był 16 cm pod ziemią
	# przednie nogi: proste, łapy równo pod barkami
	for pre in ["tripo__0_Left", "tripo__0_Right"]:
		var a := _sk.find_bone(pre + "_Limb_0")
		var m := _sk.find_bone(pre + "_Limb_1")
		var e := _sk.find_bone(pre + "_Limb_2")
		var f := _sk.find_bone(pre + "_Limb_3")
		var sh := _gp(a).origin
		var wrist := Vector3(sh.x * 1.05, ground + 0.17, sh.z - 0.09)
		_two_bone(a, m, e, float(lens[pre][0]), float(lens[pre][1]), wrist, sh + Vector3(0.0, -0.2, 0.6))
		_point_bone(e, f, _gp(e).origin + Vector3(0.0, -0.12, -0.035))
	# tylne nogi: złożone pod zadem
	for pre in ["tripo__1_Left", "tripo__1_Right"]:
		var a2 := _sk.find_bone(pre + "_Limb_0")
		var m2 := _sk.find_bone(pre + "_Limb_1")
		var e2 := _sk.find_bone(pre + "_Limb_2")
		var f2 := _sk.find_bone(pre + "_Limb_3")
		var hip := _gp(a2).origin
		var side := signf(hip.x)
		var hock := Vector3(hip.x + side * 0.06, ground + 0.07, hip.z + 0.10)
		_two_bone(a2, m2, e2, float(lens[pre][0]), float(lens[pre][1]), hock, hip + Vector3(side * 0.12, 0.05, -0.6))
		_point_bone(e2, f2, _gp(e2).origin + Vector3(side * 0.05, -0.015, -0.25))
	var rots := []
	var poss := []
	for bi in _sk.get_bone_count():
		rots.append(_sk.get_bone_pose_rotation(bi))
		poss.append(_sk.get_bone_pose_position(bi))
	return [rots, poss]

## Spoczynek Trzoska (TRZOSEK_REST_PLAN.md T1): śpiący według `IdleLife.pick` egzemplarza — [0, ⅓) siad i węszenie, [⅓, ⅔) sfinks,
## [⅔, 1) zwinięty; obudzony bez celu (`_rest_ok`: wraca do domu albo nasłuchuje) po REST_LIE_AFTER s kładzie się w sfinksa.
## Leżenie mieszane po siadzie, więc wstawanie to zejście obu wag (REST_LIE_OUT i 1/7 s siadu) — mieści się w reakcji „zauważył”.
const REST_LIE_AFTER := 4.0
const REST_LIE_IN := 0.6                      ## s kładzenia się (po siadzie)
const REST_LIE_OUT := 0.15                    ## s zrywania się
const REST_TIC_DEG := 7.0                     ## ° poderwania łba w tiku leżącego
const LIE_DROP := 0.42                        ## m szkieletu: o tyle niżej korzeń sfinksa (~55% wysokości barków)
const CURL_BEND := 12.0                       ## ° łuku tułowia zwiniętego na kręg (3 kręgi)
const CURL_DROP := 0.03                       ## m szkieletu: zwinięty niżej niż sfinks (brzuch rozpłaszczony)

func _rest_want(anim: String) -> String:
	if _life == null or _no_sit or not _spec.get("rest", false):
		return ""
	if anim == "sleep":
		return "" if _life.pick < 1.0 / 3.0 else ("lie" if _life.pick < 2.0 / 3.0 else "curl")
	return "lie" if anim == "idle" and _rest_t >= REST_LIE_AFTER else ""

## Próbka postoju (postawa bojowa, siad, sfinks, zwinięty i jego lustro) budowana raz z pozy idle; budowa przestawia szkielet, więc poza bieżącej
## klatki wraca na miejsce.
func _rest_sample(n: String) -> Array:
	if _qsamp.has(n):
		return _qsamp[n]
	var keep_r := []
	var keep_p := []
	for bi in _sk.get_bone_count():
		keep_r.append(_sk.get_bone_pose_rotation(bi))
		keep_p.append(_sk.get_bone_pose_position(bi))
	match n:
		"guard": _qsamp[n] = _build_guard()
		"sit": _qsamp[n] = _build_sit(_qsamp["idle"])
		"lie": _qsamp[n] = _build_lie(_qsamp["idle"], 0.0)
		"curl": _qsamp[n] = _build_lie(_qsamp["idle"], 1.0)
		_: _qsamp[n] = _build_lie(_qsamp["idle"], -1.0)
	for bi in keep_r.size():
		_sk.set_bone_pose_rotation(bi, keep_r[bi])
		_sk.set_bone_pose_position(bi, keep_p[bi])
	return _qsamp[n]

## Leżenie czworonoga. Przestrzeń szkieletu jak w `_build_sit` (Y w górę, głowa w −Z, ogon w +Z; +X ku kamerze przy zwrocie w prawo).
## `curl` = 0: sfinks — tułów obniżony o LIE_DROP, łokcie przy ziemi za barkami, przedramiona i łapy płasko w przód, tylne nogi
## złożone (kolano w przód przy brzuchu, staw skokowy na ziemi, śródstopie płasko w przód), łeb w górze, ogon po ziemi.
## `curl` = ±1: zwinięty — sfinks rozpłaszczony o CURL_DROP, tułów w łuk ku kamerze, łeb na łapach zwrócony ku zadowi, ogon
## owinięty z przodu (−1: lustro dla modelu obróconego o 180°, łuk dalej ku kamerze). Zwinięcie na boku (przechył korzenia) z boku
## czytało się jak kula z łbem do góry nogami — odrzucone przy T1.
func _build_lie(idle: Array, curl: float) -> Array:
	var ri: Array = idle[0]
	var pi_: Array = idle[1]
	for bi in ri.size():
		_sk.set_bone_pose_rotation(bi, ri[bi])
		_sk.set_bone_pose_position(bi, pi_[bi])
	if _sk.find_bone("tripo__0_Left_Limb_0") < 0:
		return idle
	var ground := 1e9
	var lens := {}
	for pre in ["tripo__0_Left", "tripo__0_Right", "tripo__1_Left", "tripo__1_Right"]:
		ground = minf(ground, _gp(_sk.find_bone(pre + "_Limb_4")).origin.y)
		var b0 := _sk.find_bone(pre + "_Limb_0")
		var b1 := _sk.find_bone(pre + "_Limb_1")
		var b2 := _sk.find_bone(pre + "_Limb_2")
		lens[pre] = [_gp(b0).origin.distance_to(_gp(b1).origin), _gp(b1).origin.distance_to(_gp(b2).origin)]
	var tb := _sk.find_bone("bone_31")
	# sfinks — także podstawa zwiniętego
	_sk.set_bone_pose_position(0, _sk.get_bone_pose_position(0) + Vector3(0.0, -LIE_DROP, 0.0))
	for spec in [["tripo__Spine_4", 10.0], ["tripo__Head_0", -6.0]]:          # łeb w górze, pysk poziomo
		var hb := _sk.find_bone(String(spec[0]))
		if hb >= 0:
			_rot_world(hb, Vector3.RIGHT, deg_to_rad(float(spec[1])))
	if tb >= 0:
		_rot_world(tb, Vector3.RIGHT, deg_to_rad(-22.0))                       # ogon wyżej, żeby leżał na ziemi, nie pod nią
	for pre in ["tripo__0_Left", "tripo__0_Right"]:
		var a := _sk.find_bone(pre + "_Limb_0")
		var m := _sk.find_bone(pre + "_Limb_1")
		var e := _sk.find_bone(pre + "_Limb_2")
		var f := _sk.find_bone(pre + "_Limb_3")
		var sh := _gp(a).origin
		var up := float(lens[pre][0])
		var hgt := sh.y - (ground + 0.06)
		var back := sqrt(maxf(up * up - hgt * hgt, 0.0))                           # łokieć na ziemi za barkiem
		var wrist := Vector3(sh.x, ground + 0.06, sh.z + back - float(lens[pre][1]) * 0.97)
		_two_bone(a, m, e, up, float(lens[pre][1]), wrist, sh + Vector3(0.0, -0.3, 0.8))
		_point_bone(e, f, _gp(e).origin + Vector3(0.0, -0.01, -0.14))
	for pre in ["tripo__1_Left", "tripo__1_Right"]:
		var a2 := _sk.find_bone(pre + "_Limb_0")
		var m2 := _sk.find_bone(pre + "_Limb_1")
		var e2 := _sk.find_bone(pre + "_Limb_2")
		var f2 := _sk.find_bone(pre + "_Limb_3")
		var hip := _gp(a2).origin
		var side := signf(hip.x)
		var hock := Vector3(hip.x + side * 0.08, ground + 0.05, hip.z - 0.02)
		_two_bone(a2, m2, e2, float(lens[pre][0]), float(lens[pre][1]), hock, hip + Vector3(side * 0.2, -0.1, -0.6))
		_point_bone(e2, f2, _gp(e2).origin + Vector3(side * 0.03, -0.01, -0.24))
	if curl != 0.0:
		# zwinięty: z sfinksa tułów wygięty w łuk ku kamerze (obrót wokół pionu nie odrywa łap od ziemi), łeb opuszczony na łapy
		# i zwrócony ku zadowi, ogon owinięty z przodu ciała; całość niżej o CURL_DROP
		var s := signf(curl)
		for nm in ["tripo__Spine_1", "tripo__Spine_2", "tripo__Spine_3"]:
			var sb := _sk.find_bone(nm)
			if sb >= 0:
				_rot_world(sb, Vector3.UP, deg_to_rad(-CURL_BEND) * s)
		for spec in [["tripo__Spine_4", -36.0, -40.0], ["tripo__Head_0", -12.0, -34.0]]:     # [pochylenie, skręt ku zadowi]
			var hb2 := _sk.find_bone(String(spec[0]))
			if hb2 >= 0:
				_rot_world(hb2, Vector3.RIGHT, deg_to_rad(float(spec[1])))
				_rot_world(hb2, Vector3.UP, deg_to_rad(float(spec[2])) * s)
		if tb >= 0:
			_rot_world(tb, Vector3.RIGHT, deg_to_rad(-12.0))
			_rot_world(tb, Vector3.UP, deg_to_rad(55.0) * s)
			for nm in ["tripo__Tail_0", "tripo__Tail_1", "tripo__Tail_2"]:
				var tt := _sk.find_bone(nm)
				if tt >= 0:
					_rot_world(tt, Vector3.UP, deg_to_rad(30.0) * s)
		_sk.set_bone_pose_position(0, _sk.get_bone_pose_position(0) + Vector3(0.0, -CURL_DROP, 0.0))
	var rots := []
	var poss := []
	for bi in _sk.get_bone_count():
		rots.append(_sk.get_bone_pose_rotation(bi))
		poss.append(_sk.get_bone_pose_position(bi))
	return [rots, poss]

## Jedzenie (TRZOSEK_REST_PLAN.md T2): klip `eat` (Eating z wilka Quaterniusa) w pętli, przesunięty w fazie z ziarna egzemplarza; co EAT_JERK_GAP s
## szarpnięcie — łeb i szyja w górę i w bok na EAT_JERK_S, jak przy odrywaniu kęsa. Wstawanie jak z leżenia (REST_LIE_OUT).
const EAT_IN := 0.5                           ## s przejścia do jedzenia
const EAT_JERK_GAP := Vector2(1.5, 3.0)       ## s między szarpnięciami (z ziarna, osobno dla każdego)
const EAT_JERK_S := 0.35
const EAT_JERK_DEG := Vector2(11.0, 7.0)      ## ° w górę (wokół osi poprzecznej) i w bok (wokół pionu)
const EAT_Z := -0.16                          ## m: jedzący przesunięty w głąb (tylko obraz) — pysk nad zwłokami (view3d CORPSE_Z −0,3)
const GORE_R := 0.18                          ## m świata: promień krwi na pysku jedzącego (wokół końca pyska)

func _eat_ph() -> float:
	return _life.pick * 7.0 if _life != null else 0.0

func _eat_jerk() -> void:
	var t := _lt() + _eat_ph()
	# kolejne szarpnięcia w odstępach z ziarna: numer szarpnięcia → odstęp (bez stanu, ten sam przebieg przy każdym FPS)
	var gap_mid := (EAT_JERK_GAP.x + EAT_JERK_GAP.y) * 0.5
	var n := floorf(t / gap_mid)
	var off := (fposmod(sin(n * 12.9898 + _eat_ph() * 78.233) * 43758.5453, 1.0) - 0.5) * (EAT_JERK_GAP.y - EAT_JERK_GAP.x)
	var u := (t - n * gap_mid - maxf(off, 0.0)) / EAT_JERK_S
	if u < 0.0 or u > 1.0:
		return
	var k := sin(PI * u) * (1.0 - u * 0.4) * _qeat
	var side := 1.0 if fposmod(n, 2.0) < 1.0 else -1.0
	for spec in [["tripo__Spine_4", 0.6], ["tripo__Head_0", 0.4]]:
		var hb := _sk.find_bone(String(spec[0]))
		if hb >= 0:
			_rot_world(hb, Vector3.RIGHT, deg_to_rad(EAT_JERK_DEG.x) * k * float(spec[1]))
			_rot_world(hb, Vector3.UP, deg_to_rad(EAT_JERK_DEG.y) * k * float(spec[1]) * side)

## Krew na pysku jedzącego (shader `gore`): koniec pyska z siatki (`_muzzle_rest`), co klatkę przez bieżącą pozę jego kości do świata.
## Po celnym ugryzieniu (`_maw`) mniejsza: wilk, który kogoś ugryzł, ma to na pysku do końca.
func _gore_update() -> void:
	if not _fed and _maw == 0 or _sk == null:
		return
	var tip := muzzle_world()
	if tip == Vector3.INF:
		return
	var r := GORE_R if _fed else float((_spec["maw"] as Array)[_maw - 1])
	for m in _mats:
		(m as ShaderMaterial).set_shader_parameter("gore", Vector4(tip.x, tip.y, tip.z, r))

## Krew na pysku Żercy (SPEC `maw_at`): punkt idzie sztywno z kością głowy, jak oczy.
var _maw_wet := false
func _maw_update() -> void:
	var tip := maw_world()
	_maw_wet = true
	for m in _mats:
		(m as ShaderMaterial).set_shader_parameter("gore", Vector4(tip.x, tip.y, tip.z, float((_spec["maw"] as Array)[_maw - 1])))

func maw_world() -> Vector3:
	var at: Array = _spec["maw_at"]
	var rest := _sk.get_bone_global_rest(_b["Head"])
	return _sk.global_transform * (_gp(_b["Head"]) * (rest.affine_inverse() * (rest.origin + _eye_fwd * float(at[0]) + Vector3.UP * float(at[1]))))

## Koniec pyska w świecie (krew na pysku, testy: pysk nad ciałem). INF, gdy model nie ma siatki ze skórą.
func muzzle_world() -> Vector3:
	if _sk == null:
		return Vector3.INF
	var mz: Array = _muzzle_rest()
	if int(mz[0]) < 0:
		return Vector3.INF
	return _sk.global_transform * (_gp(int(mz[0])) * (mz[1] as Vector3))

static var _muzzle_cache: Dictionary = {}

## Koniec pyska: średnia MUZZLE_N wierzchołków siatki najdalej w przód (−Z szkieletu, głowa) w pozie spoczynkowej, zakotwiczona w kości,
## która ma w nich największą wagę (u Trzoska Head_2 / Head_3 — nie Head_0, bo pysk sięga 0,5 m przed nią). [kość, punkt w przestrzeni kości].
const MUZZLE_N := 8
func _muzzle_rest() -> Array:
	if _muzzle_cache.has(kind):
		return _muzzle_cache[kind]
	var pts: Array = []                          # [z, punkt, {kość: waga}]
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.skin == null or mi.mesh == null:
			continue
		var xf := _transform_under(_sk, _model).affine_inverse() * _transform_under(mi, _model)
		for surface in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_BONES] == null:
				continue
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / vertices.size()
			for v in vertices.size():
				var point := Vector3.ZERO
				var bw := {}
				for slot in per:
					var idx := v * per + slot
					var w := weights[idx]
					if w < 0.0001:
						continue
					var bone := mi.skin.get_bind_bone(bones[idx])
					if bone < 0:
						bone = _sk.find_bone(mi.skin.get_bind_name(bones[idx]))
					if bone < 0:
						continue
					point += _sk.get_bone_global_rest(bone) * mi.skin.get_bind_pose(bones[idx]) * (xf * vertices[v]) * w
					bw[bone] = float(bw.get(bone, 0.0)) + w
				if pts.size() < MUZZLE_N or point.z < float(pts[-1][0]):
					pts.append([point.z, point, bw])
					pts.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
					if pts.size() > MUZZLE_N:
						pts.pop_back()
	var out := [-1, Vector3.ZERO]
	if not pts.is_empty():
		var tot := {}
		var c := Vector3.ZERO
		for p in pts:
			c += p[1] as Vector3
			for bn in (p[2] as Dictionary):
				tot[bn] = float(tot.get(bn, 0.0)) + float(p[2][bn])
		c /= float(pts.size())
		var best := -1
		for bn in tot:
			if best < 0 or float(tot[bn]) > float(tot[best]):
				best = int(bn)
		out = [best, _sk.get_bone_global_rest(best).affine_inverse() * c]
	_muzzle_cache[kind] = out
	return out

var _sink_y := 0.0

## Droga hamowania z malejącą prędkością. Po osiadaniu wystarcza sam zegar wygaszenia.
## Rozpęd ciała, ragdoll i spoczynek: zwłoki zastygają po upadku, gdy fizyka usnęła (najpóźniej RAG_REST_MAX s po nim, jeśli
## leżą na czymś; oparte o stopień albo ścianę czekają jeszcze na opadającą nogę, do RAG_LEG_WAIT s).
func _finish_death_pose() -> void:
	var travel := clampf(_dead_t / 0.46, 0.0, 1.0)
	_tilt.position.x += _death_slide * travel * (2.0 - travel)
	var back := float((_spec.get("death", {}) as Dictionary).get("back", 0.0))
	if back > 0.0:                               # szeroki Rzeźnik pada w głąb: bark i ręka od strony kamery nie wychodzą przed krawędź gruntu
		_tilt.position.z -= back * _face_goal * smoothstep(0.0, _contact_at() * _death_dur(), _dead_t)
	_apply_ragdoll()
	var settle := _calm_t()
	var calm := _ragdoll == null or not _ragdoll.valid() or _ragdoll.asleep \
			or (_dead_t >= settle + RAG_REST_MAX and _ragdoll.touched.has(1) and _ragdoll.torso_speed < RAG_REST_SPEED
					and (_dead_t >= settle + RAG_LEG_WAIT or not (_ragdoll.propped() and _ragdoll.leg_falling())))
	_death_rest = _dead_t >= settle + 0.10 and calm and not (_rest_moves and _dead_t < settle + REST_BLADE_WAIT)
	if _death_rest:
		_rest_at = minf(_rest_at, _dead_t)
	if _death_rest and _ragdoll != null:
		_ragdoll.asleep = true                   # zastygłe zwłoki są dla innych ciał nieruchome (całe wypchnięcie po stronie spadającego)

## Widok skraca leżenie (zwłoki poza kadrem, za dużo ciał): zapadanie zaczyna się teraz, ale nie wcześniej niż CORPSE_HOLD po upadku
## ani przed zastygnięciem (`_lie_t`) — spadające ciało znika dopiero na ziemi.
func shorten_corpse() -> void:
	var lie := _lie_t()
	corpse_hold = minf(corpse_hold, maxf(maxf(_dead_t, _settle_t() + CORPSE_HOLD) - lie, 0.0))

## Zdarzenie lokalne. Gdy wróg ginie w locie, kontakt wyznacza grunt z widoku 2D.
func take_death_contact() -> bool:
	if not _dead or _death_hit or (_is_non_mixamo() and kind != "leech"):
		return false
	if _dead_t < (_land_t if _land_t > 0.0 else _contact_at() * _death_dur()):
		return false
	_death_hit = true
	return true

func _sink(t: float) -> void:
	if not _is_non_mixamo():
		_sink_y = 0.0
		return
	var k := clampf((t - CORPSE_HOLD) / float(_spec.get("sink_dur", CORPSE_SINK)), 0.0, 1.0)
	var depth := clampf(_model_h * _scale * float(_spec.get("sink_frac", 0.5)), 0.12 if kind == "cma" else 0.5, 4.0 if _vein_rig != null else 2.5)         # duży model zapada się głębiej, żeby zniknąć w terenie
	_sink_y = -depth * k * k

## Czas animacji śmierci (s): profil modelu albo domyślny dla klasy.
func _death_dur() -> float:
	var dk: Dictionary = _spec.get("death", {})
	if dk.has("dur"):
		return float(dk["dur"]) * _death_var.z                                     # rozrzut osobnika (die)
	if _spec.has("death_dur"):
		return float(_spec["death_dur"])
	return float(DEATH_DUR["quad" if _spec.get("quad", false) else "biped"])

## Część czasu upadku, w której ciało uderza o grunt (dźwięk kontaktu, osłabienie napędu ragdolla).
func _contact_at() -> float:
	if kind == "leech": return LeechMotion.FALL_T / LeechMotion.DEATH_S
	if kind == "lupacz": return 0.39
	if kind == "trzosek": return 0.37
	if _spec.get("crawler", false): return 0.56
	return _body_contact_phase()

## Moment przejęcia ciężaru przez tułów, w części czasu animacji.
func _body_contact_phase() -> float:
	var dk: Dictionary = _spec.get("death", {})
	if dk.has("contact"):
		return float(dk["contact"])
	match kind:
		"slepiec": return 0.60
		"podsluchacz": return 0.65
		"kaplan": return 0.76
		"mimik": return 0.68
		"rzeznik": return 0.71
		"wolek": return 0.73
	return 0.62

## Próbki kończyn obejmują palce, pazury i stopy. Przypisanie jest stałe dla szkieletu.
func _prepare_limb_hulls() -> void:
	var mains := _hull_mains()
	for side: String in ["Right", "Left"]:
		for part: String in ["UpLeg", "Arm"]:
			_limb_hulls[_b[side + part]] = []
	for i in _hull.size():
		var sample: Array = _hull[i]
		var bone := mains[i]
		while bone >= 0 and not _limb_hulls.has(bone):
			bone = _sk.get_bone_parent(bone)
		if bone >= 0:
			_limb_hulls[bone].append(sample)

## Obrót ramienia lub uda wokół stawu. Ograniczeniem jest najniższy punkt
## powierzchni, nie środek dłoni. Ruch jednej kończyny nie podnosi reszty ciała.
func _settle_limbs(u: float, contact: float) -> void:
	if _limb_hulls.is_empty():
		_prepare_limb_hulls()
	var tr := _sk.global_transform
	var poses := {}
	for side: String in ["Right", "Left"]:
		var near := side == "Right"
		var first := near == (_death_side > 0.0)
		var delay := 0.0 if first else 0.055
		for arm in [true, false]:
			if arm and kind == "rzeznik" and side == String(_spec.get("grip", "")):
				continue
			var start := contact + delay - (0.06 if arm else 0.03)
			var weight := smoothstep(start, minf(start + 0.22, 1.0), u)
			if weight <= 0.0:
				continue
			var a: int = _b[side + ("Arm" if arm else "UpLeg")]
			var b: int = _b[side + ("Hand" if arm else "Foot")]
			var origin := tr * _gp(a).origin
			var span := tr * _gp(b).origin - origin
			var across := Vector3(span.x, 0.0, span.z)
			if across.length() < 0.06:
				continue
			across = across.normalized()
			# Dodatni kąt podnosi koniec. Pomijaj punkty przy osi obrotu.
			var limit := -0.95
			for sample in _limb_hulls[a]:
				var p := tr * _hull_point(sample, poses) - origin
				var x := p.dot(across)
				if x <= 0.06:
					continue
				var radius := sqrt(x * x + p.y * p.y)
				var dy := global_position.y + 0.012 - origin.y
				if dy <= -radius:
					continue
				limit = maxf(limit, asin(clampf(dy / radius, -1.0, 1.0)) - atan2(p.y, x))
			var angle := clampf(limit, -0.88, 0.0) * weight
			var axis := (tr.basis.inverse() * across.cross(Vector3.UP)).normalized()
			_rot_world(a, axis, angle)

func _pose_crawler(anim: String) -> void:
	_sk.reset_bone_poses()
	var hips: int = _b["Hips"]
	var ph := _lt() * TAU / 2.4
	var tilt := 0.0
	var curl := 0.0                                # rad: zwijanie wszystkich kończyn — tylko w śmierci
	var fall_back := String(_spec.get("death_fall", "")) == "back"
	var back := 0.0                                # m: przesunięcie bioder
	var lean_x := 0.0                              # stopnie: dodatkowe pochylenie bioder w przód (+)
	var arms_x := 0.0                              # stopnie: wymach ramion w przód (+X szkieletu, jak IK chodu)
	var legs_x := 0.0                              # stopnie: wymach ud w przód (+); kanał `leg` klipów i lot — ramion nie rusza
	var hd := Vector3.ZERO                         # przesunięcie bioder (jedno wywołanie _move_global: ustawia pozycję bezwzględnie)
	if anim == "run" or anim == "walk":
		hd = Vector3(0.0, 0.03 * cos(2.0 * _phase), 0.0)
		for side in ["Right", "Left"]:
			var sw := sin(_phase + (0.0 if side == "Right" else PI))
			_rot_world(_b[side + "Arm"], Vector3.BACK, deg_to_rad(-30.0 * sw))
			_rot_world(_b[side + "UpLeg"], Vector3.BACK, deg_to_rad(-26.0 * sw))
	elif _clip == "" and anim != "windup":
		# oddech tylko w spoczynku: w klipie ataku i trafienia łapy nie mają podparcia z IK, a opadanie bioder z fazy oddechu
		# (od 1.7.584 losowej dla egzemplarza) wbijało Żercę po ciosie do 3,5 cm w podłogę (audit_enemy_assets.gd, recovery)
		hd = Vector3(0.0, 0.012 * sin(ph), 0.0)
		if low_hp > 0.0:                           # ciężki oddech przy niskim zdrowiu (Żerca)
			hd.y *= 1.0 + float(((_spec["wounds"] as Dictionary).get("breath", [0.0, 0.0]) as Array)[0]) * low_hp
	# ładowanie skoku: biodra w dół i pochylone, dłonie i stopy zostają na gruncie (IK podparcia niżej) — do 1.7.854 ramiona
	# obracały się swobodnie o 35° i pazury wchodziły w podłogę (Skoczek −16 cm, Żerca −25 cm; ENEMY_POLISH_PLAN.md E1).
	# SPEC `load_ease` [s, s]: przysiad Żercy narasta i puszcza przez tyle — włączany w jednej klatce rzucał głową o 5,5 px
	var load_to := 1.0 if anim == "windup" and not _dead else 0.0
	if _spec.has("load_ease"):
		var ease: Array = _spec["load_ease"]
		if (_motion_remaining if is_finite(_motion_remaining) else Motion.contact(_motion_name) - _motion_time) <= float(ease[1]) + 0.001:
			load_to = 0.0                          # puszcza tuż przed uderzeniem: w samym uderzeniu tułów jest już nad graczem
		_load_w = move_toward(_load_w, load_to, _pose_dt / float(ease[0 if load_to > 0.0 else 1]))
	else:
		_load_w = load_to
	if _load_w > 0.0:
		var load_k := smoothstep(0.0, 1.0, _load_w)
		hd.y -= 0.18 * load_k
		_rot_world(hips, Vector3.BACK, deg_to_rad(-22.0 * load_k))
	var roll := 0.0                                # rad: przewrót wokół osi długiej tułowia (śmierć)
	var neck_x := 0.0
	if _dead:
		var dd := _death_dur()
		var u := clampf(_dead_t / dd, 0.0, 1.0)
		var jerk := smoothstep(0.0, 0.2, u) * (1.0 - smoothstep(0.2, 0.45, u))
		var flip := smoothstep(0.18 if fall_back else 0.12, 0.74, u)
		if _land_t > 0.0:
			flip = smoothstep(0.0, _land_t + 0.16, _dead_t)
		# „martwy owad”: grzbietem do gruntu, kończyny zwinięte w górę; podłogę trzyma otoczka skóry (koniec funkcji). Skoczek
		# (tułów poziomy) przewraca się przez bok, Żerca (tułów pionowy) pada w tył — przewrót przez bok stawiał ją na głowie.
		# Do 1.7.854 oba padały w tył o 80° bez otoczki: siadały na zadzie i wbijały się w podłogę (−68 / −87 cm).
		var fall := flip
		if fall_back:
			# Po kontakcie z gruntem ciężkie łapy rozwierają się wcześniej niż pazury.
			legs_x = -26.0 * smoothstep(0.55, 0.94, u)
			tilt = deg_to_rad(CRAWLER_DEATH_BACK) * fall
			neck_x = fall
			roll = deg_to_rad(CRAWLER_DEATH_TWIST) * fall * _death_side
		else:
			roll = deg_to_rad(CRAWLER_DEATH_ROLL) * fall * _death_side
			if _death_hanging:
				# Chwyty odpuszczają, ale grzbiet nadal jest skierowany w dół.
				# Kompensuj prostowanie obrotu z pozy zwisu zamiast robić drugi przewrót.
				roll = PI * (1.0 - smoothstep(0.0, 1.0, _inv_w)) - deg_to_rad(12.0) * fall
		curl = deg_to_rad(55.0 - (32.0 if fall_back else 19.0) * smoothstep(0.56, 1.0, u)) * flip + deg_to_rad(8.0) * sin(_dead_t * 34.0) * (1.0 - u) * flip
		lean_x = -18.0 * jerk
		_sink(_dead_t - _settle_t())
	elif _clip == "hit":
		var u := _clip_t / clip_duration("hit")
		var k := sin(PI * minf(u * 1.35, 1.0)) * (1.0 - u)
		back = -0.10 * k
		lean_x = -16.0 * k
		arms_x = -18.0 * k
	elif _clip == "attack" and _motion_weight < 0.001:
		var u := _clip_t / clip_duration("attack")
		var load := smoothstep(0.0, 0.25, u) * (1.0 - smoothstep(0.25, 0.4, u))
		var spring := smoothstep(0.25, 0.45, u) * (1.0 - smoothstep(0.55, 1.0, u))
		back = -0.10 * load + 0.16 * spring
		lean_x = 14.0 * load + 24.0 * spring
		arms_x = 50.0 * spring - 20.0 * load                         # zamach: ręce cofnięte, skok: wyrzut w przód
	if not _dead and not _motion_values.is_empty():
		lean_x = lerpf(lean_x, float(_motion_values.get("lean", 0.0)), _motion_weight)
		arms_x = lerpf(arms_x, float(_motion_values.get("arm", 0.0)), _motion_weight)
		back = lerpf(back, float(_motion_values.get("shift", 0.0)), _motion_weight)
		legs_x = lerpf(legs_x, float(_motion_values.get("leg", 0.0)), _motion_weight)
	_lj_w = 0.0
	if _spec.has("limb_jerk") and not _dead and _lj_t < _lj_dur:
		var ju := _lj_t / _lj_dur
		_lj_w = smoothstep(0.0, 0.2, ju) * (1.0 - smoothstep(0.2, 1.0, ju)) * _lj_k     # szybkie szarpnięcie, wolniejszy powrót
		# łapy bez podparcia (lot, zwis, cios) szarpie obrót; podparte — przesunięcie celu IK w `_crawler_support` (`_jerk_off`)
		if _lj_front:
			arms_x -= float(_spec["limb_jerk"]["deg"]) * _lj_w
		else:
			legs_x += float(_spec["limb_jerk"]["deg"]) * _lj_w
	var spread := 0.0                              # rad: łapy na boki (spadek Skoczka spod stropu)
	if _air_w > 0.002 and _drop_fall:               # A2: spod stropu łapy szeroko, pazury w dół, tułów poziomo — do 1.7.925 wyciągnięte w przód jak w skoku
		lean_x += 3.0 * _air_w
		arms_x += DROP_ARMS * _air_w
		legs_x += DROP_LEGS * _air_w
		spread = deg_to_rad(DROP_SPREAD) * _air_w
	elif _air_w > 0.002 and _hop_on:               # A4: odskok po mocnym trafieniu — odrzucony w tył, nie rzuca się na gracza jak w doskoku
		lean_x -= HOP_LEAN * _air_w
		arms_x += HOP_ARMS * _air_w
		legs_x += HOP_LEGS * _air_w
	elif _air_w > 0.002:                            # skok: ręce wyrzucone do przodu, nogi odrzucone w tył, tułów pochylony — jak w ataku z sufitu
		var rise_c := clampf(-_air_vy / 275.0, 0.0, 1.0)
		var leap := _air_w * (1.0 - _drag_w)       # z ofiarą wchodzi na stopień, a nie rzuca się w przód
		lean_x += (16.0 * rise_c + 6.0) * leap
		arms_x += 48.0 * leap
		legs_x += -26.0 * leap * (1.0 - clampf(_air_vy / 380.0, 0.0, 1.0) * 0.7)
	if _landing_t < Motion.recovery("landing"):
		var landing := Motion.sample("landing", _landing_t)
		var land_k := float(_spec.get("land_k", 1.0))
		hd.y -= float(landing.get("drop", 0.0)) * _landing_strength * land_k
		lean_x += float(landing.get("lean", 0.0)) * _landing_strength * land_k
	if edge_feet() and not _dead:
		_edge_low = move_toward(_edge_low, 1.0 if anim in ["walk", "run"] and _drag_to == 0.0 else 0.0, _pose_dt / 0.2)
		hd.y -= EDGE_CROUCH * smoothstep(0.0, 1.0, _edge_low)
	if _drag_w > 0.0 and not _dead:
		var tug := maxf(0.0, -sin(2.0 * _phase)) if anim in ["walk", "run"] else 0.0
		hd.y -= DRAG_DROP * _drag_w
		back -= DRAG_TUG * tug * _drag_w
		var stoop := _drag_stoop()
		lean_x += (DRAG_LEAN - 6.0 * tug + stoop) * _drag_w
		var over := maxf(_bend_w, _eat_w) * _drag_w
		lean_x += BEND_LEAN * over * (1.0 - stoop / DRAG_STOOP_MAX)
		hd.y -= BEND_DROP * over
		if _yank_t < YANK_END:
			var reach := 1.0 - smoothstep(-0.02, 0.08, _yank_t)
			var pull := smoothstep(0.0, 0.16, _yank_t) * (1.0 - smoothstep(0.22, YANK_END, _yank_t))
			lean_x += (YANK_REACH * reach - YANK_LEAN * pull) * _drag_w
			hd.y -= YANK_DROP * reach * _drag_w
			back -= YANK_BACK * pull * _drag_w
		back += (_sk.global_transform.basis.inverse() * Vector3(_drag_wall * PX, 0.0, 0.0)).x
	else:
		_drag_wall = 0.0
		_drag_wall_v = 0.0
	var squeeze := 0.0                            # pełzacz pod niską kratą: biodra niżej
	if not _dead and _inv_w < 0.01:
		squeeze = minf(_squeeze_amount(), _sk.get_bone_global_rest(hips).origin.y * SQUEEZE_DROP_MAX)
		if _drag_w > 0.0:
			squeeze = move_toward(_drag_sq, squeeze, DRAG_SQUEEZE_V * _pose_dt / _scale)
		_drag_sq = squeeze
		hd.y -= squeeze
	if not _dead and _hr_x != Vector4.ZERO:
		back -= _hr_x.w * 0.5
		hd.y -= absf(_hr_x.y) * 0.35
		lean_x -= _hr_x.x * 0.35
	var grip := _grip_weight()
	if grip > 0.0:
		# zwis (do góry nogami oś Y szkieletu patrzy w dół świata): spokojnie biodra odchodzą od stropu, w poruszeniu przyciska się do niego,
		# po puszczeniu dłoni tułów zwisa z tylnych łap
		hd.y += (HANG_SAG * (1.0 - _stir_w) - STIR_COIL * _stir_w * (1.0 - _letgo_w) + LETGO_SWING * _letgo_w) * grip
	_move_global(hips, hd + Vector3(back, 0.0, 0.0))
	if lean_x != 0.0:
		_rot_world(hips, Vector3.BACK, -deg_to_rad(lean_x))
	if arms_x != 0.0:
		for side in ["Right", "Left"]:
			_rot_world(_b[side + "Arm"], Vector3.BACK, deg_to_rad(arms_x))
	if legs_x != 0.0:
		for side in ["Right", "Left"]:
			_rot_world(_b[side + "UpLeg"], Vector3.BACK, deg_to_rad(legs_x))
	if spread != 0.0:
		for side in ["Right", "Left"]:
			var sg := -1.0 if side == "Right" else 1.0     # obrót wokół osi tułowia: prawe łapy ku +Z szkieletu, lewe ku −Z
			_rot_world(_b[side + "Arm"], Vector3.RIGHT, spread * sg)
			_rot_world(_b[side + "UpLeg"], Vector3.RIGHT, spread * sg)
	if curl != 0.0:
		for side in ["Right", "Left"]:
			_rot_world(_b[side + "Arm"], Vector3.BACK, curl)
			_rot_world(_b[side + "UpLeg"], Vector3.BACK, curl if fall_back else -curl)     # na plecach kolana do piersi (w górę)
	if neck_x > 0.0:
		_rot_world(_b["Spine2"], Vector3.BACK, deg_to_rad(CRAWLER_DEATH_NECK.x) * neck_x)
		_rot_world(_sk.find_bone(PRE + "Neck"), Vector3.BACK, deg_to_rad(CRAWLER_DEATH_NECK.y) * neck_x)
		_rot_world(_b["Head"], Vector3.BACK, deg_to_rad(CRAWLER_DEATH_NECK.z) * neck_x)
	if not _dead:
		_sink_y = 0.0
	_tilt.basis = Basis(Vector3.BACK, tilt) * Basis(Vector3.RIGHT, roll)
	_tilt.position = Vector3(0.0, _sink_y, 0.0)
	# „sleep": wisi pod sufitem do góry nogami (chwyty u górnej krawędzi ramki sprite'a); przy budzeniu i spadaniu płynny obrót wokół osi ciała
	var iw := smoothstep(0.0, 1.0, _inv_w)
	_pivot.rotation = Vector3(PI * iw, 0.0, 0.0)
	_pivot.position.y = float(_spec.get("hang_h", _spec["frame_h"])) * PX * iw
	# podparcie IK: spoczynek, chód, sen przy ziemi (bez `hang`) i zapowiedź skoku — ładowanie robią biodra, nie oderwane łapy
	var support := not _dead and not _airborne and iw < 0.01
	var resting := support and _clip == "" and anim in ["idle", "walk", "run", "windup", "sleep"]
	# Oddech i odrzut przed IK, żeby dłonie nadal podpierały tułów.
	if not _dead and _hr_x != Vector4.ZERO:
		_rot_world(_b["Spine2"], Vector3.BACK, deg_to_rad(_hr_x.x * 0.5))
		_rot_world(_b["Head"], Vector3.BACK, deg_to_rad(_hr_x.x * 0.8))
	if resting and anim in ["sleep", "idle"]:
		var calm := (1.0 - _hit_busy()) * (1.0 - _drag_w)
		_idle_post(calm)
		_apply_heed(_heed_w * calm)
	if _hd_x != Vector2.ZERO and not _dead and _spec.has("veil"):      # trafienie w głowę (raport Zerca-AAA O9)
		_rot_world(_b["Head"], Vector3.BACK, _hd_x.x)
		_rot_world(_b["Head"], Vector3.UP, _hd_x.y)
	if _drag_w > 0.0 and not _dead:
		_feast_head()
	if grip > 0.0:
		_idle_post((1.0 - _hit_busy()) * grip * (1.0 - _letgo_w))       # oddech w zwisie, przed IK chwytu
	if _drag_w > 0.0 and not _dead:
		_drag_reach(hips)
	if resting:
		_crawler_support(anim, ["arm", "leg"], DRAG_HOP_LIFT * _air_w if _drag_w > 0.0 else 0.0)
	elif grip > 0.0:
		_ceiling_grip(grip)
		if _look_w > 0.001:
			var tr: Array = _spec["track"]
			_turn_head(_look_rel, _look_w * grip, float(tr[2]), float(tr[3]))
	elif support and _clip == "attack":
		# chwyt z ziemi: ręce w przód z klipu, stopy na gruncie — pod niską kratą (squeeze) biodra są niżej, a nogi bez IK
		# wchodziły w podłogę na 24 cm (test_headroom.gd; do E1 ukryte w obwiedni wadliwej zapowiedzi)
		_crawler_support(anim, ["leg"], 0.0)
	elif _drag_w > 0.0 and not _dead and _airborne:
		_crawler_support("walk", ["leg"], DRAG_HOP_LIFT * _air_w)       # skok na stopień z ofiarą: nogi zostają pod tułowiem, podkurczone
	if (resting or (support and _clip == "attack")) and (anim == "windup" or squeeze > 0.001) and _spec.get("death_floor", false) and is_inside_tree():
		# przysiad (zapowiedź, schylanie) zgina kolano, a palce Żercy mają 20% wagi goleni: obracają się z nią i wchodziły
		# do 3 cm w podłogę (ENEMY_POLISH_PLAN.md E1) — stopy wstają na palce o zmierzoną głębokość otoczki skóry
		var pen := _floor_penetration(true)
		if pen > 0.002:
			_crawler_support(anim, ["leg"], pen / _sk.global_transform.basis.get_scale().y)
	# pazury Żercy v2 (A6d): zgięcie z kodu jak u dwunożnych — w chodzie lekko, w zapowiedzi i ataku rozczapierzone, w zwisie zaciśnięte
	var walking := 1.0 if anim in ["walk", "run"] else 0.0
	_curl_claws(_pose_dt, walking * (1.0 - _drag_w), 1.0 if anim == "windup" else 0.0, 1.0 if _clip == "attack" else 0.0, 1.0 if anim == "sleep" else 0.0)
	if _drag_w > 0.0 and not _dead:
		_drag_wall_step(hips)
	elif not _dead and iw < 0.01:
		for it in 2:                                  # łapy i łeb przed ścianą (CLEARANCE_PLAN.md E2): zryw zapowiedzi przy ścianie — całe ciało w tył
			var shift := _wall_shift("body", hips)
			if absf(shift) < 0.05:
				break
			_shift_global(hips, _sk.global_transform.basis.inverse() * Vector3((shift + signf(shift) * 0.2) * PX, 0.0, 0.0))
	if _drag_w > 0.0 and not _dead:
		_drag_arms()                                  # po odsunięciu od ściany, także w skoku na stopień i w klipie: dłonie nie puszczają kostek
	if _dead and _spec.get("death_floor", false) and is_inside_tree():
		# martwy leży na otoczce skóry (bok w przewrocie, potem grzbiet z kolcami), zapadanie zwłok (`_sink_y`) liczy się od podparcia
		_tilt.position.y -= _sink_y
		_tilt.position.y += _floor_penetration(true, _dead_t < _death_dur()) + _sink_y
		var progress := clampf(_dead_t / _death_dur(), 0.0, 1.0)
		if progress > 0.55:
			_settle_limbs(progress, 0.62)
			_tilt.position.y += _hull_penetration()
	_squeeze_feedback()

## Pół wykroku pełzacza w m szkieletu (ENEMY_POLISH_PLAN.md E4): CRAWL_REACH najkrótszej kończyny (ręka albo noga). Kończyna w podporze
## cofa się liniowo o 2 × pół wykroku przez pół cyklu, więc droga ciała na cykl to 4 × pół wykroku (`pose`) — dłoń i stopa stoją na ziemi.
## Do 1.7.857 stałe 0,20 m po sinusoidzie przy cyklu `reference × cycle` (2,6–3,5 × dłuższym): kończyny sunęły z ok. 70% prędkości ciała.
const CRAWL_REACH := 0.48
const CRAWL_LIFT := 0.10                     ## m szkieletu: uniesienie kończyny w przenoszeniu
var _crawl_m := 0.0
func _crawl_step() -> float:
	if _crawl_m <= 0.0:
		var limb := INF
		for side in ["Right", "Left"]:
			limb = minf(limb, minf(float(_arm_len[side][0]) + float(_arm_len[side][1]), float(_leg_len[side][0]) + float(_leg_len[side][1])))
		_crawl_m = limb * CRAWL_REACH
	return _crawl_m

## Dłonie i stopy pełzacza są punktami podparcia, nie swobodnie obracanymi wahadłami (dwukościowe IK do gruntu). W chodzie: przenoszenie
## (pół cyklu) po łuku w przód z uniesieniem, podpora (drugie pół) liniowo w tył z prędkością ciała (`_crawl_step`).
## limbs: „arm” / „leg”; lift: podniesienie celu w jednostkach szkieletu (stopy na palcach w przysiadzie zapowiedzi).
func _crawler_support(anim: String, limbs: Array, lift: float) -> void:
	var locomotion := anim in ["walk", "run"]
	var step := _crawl_step() if locomotion else 0.0
	for side in ["Right", "Left"]:
		var phase := _phase + (0.0 if side == "Right" else PI)
		for limb in limbs:
			var endpoint: int = _b[side + ("Hand" if limb == "arm" else "Foot")]
			var rest := _sk.get_bone_global_rest(endpoint)
			var ph_limb := phase + (PI if limb == "leg" else 0.0)
			var target := rest.origin
			var key: String = side + ("Hand" if limb == "arm" else "")
			target.y += float((ground_profile.get(key, {}) as Dictionary).get("height", 0.0)) / _scale + lift
			if locomotion:
				var u := fposmod(ph_limb / TAU, 1.0)
				if u < 0.5:
					target += Vector3(-step * cos(u * TAU), CRAWL_LIFT * sin(u * TAU), 0.0)
				else:
					target.x += step * (1.0 - 4.0 * (u - 0.5))
			if _lj_w > 0.0 and not edge_feet():
				target += _jerk_off(side, limb)
			if edge_feet():
				target = _edge_step(key, target, rest.origin, fposmod(ph_limb / TAU, 1.0) if locomotion else -1.0, step)
				if _lj_w > 0.0:
					target += _jerk_off(side, limb)      # po podporze: miejsce stopy zostaje, łapa tylko się od niego odrywa i wraca
			var upper: int = _b[side + ("Arm" if limb == "arm" else "UpLeg")]
			var middle: int = _b[side + ("ForeArm" if limb == "arm" else "Leg")]
			var lengths: Array = _arm_len[side] if limb == "arm" else _leg_len[side]
			_two_bone(upper, middle, endpoint, lengths[0], lengths[1], target, Vector3(1.0, 0.2, 0.0))
			_set_global_basis(endpoint, rest.basis)

## Podparta kończyna Żercy (SPEC `edge_feet`, raport Zerca-AAA O4, O5): stoi w miejscu, dopóki jest w podporze. W kroku celuje od razu w grunt, na którym
## stanie (view3d.gd `_edge_foot` pyta o miejsce lądowania), więc po postawieniu nic jej już nie przesuwa. Gdy podparta stopa ma stać gdzie indziej (zatrzymanie, zwrot,
## ruszenie, lądowanie przy krawędzi), robi krótki krok poprawkowy, najwyżej jedna z pary naraz. `u` — część cyklu (< 0,5 krok, ≥ 0,5 podpora), −1 = postój.
func _edge_step(key: String, target: Vector3, rest: Vector3, u: float, step: float) -> Vector3:
	var xf := _sk.global_transform
	var spot: Dictionary = ground_profile.get(key, {})
	var at := xf * target                                        # cel z animacji, świat
	var w := Vector2(at.x, at.z)
	var shift := Vector2(float(spot.get("dx", 0.0)), 0.0)
	var goal := w + shift
	var height := float(spot.get("height", 0.0))
	var floor_h := global_position.y + height
	var st: Dictionary = _foot_hold.get(key, {})
	# chwyt, szarpnięcie i obrót z ofiarą: ciało ucieka stopie szybciej niż w marszu, więc resztę drogi robi krok, a nie skok w chwili postawienia
	var rush := _drag_to != 0.0 and (absf(_drag_dir) < 0.999 or _yank_t < YANK_END or not _drag_lock)
	# pierwszy raz, po przerwie (cios, skok, poza kadrem: tam kończyny nie liczy podpora) albo przeniesiony daleko: od razu na miejsce
	if st.is_empty() or int(st["n"]) < _edge_n - 1 or (st["at"] as Vector2).distance_to(goal) > (EDGE_LOST_DRAG if _drag_to != 0.0 else EDGE_LOST):
		st = {"at": goal, "h": floor_h, "hy": height, "off": shift, "t": 1.0, "rem": 0.5, "from": goal, "h0": floor_h, "lift": 0.0, "up": false}
		_foot_hold[key] = st
	elif int(st["n"]) != _edge_n:
		var back := _drag_to != 0.0 or _backing()
		var rem := (u if back else 0.5 - u) if u >= 0.0 and u < 0.5 else -1.0      # ile cyklu do postawienia
		var was_up: bool = st["up"]
		var max_off := _pose_dt * EDGE_FOOT_V
		var rush_px := EDGE_RUSH_V * maxf(_pose_dt, 1.0 / 60.0)      # ciało rusza się co krok fizyki: przy 144 kl./s limit na klatkę zostawiałby stopę w tyle
		st["up"] = rem >= 0.0 and not _airborne
		st["lift"] = 0.0
		if _airborne:
			st["off"] = (st["off"] as Vector2).move_toward(shift, max_off)
			st["at"] = w + (st["off"] as Vector2)
			st["h"] = global_position.y + move_toward(float(st["hy"]), height, max_off)      # na szczycie skoku grunt pojawia się pod stopami w jednej klatce
			st["t"] = 1.0
			st["rem"] = 0.5
		elif rem >= 0.0:
			if not was_up:
				st["rem"] = 0.5 if rem > 0.4 else rem
				st["off"] = (st["at"] as Vector2) - w                  # stopa dochodzi z miejsca, w którym stała (także gdy ruszył z postoju)
			var k := clampf(1.0 - rem / maxf(float(st["rem"]), 0.001), 0.0, 1.0)
			var off: Vector2 = st["off"]
			var from: Vector2 = st["at"]
			st["rem"] = rem
			st["off"] = off.move_toward(off.lerp(shift, k), (4.0 if rush else 2.0) * max_off)      # został za mały kawałek kroku: resztę zrobi krok poprawkowy
			st["at"] = w + (st["off"] as Vector2)
			if rush:                                                  # w obrocie i szarpnięciu cel kroku ucieka: stopa ma być wymachem, a nie smugą
				st["at"] = from.move_toward(st["at"], rush_px)
				st["off"] = (st["at"] as Vector2) - w
			st["h"] = lerpf(float(st["h"]), floor_h, k)
			st["t"] = 1.0
		else:
			var gap := (st["at"] as Vector2).distance_to(goal)
			var tol: float = EDGE_STEP_TOL[1 if u >= 0.0 else 0]
			if was_up and gap < (EDGE_RUSH_TOL if rush else maxf(tol, _edge_land(absf(xf.basis.x.x) * step))):
				st["at"] = goal                                      # właśnie postawiona
				st["h"] = floor_h
			elif float(st["t"]) >= 1.0 and gap > tol and (not _edge_busy(key) or rush and gap > EDGE_RUSH_FAR):
				st["t"] = 0.0
				st["from"] = st["at"]
				st["h0"] = st["h"]
			if float(st["t"]) < 1.0:
				st["t"] = minf(float(st["t"]) + _pose_dt / EDGE_STEP_T, 1.0)
				var s := smoothstep(0.0, 1.0, float(st["t"]))
				st["at"] = (st["at"] as Vector2).move_toward((st["from"] as Vector2).lerp(goal, s), rush_px)
				st["h"] = lerpf(float(st["h0"]), floor_h, s)
				st["lift"] = EDGE_STEP_LIFT * sin(PI * float(st["t"]))
			else:
				st["h"] = move_toward(float(st["h"]), floor_h, max_off)
			st["off"] = (st["at"] as Vector2) - w
	st["n"] = _edge_n
	st["hy"] = float(st["h"]) - global_position.y
	if u >= 0.0 and not _airborne:
		var sgn := -1.0 if _drag_to != 0.0 or _backing() else 1.0
		var left := (u if sgn < 0.0 else 0.5 - u) if u < 0.5 else 0.0
		_edge_ask[key] = [true, (xf * Vector3(rest.x + sgn * step * (1.0 + 4.0 * left), rest.y, rest.z)).x if u < 0.5 else w.x]
	else:
		_edge_ask[key] = [false, w.x - global_position.x]
	var d: Vector2 = (st["at"] as Vector2) - w
	return target + xf.basis.inverse() * Vector3(d.x, float(st["h"]) - floor_h + float(st["lift"]), d.y)

const EDGE_LOST := 1.6                     ## m: dalej od swojego miejsca stopa staje na nim od razu …
const EDGE_LOST_DRAG := 4.0                ## … z ofiarą dopiero tyle: w szarpnięciu i po zeskoku ze stopnia ciało odjeżdża jej o ponad 1,6 m i przeskakiwała o 11–19 px
const EDGE_RUSH_FAR := 0.55                ## m: … a dalej niż tyle od swojego miejsca nie czeka na drugą stopę
const EDGE_RUSH_V := 18.0                  ## m/s: najszybszy wymach stopy (3,7 px w klatce 60 kl./s) w obrocie i szarpnięciu z ofiarą
const EDGE_RUSH_TOL := 0.12                 ## m: w obrocie i szarpnięciu z ofiarą stopa ląduje od razu tylko tak blisko celu
## Zwykła droga stopy (m świata) w klatce, w której ląduje: ciało niesie ją o swoją drogę, a reszta łuku kroku (`_crawler_support`) dokłada swoje.
## Liczona z drogi ciała, więc pasuje do ciągnięcia i do pościgu przy każdej liczbie klatek. `reach` — pół wykroku w m świata.
func _edge_land(reach: float) -> float:
	if reach < 0.001:
		return 0.0
	return EDGE_LAND_K * (_edge_dx + reach * (1.0 - cos(minf(TAU * _edge_dx / (4.0 * reach), PI))))

## Druga kończyna z pary w kroku poprawkowym albo w kroku chodu: jedna zawsze stoi.
func _edge_busy(key: String) -> bool:
	var other := key.replace("Right", "Left") if key.begins_with("Right") else key.replace("Left", "Right")
	var st: Dictionary = _foot_hold.get(other, {})
	return not st.is_empty() and (float(st["t"]) < 1.0 or bool(st["up"]))

## Schowany po posiłku (`sp` 2): poza ciągnięcia od zera przy następnym ujawnieniu — ukrytego widok nie pozuje, więc stan by zamarzł.
func _drag_forget() -> void:
	_reach_was.clear()
	_drag_w = 0.0
	_drag_to = 0.0
	_drag_dir = 0.0
	_drag_lock = false
	_yank_t = INF
	_bend_w = 0.0
	_eat_w = 0.0
	_drag_feet = []
	_drag_wall = 0.0
	_drag_wall_t = 0.0
	_drag_wall_v = 0.0
	_drag_sq = 0.0
	_foot_hold.clear()
	_edge_ask.clear()

## Czas do posiłku w ciele (raport Zerca-AAA O8): Żerca co jakiś czas nachyla się nad ofiarą, na początku co ok. 4 s, pod koniec co sekundę, a w ostatnich
## `Motion.EAT_LAST` s, gdy już stoi, je. Wszystko z czasu, który i tak zna każdy peer (`taken_t`), więc wszędzie wygląda tak samo.
const DRAG_GRAB_T := 0.13                  ## s: łapy na kostki po wyłonieniu …
const DRAG_REACH_T := 0.40                 ## … i gdy był już na widoku (tyle też puszcza)
const DRAG_REACH_V := 18.6                 ## m/s: najszybciej sięga (3,8 px w klatce 60 kl./s): zamach z biegu i wyłonienie w pół ruchu dokładały się do sięgania
const DRAG_GLOW := 1.4                     ## × jasności ślepi, gdy ciągnie …
const DRAG_GLOW_BEND := 1.6                ## … i dodatkowo, gdy nachyla się nad ofiarą
const DRAG_LAMP := 0.35                    ## światło ślepi na nim i na ofierze (część światła zapowiedzi) …
const DRAG_LAMP_R := 2.6                   ## m: jego zasięg …
const DRAG_LAMP_AT := Vector3(0.25, -0.15, 0.3)      ## … i przesunięcie (m: przed pysk, w dół, ku kamerze)
const DRAG_LAMP_BEND := 0.45               ## … i więcej w nachyleniu
const DRAG_FOOT_R := 7.0                   ## px: promień, po którym stopy idą dookoła w obrocie pary
const VEIL_WAIT := 0.25                    ## s: u klienta wiadomość o ujawnieniu wyprzedza obraz ofiary; tyle czeka w mroku, żeby wyłonić się przy niej
const BEND_LEAN := 18.0                    ## °: tułów niżej nad ofiarą
const BEND_DROP := 0.07                    ## m szkieletu: biodra niżej
const BEND_HEAD := 24.0                    ## °: pysk ku ofierze
const EAT_HZ := 1.7                        ## szarpnięć pyskiem na s
const YANK_REACH := 12.0                   ## °: niski wypad na kostki
const YANK_DROP := 0.10                    ## m szkieletu
const YANK_LEAN := 34.0                    ## °: szarpnięcie — tułów w tył …
const YANK_BACK := 0.14                    ## … i biodra (m szkieletu)
const YANK_END := 0.75                     ## s
func _feast_step(left: float) -> void:
	var whole := float((EnemyDefs.DEFS[kind] as Dictionary)["devour"]["time"])
	var now := clampf(whole - left, 0.0, whole)
	_feast = now if _drag_w <= 0.0 or absf(now - _feast) > 0.5 else lerpf(_feast, now, 0.15)

func _feast_pose(delta: float, anim: String) -> void:
	var bend := 0.0
	var eat := false
	if _drag_lock and not _dead:
		_feast += delta
		var whole := float((EnemyDefs.DEFS[kind] as Dictionary)["devour"]["time"])
		var k := clampf(_feast / whole, 0.0, 1.0)
		var turn := fposmod(Motion.feast_turns(_feast, whole), 1.0)
		var part := minf(0.8 * lerpf(Motion.BEND_RATE.x, Motion.BEND_RATE.y, k), 0.6)
		if _feast > 1.6 and turn < part:
			bend = pow(sin(PI * turn / part), 2.0)
		eat = _feast > whole - Motion.EAT_LAST and anim == "idle"
	bend *= 1.0 - _air_w
	_eat_w = move_toward(_eat_w, 1.0 if eat else 0.0, delta / 0.45)
	_bend_w = move_toward(_bend_w, bend, delta * 6.0)

## Pysk nad ofiarą: w nachyleniu opuszczony ku niej, w jedzeniu szarpie na boki.
func _feast_head() -> void:
	var w := maxf(_bend_w, _eat_w) * _drag_w
	if w <= 0.001:
		return
	var bite := _feast * TAU * EAT_HZ
	_rot_world(_b["Head"], Vector3.BACK, -deg_to_rad(BEND_HEAD * w + 9.0 * sin(bite) * _eat_w * _drag_w))
	_rot_world(_b["Head"], Vector3.UP, deg_to_rad(13.0 * sin(bite * 0.5) * _eat_w * _drag_w))

## Szarpnięcie podpartej łapy po stronie trafienia (Skoczek, raport A4; SPEC `limb_jerk`): z przodu dłonie w tył i w górę, z tyłu stopy pod
## brzuch i w górę; mocniej łapa `_lj_side`, druga z JERK_OTHER. Przesunięcie celu IK w m szkieletu (ułamki zasięgu łapy), więc pazury
## odrywają się od gruntu, a nie wchodzą w niego (obrót ramienia przy dłoni wysuniętej przed bark przeprowadziłby ją przez podłogę).
const JERK_OTHER := 0.5
func _jerk_off(side: String, limb: String) -> Vector3:
	if (limb == "arm") != _lj_front:
		return Vector3.ZERO
	var lj: Dictionary = _spec["limb_jerk"]
	var lens: Array = _arm_len[side] if limb == "arm" else _leg_len[side]
	var w := _lj_w * (1.0 if (side == "Right") == (_lj_side > 0.0) else JERK_OTHER)
	return Vector3((-1.0 if limb == "arm" else 1.0) * float(lj["back"]), float(lj["lift"]), 0.0) * (float(lens[0]) + float(lens[1])) * w

## Waga chwytu stropu (SPEC `ceiling_grip`): pełna w zwisie, zero w obrocie po puszczeniu i po śmierci.
func _grip_weight() -> float:
	if _dead or not _spec.get("ceiling_grip", false):
		return 0.0
	return smoothstep(0.9, 1.0, _inv_w)

## Zwis Skoczka (etap 1): wagi poruszenia, puszczenia i połysku, przełożenia łap w poruszeniu (zdarzenie `grip` w miejscu odłożonej łapy)
## i krople z pyska spokojnie wiszącego (`drip`). Zdarzenia rozdziela view3d.gd `_enemy_fx` (dźwięk, pył, okruchy).
func _hang_step(delta: float, hang: bool) -> void:
	var on := hang and not _dead
	_stir_w = move_toward(_stir_w, 1.0 if on and (_stir_on or _letgo_on) else 0.0, delta / (0.15 if _stir_on else 0.3))
	_letgo_w = move_toward(_letgo_w, 1.0 if on and _letgo_on else 0.0, delta / 0.08)
	_shine_w = move_toward(_shine_w, _shine_target if on else 0.0, delta / (0.12 if _shine_target > _shine_w else 0.5))
	if not on or _inv_w < 0.9 or _sk == null or not is_inside_tree():
		_regrip_t = 0.0
		_regrip_n = -1
		return
	if _stir_on and not _letgo_on:
		_regrip_t += delta
		var n := int(_regrip_t / REGRIP_DT)
		if n != _regrip_n:
			if _regrip_n >= 0:
				var lim: Array = REGRIP_ORDER[_regrip_n % REGRIP_ORDER.size()]
				var bone: int = _b[String(lim[0]) + ("Hand" if String(lim[1]) == "arm" else "Foot")]
				var at := _sk.global_transform * _gp(bone).origin
				at.y = _pivot.global_position.y - GRIP_FX_DROP            # pył spod pazurów: z lica skały, nie z nadgarstka (kość ok. 0,35 m niżej)
				_push_fx({"ev": "grip", "at": Vector2(at.x / PX, -at.y / PX), "k": 1.0 if String(lim[1]) == "arm" else 0.7})
			_regrip_n = n
	else:
		_regrip_t = 0.0
		_regrip_n = -1
		if _drip_in == 0.0:
			_drip_in = randf_range(0.0, DRIP_EVERY.y)            # pierwsza kropla nie u wszystkich naraz po wczytaniu mapy
		_drip_in -= delta
		if _drip_in <= 0.0:
			_drip_in = randf_range(DRIP_EVERY.x, DRIP_EVERY.y)
			var m := mouth_world()
			_push_fx({"ev": "drip", "at": Vector2(m.x / PX, -m.y / PX)})

## Dłonie i stopy na spodzie stropu (A1): cel IK to miejsce łapy w pozie spoczynkowej — w zwisie leży na stropie (pivot o `hang_h`). W poruszeniu
## łapy na zmianę odrywają się i wracają (REGRIP_ORDER), po puszczeniu dłonie sięgają w dół (LETGO_REACH), a stopy trzymają do końca.
func _ceiling_grip(w: float) -> void:
	var lifting: Array = REGRIP_ORDER[_regrip_n % REGRIP_ORDER.size()] if _regrip_n >= 0 else []
	var u := fposmod(_regrip_t / REGRIP_DT, 1.0)
	var lift := REGRIP_LIFT * sin(PI * clampf(u / 0.6, 0.0, 1.0)) * _stir_w
	for side in ["Right", "Left"]:
		for limb in ["arm", "leg"]:
			var endpoint: int = _b[side + ("Hand" if limb == "arm" else "Foot")]
			var rest := _sk.get_bone_global_rest(endpoint)
			var target := rest.origin
			if not lifting.is_empty() and String(lifting[0]) == side and String(lifting[1]) == limb:
				target.y += lift
			if limb == "arm":
				target += LETGO_REACH * _letgo_w
			target = _gp(endpoint).origin.lerp(target, w)
			var upper: int = _b[side + ("Arm" if limb == "arm" else "UpLeg")]
			var middle: int = _b[side + ("ForeArm" if limb == "arm" else "Leg")]
			var lengths: Array = _arm_len[side] if limb == "arm" else _leg_len[side]
			_two_bone(upper, middle, endpoint, lengths[0], lengths[1], target, Vector3(1.0, 0.2, 0.0))
			if limb == "leg" or _letgo_w < 0.5:
				_set_global_basis(endpoint, rest.basis)

## Ciągnący idzie tyłem na stopień: plecy odsuwają się od ściany płynnie i jeszcze przed podparciem stóp (`back` w następnej klatce). Zwykła
## poprawka (`_wall_shift` naraz) przesuwała go tam i z powrotem o 3–9 px w jednej klatce.
func _drag_wall_step(hips: int) -> void:
	var need := _wall_shift("body", hips)
	_drag_wall_in = absf(need)
	var go := 0.0
	_drag_wall_t = 0.0 if absf(need) > 0.05 else _drag_wall_t + _pose_dt
	if _drag_wall_t == 0.0:
		go = clampf(need * DRAG_WALL_K, -DRAG_WALL_IN, DRAG_WALL_IN)
	elif _drag_wall_t > DRAG_WALL_HOLD:
		go = clampf(-_drag_wall * DRAG_WALL_K, -DRAG_WALL_OUT, DRAG_WALL_OUT)
	_drag_wall_v = move_toward(_drag_wall_v, go, DRAG_WALL_ACC * _pose_dt)
	_drag_wall += _drag_wall_v * _pose_dt

## Stopnie dodatkowego pochylenia, gdy kostki są niżej niż zwykle (ofiara jeszcze stopień niżej): bez niego łapy nie dosięgają.
func _drag_stoop() -> float:
	if _drag_feet.size() != 2:
		return 0.0
	var h := ((_drag_feet[0] as Vector3).y + (_drag_feet[1] as Vector3).y) * 0.5 - global_position.y
	return clampf((DRAG_HANDS_Y - h) * DRAG_STOOP, 0.0, DRAG_STOOP_MAX)

## Kostki dalej, niż sięgają ręce (skok na stopień, ofiara zostaje niżej): całe ciało zsuwa się ku nim o brakujący kawałek, a nogi dosięgają z IK.
func _drag_reach(hips: int) -> void:
	for it in 2:
		var need := Vector3.ZERO
		for side in ["Right", "Left"]:
			var lens: Array = _arm_len[side]
			var d := _drag_grip(side, _sk.get_bone_global_rest(_b[side + "Hand"]).origin) - _gp(_b[side + "Arm"]).origin
			var short := d.length() - (float(lens[0]) + float(lens[1])) * DRAG_REACH_K
			if short > need.length():
				need = d.normalized() * short
		if need == Vector3.ZERO:
			return
		_shift_global(hips, Vector3(need.x, need.y, 0.0).limit_length(DRAG_REACH_MAX / _scale) * _drag_w)

## Dłonie na kostkach ofiary w każdej pozie (chód, lot, klip): z miejsca, które dała animacja, ku chwytowi z wagą `_drag_w`.
func _drag_arms() -> void:
	for side in ["Right", "Left"]:
		var hand: int = _b[side + "Hand"]
		var at := _gp(hand).origin.lerp(_drag_grip(side, _sk.get_bone_global_rest(hand).origin), smoothstep(0.0, 1.0, _drag_w))      # łagodny start: z biegu dłoń i tak leci w przód
		if _drag_lock and _drag_w < 1.0:
			var world := _sk.global_transform * at
			if _reach_was.has(side): world = (_reach_was[side] as Vector3).move_toward(world, DRAG_REACH_V * _pose_dt)
			_reach_was[side] = world
			at = _sk.global_transform.affine_inverse() * world
		else:
			_reach_was.erase(side)
		var lens: Array = _arm_len[side]
		var free := _gp(hand).basis.orthonormalized()
		_two_bone(_b[side + "Arm"], _b[side + "ForeArm"], hand, lens[0], lens[1], at, Vector3(1.0, 0.2, 0.0))
		var hold := Basis(Vector3.BACK, -deg_to_rad(DRAG_PALM)) * _sk.get_bone_global_rest(hand).basis.orthonormalized()
		_set_global_basis(hand, free.slerp(hold, _drag_w))        # dłoń z góry na nodze, a nie za przedramieniem

## Chwyt ciągniętej ofiary (układ szkieletu): każda dłoń na kostce po swojej stronie — tam, gdzie kostki są w tej klatce
## (`_drag_feet`), z nadgarstkiem DRAG_WRIST od kostki. Do 1.7.1065 głębia dłoni zostawała jak w spoczynku i jedna wisiała ok. 0,9 m obok nogi.
## Bez modelu ofiary (testy bez widoku): DRAG_REACH_M przed osią Żercy, DRAG_HANDS_Y nad gruntem.
func _drag_grip(side: String, rest_hand: Vector3) -> Vector3:
	var to_sk := _sk.global_transform.affine_inverse()
	if _drag_feet.size() == 2:
		var other := _sk.get_bone_global_rest(_b[("Left" if side == "Right" else "Right") + "Hand"]).origin
		# strony w układzie Żercy, nie kamery: w połowie obrotu pary obie kostki są tak samo daleko od kamery
		var a: Vector3 = to_sk * (_drag_feet[0] as Vector3)
		var b: Vector3 = to_sk * (_drag_feet[1] as Vector3)
		var out := 1.0 if rest_hand.z > other.z else -1.0
		return (a if (a.z - b.z) * out > 0.0 else b) + Vector3(-DRAG_WRIST.x, DRAG_WRIST.y, DRAG_WRIST.z * out) / _scale
	var g := to_sk * Vector3(global_position.x + _drag_to * DRAG_REACH_M, global_position.y + DRAG_HANDS_Y, global_position.z)
	return Vector3(g.x, g.y, rest_hand.z)

## Parametry pozy bazowej dla animacji 2D (jak w wypieku `monster_tripo_bake.py`).
func _biped_params(anim: String) -> Dictionary:
	var prof: Dictionary = _spec.get("prof", {})
	var ph := _phase if (anim == "walk" or anim == "run" or anim == "charge") else (_life.breath_phase() if _life != null else _t * TAU / 2.4)
	var l0: float = prof.get("lean", 12.0)
	var lw: float = prof.get("lean_walk", 14.0)
	var hy: float = prof.get("hy", 0.62)
	var hz: float = prof.get("hz", 0.42)
	var sl: float = prof.get("sleep_lean", 27.0)
	var stride: float = prof.get("stride", 0.22)
	var p := {"lean": l0, "bob": 0.0, "drop": 0.0, "hk": 0.8, "head_roll": 0.0, "nod": 0.0,
		"pelvis_yaw": 0.0, "chest_yaw": 0.0, "shift": 0.0, "sway": 0.0, "roll": 0.0, "wristR": 0.0, "wristL": 0.0, "kpole": Vector3(1.0, 0.1, 0.0), "toe": 0.0,
		"toeR": 0.0, "toeL": 0.0, "elbowR": Vector3.ZERO, "elbowL": Vector3.ZERO,
		"fR": Vector3.ZERO, "fL": Vector3.ZERO,
		"hR": Vector3(_x0 + 0.05, hz, hy), "hL": Vector3(_x0 + 0.05, hz, -hy)}
	match anim:
		"idle":
			# oddech niesie klatka i barki (`_idle_post`); tułów kołysze się już tylko lekko, w fazie oddechu egzemplarza
			p["lean"] = l0 + 0.6 * sin(ph)
			p["bob"] = 0.006 * sin(ph)
			p["fR"] = Vector3(0.04, 0, 0)
			p["fL"] = Vector3(-0.04, 0, 0)
			var sw := 0.025 * sin(ph)
			p["hR"] = Vector3(_x0 + 0.05 + sw, hz, hy)
			p["hL"] = Vector3(_x0 + 0.05 - sw, hz, -hy)
		"walk", "run":
			var own := 1.0 - _ck                       # z klipem chodu kołysanie i tor stóp niesie klip (_apply_biped)
			p["lean"] = lw
			p["bob"] = 0.035 * cos(2.0 * ph) * own
			p["drop"] = 0.03
			p["fR"] = Vector3(-stride * cos(ph), 0.14 * maxf(0.0, sin(ph)), 0.0) * own
			p["fL"] = Vector3(-stride * cos(ph + PI), 0.14 * maxf(0.0, sin(ph + PI)), 0.0) * own
			var sw2 := 0.30 * sin(ph)
			var lift := 0.05 * absf(sw2)
			p["hR"] = Vector3(_x0 + 0.05 + sw2, hz + lift, hy)
			p["hL"] = Vector3(_x0 + 0.05 - sw2, hz + lift, -hy)
		"windup":
			p["lean"] = -10.0
			p["drop"] = 0.04
			p["fR"] = Vector3(0.12, 0, 0)
			p["fL"] = Vector3(-0.12, 0, 0)
			p["hR"] = Vector3(_x0 + 0.10, 1.70, 0.40)
			p["hL"] = Vector3(_x0 + 0.10, 1.70, -0.40)
			var wk := String(prof.get("windup", ""))
			if wk == "point":                          # Podsłuchacz: ręka wskazuje, głowa do tyłu (krzyk)
				p["lean"] = -6.0
				p["hR"] = Vector3(_x0 + 0.62, 1.15, 0.30)
				p["hL"] = Vector3(_x0 + 0.05, hz, -hy)
			elif wk == "reach":                        # Stalker: obie ręce wyciągnięte do przodu
				p["lean"] = 2.0
				p["hR"] = Vector3(_x0 + 0.85, 1.30, 0.22)
				p["hL"] = Vector3(_x0 + 0.85, 1.30, -0.22)
			elif wk == "claw":
				p["lean"] = 4.0
				p["hR"] = Vector3(_x0 - 0.18, 1.35, hy * 1.15)
				p["hL"] = Vector3(_x0 + 0.38, 1.10, -hy)
			elif wk == "cleave":
				p["lean"] = -8.0
				p["hR"] = Vector3(_x0 - 0.15, 1.85, hy * 0.8)
				p["hL"] = Vector3(_x0 + 0.18, 1.05, -hy)
			if _spec.has("clasp") and clips_on:
				# dłonie złożone (Kapłan): gesty prowadzą ręce kanałami ruchu z `gesture_in`, więc poza zapowiedzi zostawia je złożone —
				# z `point` w pierwszych klatkach zapowiedzi dłoń leciała ku wskazaniu (0,13 m modelu w klatce)
				var cl: Array = _spec["clasp"]
				p["hR"] = Vector3(_x0 + float(cl[0]), float(cl[1]), float(cl[2]))
				p["hL"] = Vector3(_x0 + float(cl[0]) - 0.02, float(cl[1]) - 0.02, -float(cl[2]))
		"stun":
			# oszołomiony: tułów zgarbiony, głowa zwisa i kołysze się, kolana ugięte, ręce bezwładne; ciało zatacza się na boki
			var dz := sin(_t * 3.4)
			p["lean"] = 20.0 + 6.0 * dz
			p["drop"] = 0.22
			p["bob"] = 0.03 * sin(_t * 6.8)
			p["hk"] = -0.25
			p["fR"] = Vector3(0.20 + 0.05 * dz, 0.0, 0.0)
			p["fL"] = Vector3(-0.24 - 0.05 * dz, 0.0, 0.0)
			# wysokość dłoni z anatomii (spoczynek − 0,14, nie niżej niż 0,56) u każdego z `stun`: stałe 0,36 (do 1.7.854 poza Wołkiem)
			# opuszczało pięść Rzeźnika tak nisko, że wiszący tasak wchodził 0,52 m w podłogę (ENEMY_POLISH_PLAN.md E1); w ogłuszeniu ostrze
			# kieruje ku ziemi `_aim_blade_dir` z `stun_dir` (raport Rzeznik-AAA A4; we śnie płasko `_lay_blade` z `sleep_dir`)
			var r_hand := _sk.get_bone_global_rest(_b["RightHand"]).origin
			var l_hand := _sk.get_bone_global_rest(_b["LeftHand"]).origin
			var reach := 0.20 if kind == "wolek" else 0.02
			p["hR"] = Vector3(_x0 + reach + 0.02 + 0.09 * dz, maxf(r_hand.y - 0.14, 0.56), hy * 1.15)
			p["hL"] = Vector3(_x0 + reach - 0.02 - 0.09 * dz, maxf(l_hand.y - 0.14, 0.56), -hy * 1.15)
			if _spec.get("crash", false):
				_crash_pose(p)
		"charge":
			# szarża: tułów mocno do przodu, ręce odrzucone do tyłu, głowa nisko, krok wydłużony
			p["lean"] = 28.0
			p["drop"] = 0.10
			p["bob"] = 0.04 * cos(2.0 * ph)
			p["hk"] = 0.3
			p["fR"] = Vector3(-stride * 1.5 * cos(ph), 0.17 * maxf(0.0, sin(ph)), 0.0)
			p["fL"] = Vector3(-stride * 1.5 * cos(ph + PI), 0.17 * maxf(0.0, sin(ph + PI)), 0.0)
			p["hR"] = Vector3(_x0 - 0.25, hz + 0.15, hy)
			p["hL"] = Vector3(_x0 - 0.25, hz + 0.15, -hy)
			if bool(_spec.get("body_motion", false)) or _spec.has("lunge_pose"):
				# Dłuższy krok z liniową fazą podparcia (bez poślizgu stopy przy dużych prędkościach szarży); pół wykroku z `_charge_step`
				# (to samo wyznacza tempo w `pose`, ta sama wartość dla obu nóg).
				var u_ph := fposmod(ph / TAU, 1.0)
				p["drop"] = 0.16
				var step := _charge_m
				if is_finite(_prey) and signf(_prey) == signf(_face):
					p["lean"] = 28.0 - RUSH_RISE * smoothstep(24.0, 10.0, absf(_prey))      # tuż przed graczem prostuje się: czaszka nie wchodzi w niego
				if step <= 0.0:
					step = minf(float(EnemyDefs.DEFS[kind].speed) * PX / (4.0 * _scale), (float(_leg_len["Right"][0]) + float(_leg_len["Right"][1])) * 0.9)
				var h := _sk.get_bone_global_rest(_b["Hips"]).origin.y
				for side in ["Right", "Left"]:
					var sg := 1.0 if side == "Right" else -1.0
					var foot := _sk.get_bone_global_rest(_b[side + "Foot"]).origin
					var hip := _sk.get_bone_global_rest(_b[side + "UpLeg"]).origin
					var k_ph := fposmod(u_ph + (0.0 if side == "Right" else 0.5), 1.0)
					var fx := 0.0
					var fy := 0.0
					if k_ph < 0.5:
						fx = -step * cos(k_ph * TAU)
						fy = 0.20 * sin(k_ph * TAU)
					else:
						fx = step * (1.0 - 4.0 * (k_ph - 0.5))
					p["fR" if side == "Right" else "fL"] = Vector3(hip.x - foot.x + fx, fy, 0.0)
					var hand := _sk.get_bone_global_rest(_b[side + "Hand"]).origin
					if kind == "wolek":
						# Wołek: niskie, zaciśnięte pięści odrzucone w tył — płynna kontynuacja klipu `charge` bez skręcania łokcia (WOLEK_PLAN.md W3).
						p["hR" if side == "Right" else "hL"] = Vector3(_x0 + (-0.18 + 0.12 * sin(ph) * sg) * h, (0.74 + 0.05 * cos(ph) * sg) * h, 0.68 * h * sg)
					elif kind == "rzeznik":
						# Rzeźnik (raport Rzeznik-AAA A1/L3): tasak niesiony wysoko na biodrze po skosie w tył (`charge_dir`, bez zwisu w grunt
						# ani łamania łokcia, poza fartuchem i brzuchem), lewa ręka w przód dla równowagi — płynna ciągłość z `charge_butcher`
						if side == "Right":
							p["hR"] = Vector3(_x0 + (-0.20 + 0.08 * sin(ph)) * h, (1.12 + 0.04 * cos(ph)) * h, 0.80 * h)
							p["elbowR"] = Vector3(-0.6, 0.15, 0.78)
						else:
							p["hL"] = Vector3(_x0 + (0.44 - 0.14 * sin(ph)) * h, (0.94 + 0.05 * cos(ph)) * h, -0.74 * h)
					elif _spec.has("lunge_pose"):
						# Ślepiec: pazury wysunięte przed siebie nisko, na zmianę z krokiem — rzuca się na dźwięk jak zwierzę (E4)
						p["hR" if side == "Right" else "hL"] = Vector3(_x0 + (0.62 + 0.10 * cos(ph) * sg) * h, (0.78 + 0.06 * sin(ph) * sg) * h, hy * 0.8 * sg)
					else:
						p["hR" if side == "Right" else "hL"] = hand + Vector3(0.16 + 0.12 * cos(ph) * sg, 0.20, 0.0)
			if _blind != null:
				_blind.run(p, ph, _charge_m if _charge_m > 0.0 else _charge_step("run"))
			if _spec.has("gallop") and _sp == 2:
				_gallop_params(p, ph)
		"skid":
			if _blind != null:
				_blind.skid(p)
				return p
			# hamowanie po szarży (Wołek, stan 5; raport Wolek-AAA L3): ciężar odrzucony w tył nad tylną, ugiętą nogą, przednia zaparta daleko
			# przed biodrami, ramiona rozrzucone nisko na boki dla równowagi. Stopy jadą z ciałem (poślizg) — bez fazy kroku; drżenie z wysiłku.
			var h := _sk.get_bone_global_rest(_b["Hips"]).origin.y
			var jit := 0.012 * sin(_t * 41.0)
			var is_blade := _spec.has("death_blade")
			p["lean"] = -12.0 + 3.0 * sin(_t * 23.0)
			p["drop"] = (0.13 if is_blade else 0.17) * h
			p["bob"] = jit * h
			p["hk"] = 0.6
			p["shift"] = (-0.06 if is_blade else -0.10) * h
			for side in ["Right", "Left"]:
				var sg := 1.0 if side == "Right" else -1.0
				var foot := _sk.get_bone_global_rest(_b[side + "Foot"]).origin
				var hip := _sk.get_bone_global_rest(_b[side + "UpLeg"]).origin
				var lead: bool = side == "Right"
				var lead_f := 0.46 if is_blade else 0.70
				p["fR" if lead else "fL"] = Vector3(hip.x - foot.x + (lead_f if lead else -0.22) * h, 0.0, 0.06 * sg)
				if is_blade:
					# Rzeźnik w poślizgu (raport Rzeznik-AAA A5): krótszy rozkrok pod krótkie nogi 0,39×H (zapiera się na butach, nie siada),
					# prawa ręka z tasakiem uniesiona na wysokości pasa w tył (`skid_dir` — czysty prześwit nad krawędzią gruntu w kamerze gry),
					# lewa ręka wysunięta w przód dla przeciwwagi
					if lead:
						p["hR"] = Vector3(_x0 + (-0.42 + 0.04 * jit) * h, (1.22 + jit) * h, 0.78 * h)
						p["elbowR"] = Vector3(-0.6, 0.15, 0.78)
					else:
						p["hL"] = Vector3(_x0 + 0.44 * h, (0.96 + jit) * h, -0.82 * h)
				else:
					p["hR" if lead else "hL"] = Vector3(_x0 + (0.45 + 0.06 * sg) * h, (0.55 + jit) * h, 1.05 * h * sg)
		"air":
			# skok / spadanie: tułów lekko do przodu, kolana podciągnięte przy wznoszeniu i sięgające w dół przy spadaniu, ręce unoszone
			var rise := clampf(-_air_vy / 275.0, 0.0, 1.0)
			var fl := clampf(_air_vy / 380.0, 0.0, 1.0)
			p["lean"] = 8.0 - 4.0 * fl
			p["drop"] = -0.03 * rise
			p["fR"] = Vector3(0.20 - 0.08 * fl, 0.30 * (1.0 - fl) + 0.05, 0.0)
			p["fL"] = Vector3(-0.10, 0.20 * (1.0 - fl) + 0.05, 0.0)
			p["hR"] = Vector3(_x0 + 0.34, hz + 0.28, hy)
			p["hL"] = Vector3(_x0 + 0.20, hz + 0.36, -hy)
		"sleep":
			p["lean"] = sl + 0.8 * sin(ph)
			p["drop"] = 0.06
			p["bob"] = 0.006 * sin(ph)
			p["hk"] = 0.3
			p["fR"] = Vector3(0.05, 0, 0)
			p["fL"] = Vector3(-0.05, 0, 0)
			p["hR"] = Vector3(_x0 + 0.26, 0.40, 0.50)
			p["hL"] = Vector3(_x0 + 0.26, 0.40, -0.50)
			if String(_spec.get("sleep_pose", "stand")) != "stand":
				_sleep_pose(p, String(_spec["sleep_pose"]), ph)
	if bool(_spec.get("body_motion", false)) and anim in ["idle", "walk", "run"]:
		# Postawa wynika z anatomii źródła; stała wysokość dłoni 0.42 m
		# ciągnęła długie ramiona do podłoża i pogłębiała garb Wołka.
		var moving := anim != "idle"
		var amplitude := 0.07 if moving else 0.015
		for side in ["Right", "Left"]:
			var sg := 1.0 if side == "Right" else -1.0
			var rest := _sk.get_bone_global_rest(_b[side + "Hand"]).origin
			p["hR" if side == "Right" else "hL"] = rest + Vector3(0.05 + amplitude * sin(ph) * sg, 0.015, 0.0)
		p["pelvis_yaw"] = 3.0 * sin(ph) if moving else 0.0
		p["chest_yaw"] = -5.0 * sin(ph) if moving else 0.0
		p["sway"] = 0.012 * sin(ph) if moving else 0.0
		if moving and _spec.get("stun", false): p["drop"] = 0.01
		if moving and String(_spec.get("gait", "")) == "heavy":
			_heavy_gait(p, ph)
		if _spec.has("clasp"):
			# chód procesyjny (przegląd Kapłana E7): dłonie złożone przed brzuchem, w marszu tylko lekko kołyszą się z krokiem;
			# do 1.7.890 zwykły ludzki marsz z opuszczonymi rękami
			var cl: Array = _spec["clasp"]
			var bob := (0.012 * sin(2.0 * ph)) if moving else 0.0
			var sway := (0.02 * sin(ph)) if moving else 0.0
			p["hR"] = Vector3(_x0 + float(cl[0]) + sway, float(cl[1]) + bob, float(cl[2]))
			p["hL"] = Vector3(_x0 + float(cl[0]) - 0.02 + sway, float(cl[1]) - 0.02 + bob, -float(cl[2]))
			p["chest_yaw"] = float(p["chest_yaw"]) * 0.4                 # barki nie kontrują kroku, jak przy opuszczonych rękach
		if _spec.has("watch_roll") and not moving:
			_watch_pose(p, ph)
	if (anim == "idle" or anim == "sleep") and _life != null:
		_idle_shift(p)
	if _morph_w > 0.001 and anim in ["idle", "walk", "run"]:
		_lope(p, anim != "idle", ph)
	return p

## Chód `lope` i postawa po przemianie (MIMIC_PLAN.md M7): tułów pochylony, biodra niżej, ręce nisko i szeroko przed udami — z wydłużonymi
## przedramionami (`_morph_bones`) dłonie wiszą przy kolanach i kołyszą się szerzej niż u człowieka.
func _lope(p: Dictionary, moving: bool, ph: float) -> void:
	var w := _morph_w
	p["lean"] = float(p["lean"]) + (10.0 if moving else 13.0) * w         # w biegu nie niżej: głowa ma zostać powyżej progu krytyka (72% wysokości)
	p["drop"] = float(p["drop"]) + (0.02 if moving else 0.05) * w
	p["hk"] = lerpf(float(p["hk"]), 1.25, w)                          # głowa wysunięta do przodu
	var sw := (0.12 * sin(ph)) if moving else 0.0
	for k in ["hR", "hL"]:
		var sg := 1.0 if k == "hR" else -1.0
		var h: Vector3 = p[k]
		p[k] = h.lerp(Vector3(h.x + 0.12 + sw * sg, 0.58 + 0.05 * absf(sw) * 8.0, 0.38 * sg), w)

## Poza snu według rodzaju (IDLE_PLAN.md I2, warstwa B; SPEC `sleep_pose`): śpiący jest niski — kuca albo klęczy — więc sylwetką
## różni się od czuwającego, a mieści się w hitboxie stojącego (D1: serwer nic nie zmienia). Ciało zostaje zwrócone tam, gdzie `_facing`.
## Miary z pozy spoczynkowej modelu (długości nóg, wysokość bioder), więc te same proporcje pasują do każdego rodzaju.
##   crouch — przysiad, przedramiona na kolanach, dłonie zwisają przed kolanami, kiwa się (Ślepiec, Rzeźnik);
##   knuckle — przysiad z pięściami na ziemi przed sobą (Wołek);
##   kneel — klęczy na obu kolanach, dłonie złożone przed piersią, głowa pochylona (Kapłan);
##   listen — przysiad jak `crouch`, ale tułów prostszy, a głowa uniesiona i przechylona ku barkowi: jedno ucho w górę, nasłuchuje przez sen
##            (Podsłuchacz, ENEMY_POLISH_PLAN.md E7; klucz pozy `head_roll`, przechył wolno pływa z kiwaniem).
## Mimik nie ma pozy snu: zamaskowany stoi jak żywy kolega (GDD §7.1, enemy_mimic.gd zamienia mu sen na czuwanie) — gracze nie siadają,
## więc siedzący „kolega” od razu by się zdradził.
func _sleep_pose(p: Dictionary, style: String, ph: float) -> void:
	var hips_rest := _sk.get_bone_global_rest(_b["Hips"]).origin
	var r_hip := _sk.get_bone_global_rest(_b["RightUpLeg"]).origin
	var r_foot := _sk.get_bone_global_rest(_b["RightFoot"]).origin
	var l_foot := _sk.get_bone_global_rest(_b["LeftFoot"]).origin
	var l1: float = _leg_len["Right"][0]
	var l2: float = _leg_len["Right"][1]
	var floor_y := _sleep_floor()
	var hy := float((_spec.get("prof", {}) as Dictionary).get("hy", 0.62))
	var rock := sin(_lt() * TAU / 3.6)                   # powolne kiwanie (inny okres niż oddech)
	var hip_h := 0.0                                     # docelowa wysokość stawu biodrowego nad podłogą
	var back := 0.0                                      # o tyle (ułamek uda) cała poza cofa się, żeby leżała na środku hitboxa
	match style:
		"crouch", "knuckle":
			hip_h = l2 * (1.0 if style == "crouch" else 0.9)
			p["lean"] = (48.0 if style == "crouch" else 52.0) + 2.5 * rock + 0.8 * sin(ph)
			p["hk"] = 0.05
			p["fR"] = Vector3(r_hip.x + 0.12 * l1 - r_foot.x, 0.0, 0.05 * l1)
			p["fL"] = Vector3(r_hip.x + 0.04 * l1 - l_foot.x, 0.0, -0.05 * l1)
			if style == "crouch":
				p["hR"] = Vector3(r_hip.x + 0.85 * l1, floor_y + 0.72 * l2, 0.16 * l1)
				p["hL"] = Vector3(r_hip.x + 0.80 * l1, floor_y + 0.67 * l2, -0.16 * l1)
				if _spec.has("death_blade"):
					# Rzeźnik z tasakiem w prawej dłoni (A6): odsuń lewą dłoń od rękojeści, by pazury w nią nie wchodziły
					p["hR"] = Vector3(r_hip.x + 0.88 * l1, floor_y + 0.72 * l2, 0.24 * l1)
					p["hL"] = Vector3(r_hip.x + 0.60 * l1, floor_y + 0.67 * l2, -0.44 * l1)
				back = 0.6
			else:
				# nadgarstek nad pięścią: pięść (dłoń zwisa z nadgarstka) opiera się o ziemię
				p["hR"] = Vector3(r_hip.x + 1.05 * l1, floor_y + 1.1 * l2, maxf(hy, 0.3 * l1))
				p["hL"] = Vector3(r_hip.x + 0.95 * l1, floor_y + 1.1 * l2, -maxf(hy, 0.3 * l1))
				back = 0.8
		"listen":
			hip_h = l2 * 0.85
			p["lean"] = 40.0 + 1.5 * rock + 0.8 * sin(ph)
			p["hk"] = 0.45                                       # głowa nad kolanami, twarz przed siebie
			p["head_roll"] = 17.0 + 3.0 * rock                   # ucho dalej od kamery staje nad głową
			p["fR"] = Vector3(r_hip.x + 0.12 * l1 - r_foot.x, 0.0, 0.05 * l1)
			p["fL"] = Vector3(r_hip.x + 0.04 * l1 - l_foot.x, 0.0, -0.05 * l1)
			p["hR"] = Vector3(r_hip.x + 0.80 * l1, floor_y + 0.80 * l2, 0.16 * l1)
			p["hL"] = Vector3(r_hip.x + 0.74 * l1, floor_y + 0.76 * l2, -0.16 * l1)
			back = 0.5
		"kneel":
			# klęczy na obu kolanach (uda pionowo, golenie płasko do tyłu): zwarta sylwetka mieści się w wąskim hitboxie Kapłana
			hip_h = l1 * 0.97 + 0.13 * l2
			p["lean"] = 10.0 + 0.8 * sin(ph)
			p["hk"] = -0.6
			p["kpole"] = Vector3(1.0, -0.3, 0.0)
			p["fR"] = Vector3(r_hip.x - 0.92 * l2 - r_foot.x, 0.10 * l2, 0.04 * l1)
			p["fL"] = Vector3(r_hip.x - 0.92 * l2 - l_foot.x, 0.10 * l2, -0.04 * l1)
			p["toe"] = deg_to_rad(60.0)
			var chest := floor_y + hip_h + 0.42 * (hips_rest.y - floor_y)
			p["hR"] = Vector3(r_hip.x + 0.30 * l1, chest, 0.05 * l1)
			p["hL"] = Vector3(r_hip.x + 0.28 * l1, chest - 0.02 * l1, -0.05 * l1)
			back = -0.2                                      # golenie leżą w tył (u Kapłana z Meshy 0,38 m), więc cała poza idzie w przód
	var dx := Vector3(-back * l1, 0.0, 0.0)
	p["shift"] = float(p["shift"]) + dx.x
	for key in ["fR", "fL", "hR", "hL"]:
		p[key] = (p[key] as Vector3) + dx
	p["drop"] = r_hip.y - floor_y - hip_h
	p["bob"] = 0.004 * sin(ph)

## Wstawanie z pozy snu `kneel` (przegląd ruchu E3): `stand` — poza, do której wstaje (bieżąca animacja). Fazy wg ułamka `wake.dur`:
##   0–0,25   oczy (`_eye_open`) i głowa: głowa unosi się, plecy prostują;
##   0,18–0,55 przyklęk: prawe kolano w górę, stopa łukiem przed siebie i staje płasko, ciężar na lewym kolanie, prawa dłoń na kolanie;
##   0,42–1   odepchnięcie: tułów nad przednią stopą, biodra w górę (najszybciej w połowie), lewa noga krokiem z klęczek do postawy.
## Prawa stopa stoi od przyklęku do końca (kotwica E1); dosunięcie do postawy robi po pobudce zwykły krok `_begin_step`.
func _wake_pose(stand: Dictionary) -> Dictionary:
	var u := clampf(_wake_t / float(_spec["wake"]["dur"]), 0.0, 1.0)
	if String(_spec["sleep_pose"]) == "listen":
		return _wake_squat(stand, u)
	var l1: float = _leg_len["Right"][0]
	var l2: float = _leg_len["Right"][1]
	var r_hip := _sk.get_bone_global_rest(_b["RightUpLeg"]).origin
	var r_foot := _sk.get_bone_global_rest(_b["RightFoot"]).origin
	var l_foot := _sk.get_bone_global_rest(_b["LeftFoot"]).origin
	var floor_y := _sleep_floor()
	var k0 := stand.duplicate()
	_sleep_pose(k0, String(_spec.get("sleep_pose", "kneel")), _life.breath_phase() if _life != null else 0.0)
	k0["toeR"] = 0.0
	k0["toeL"] = 0.0
	var k1 := k0.duplicate()
	k1["hk"] = -0.1
	k1["lean"] = 5.0
	var sh := 0.05 * l1                                   # biodra cofają się nad lewe kolano
	var k2 := k1.duplicate()
	k2["shift"] = float(stand["shift"]) + sh
	k2["drop"] = r_hip.y - floor_y - (l1 + 0.10 * l2)
	k2["lean"] = 16.0
	k2["hk"] = 0.2
	k2["bob"] = 0.0
	k2["toe"] = 0.0
	k2["toeL"] = deg_to_rad(60.0)                         # lewa noga dalej klęczy na palcach
	k2["kpole"] = Vector3(1.0, 0.0, 0.0)
	k2["fR"] = Vector3(r_hip.x + sh + 0.35 * l1 - r_foot.x, 0.0, 0.06 * l1)
	k2["fL"] = Vector3(r_hip.x + sh - 0.92 * l2 - l_foot.x, 0.10 * l2, -0.04 * l1)
	k2["hR"] = Vector3(r_hip.x + sh + 0.55 * l1, floor_y + 0.85 * l2, r_hip.z + 0.02)
	k2["hL"] = (k0["hL"] as Vector3).lerp(stand["hL"], 0.6)
	var a := smoothstep(0.0, 0.25, u)
	var b := smoothstep(0.18, 0.55, u)
	var c := smoothstep(0.42, 1.0, u)
	var p := _blend_from(k0, k1, a)
	if b > 0.0:
		p = _blend_from(p, k2, b)
		p["fR"] = (p["fR"] as Vector3) + Vector3(0.0, 0.30 * l2 * sin(PI * b), 0.0)      # kolano w górę, stopa łukiem nad ziemią
	if c > 0.0:
		var q := _blend_from(p, stand, c)
		q["fR"] = p["fR"]                                 # podpora; przyklęk (`b`) kończy się dopiero w 0,55, więc od razu `k2` przestawiało stopę i dłoń o 29 cm w klatce
		var s := smoothstep(0.15, 0.75, c)
		q["fL"] = (p["fL"] as Vector3).lerp(stand["fL"], s) + Vector3(0.0, 0.18 * l2 * sin(PI * s), 0.0)
		q["toeL"] = lerpf(float(p["toeL"]), 0.0, smoothstep(0.1, 0.6, c))
		q["drop"] = lerpf(float(p["drop"]), float(stand["drop"]), c)
		q["lean"] = float(q["lean"]) + 12.0 * sin(PI * minf(c / 0.7, 1.0))     # tułów nad przednią stopę, potem wyprost
		q["shift"] = float(q["shift"]) + 0.12 * l1 * sin(PI * c)
		q["hR"] = (p["hR"] as Vector3).lerp(stand["hR"], smoothstep(0.35, 1.0, c))      # dłoń odpycha się od kolana
		p = q
	return p

## Wstawanie z przysiadu `listen` (Podsłuchacz, raport Podsluchacz-AAA). Do `u` 0,3 głowa podrywa się i prostuje, ciało jeszcze siedzi; potem
## biodra w górę, tułów na końcu. Stopy trzymają kotwice z przysiadu i dochodzą do postawy zwykłym krokiem (`_begin_step`).
func _wake_squat(stand: Dictionary, u: float) -> Dictionary:
	var k0 := stand.duplicate()
	_sleep_pose(k0, "listen", _life.breath_phase() if _life != null else 0.0)
	var up := k0.duplicate()
	up["hk"] = 1.0
	up["head_roll"] = 0.0
	up["lean"] = 30.0
	var p := _blend_from(k0, up, smoothstep(0.0, 0.3, u))
	var rise := smoothstep(0.2, 0.95, u)
	var q := _blend_from(p, stand, rise)
	q["lean"] = lerpf(float(p["lean"]), float(stand["lean"]), smoothstep(0.4, 1.0, u))
	return q

## Podłoga pod wrogiem w przestrzeni szkieletu (węzeł wroga stoi na podłodze); poza snu liczy od niej wysokość bioder i dłoni.
func _sleep_floor() -> float:
	return (_sk.global_transform.affine_inverse() * global_position).y

## Przenoszenie ciężaru w spoczynku (IDLE_PLAN.md A3): biodra nad nogą podporową, druga noga odciążona (lekko z przodu, kolano ugięte —
## biodro po tej stronie opada), barki przechylają się ku podporze. `IdleLife.shift`: + = ciężar na prawej nodze.
func _idle_shift(p: Dictionary) -> void:
	var s: float = _life.shift
	if _w.get("sleep", 0.0) > 0.5 and String(_spec.get("sleep_pose", "stand")) != "stand":
		s *= 0.25                                     # kucający / klęczący / siedzący tylko lekko przenosi ciężar
	var a := absf(s)
	p["sway"] = float(p["sway"]) + 0.035 * s
	p["drop"] = float(p["drop"]) + 0.012 * a
	p["roll"] = float(p["roll"]) + 3.0 * s
	var free_key := "fL" if s > 0.0 else "fR"
	p[free_key] = (p[free_key] as Vector3) + Vector3(0.035 * a, 0.0, 0.0)

## Oddech klatki i barków oraz tiki (IDLE_PLAN.md A2, A4) nakładane po IK na gotową pozę spoczynku z wagą `w` (0 w ruchu, ciosie, locie).
## Wszystko poniżej linii barków: tik nie może wyglądać jak zapowiedź ciosu (oczy, uniesione ręce). Ręce idą za klatką, bo są jej dziećmi.
func _idle_post(w: float) -> void:
	if _life == null or w < 0.01:
		return
	var b: float = _life.breath()
	var chest := 1.8
	var deep := 1.0
	if low_hp > 0.0:
		var br: Array = (_spec.get("wounds", {}) as Dictionary).get("breath", [0.0, 0.0])
		deep = 1.0 + float(br[0]) * low_hp             # rany (V1): ciężki, głęboki oddech przy niskim zdrowiu
		chest *= deep
	if _spec.get("eye_shine", false):
		# przebrany Mimik nie oddycha, chyba że trzyma go snop latarki — wtedy klatka unosi się głęboko („przyłapany”, MIMIC_PLAN.md M1)
		var bk := lerpf(1.0, 2.2 * _lit_w, _disguise_w)
		b = 0.5 + (b - 0.5) * bk
	var tk: float = _life.tic_k * w
	var tic: String = _life.tic
	var sg: float = _life.tic_sign
	if tic == "heave":
		chest += 4.5 * tk
		b = maxf(b, tk)
	# klatka unosi się przy wdechu (obrót w tył), barki idą w górę
	if _b.has("Spine2"):
		_rot_world(_b["Spine2"], Vector3.BACK, deg_to_rad(chest) * (b - 0.5) * w)
	for side in ["Right", "Left"]:
		if _b.has(side + "Shoulder"):
			var ss := 1.0 if side == "Right" else -1.0
			_rot_world(_b[side + "Shoulder"], Vector3.RIGHT, -ss * deg_to_rad(2.2 * deep + (3.0 * tk if tic == "heave" else 0.0)) * b * w)
	if tk < 0.002:
		return
	var head: int = _b["Head"]
	match tic:
		"jerk":                                       # szarpnięcie: głowa w bok i w dół, szybko
			_rot_world(head, Vector3.UP, deg_to_rad(16.0) * sg * tk)
			_rot_world(head, Vector3.BACK, deg_to_rad(-9.0) * tk)
		"shudder":                                    # dreszcz tułowia i głowy
			var o: float = _life.tic_osc()
			if _b.has("Spine1"):
				_rot_world(_b["Spine1"], Vector3.BACK, deg_to_rad(1.8) * o * tk)
			_rot_world(head, Vector3.UP, deg_to_rad(4.0) * o * tk)
		"twitch":                                     # drgnięcie dłoni po jednej stronie
			var hand: int = _b["RightHand" if sg > 0.0 else "LeftHand"]
			_rot_world(hand, Vector3.BACK, deg_to_rad(28.0) * tk)
		"look":                                       # powolny obrót głowy (przód modelu +X, kamera +Z)
			_rot_world(head, Vector3.UP, deg_to_rad(30.0) * sg * tk)
		"heave":
			_rot_world(head, Vector3.BACK, deg_to_rad(4.0) * tk)
		"nod":                                        # głowa opada w drzemce, potem się podrywa
			_rot_world(head, Vector3.BACK, deg_to_rad(-14.0) * tk)
		"tilt":                                       # przechył głowy ku barkowi — przygląda się celowi (E5)
			_rot_world(head, Vector3.RIGHT, deg_to_rad(13.0) * sg * tk)

## Przejęcie przebrania (raport Mimik-AAA etap 2). Udawany gracz (mimic_decoy.gd) i wstające ciało (corpse3d.gd) to osobne modele tego samego
## stroju: w klatce, w której znikają, ten dostaje ich pozę co do kości, wygląd materiałów i oporządzenie, a potem w ADOPT_S przechodzi
## w swoją pozę. Bez tego żołnierz z latarnią i strzelbą zmieniał się w jednej klatce w golasa z PPSz w innej pozie.
const ADOPT_S := 0.35
const OWN_UNIFORMS := ["mod", "sil", "flare", "decay", "amount", "pin_at", "pin_down", "pin_out", "pin_n", "pin_lift", "pin_bag", "pin_bag_on"]      ## uniformy, które prowadzi wróg, nie strój
var _dressed := false                        ## strój i sprzęt po udawanym graczu albo ciele: bez broni z SPEC `carry`
var _worn: Array = []                        ## [węzeł, kość, przekształcenie względem kości, czy spada z plecakiem]
var _adopt_t := INF
var _adopt_pose: Array = []                  ## kość → [obrót, miejsce, skala] przejętej pozy
var _adopt_roots := {}                       ## kość bez rodzica → przekształcenie względem tego węzła
var _mod_k := Vector4.ONE                    ## wyblakły strój ciała zostaje wyblakły po wstaniu
var _neck_mats: Array[ShaderMaterial] = []   ## materiały z poprawką szyi (char3d.gd `_sync_skin_space`)

## Udawany gracz `c3` (Char3D) z `rig` widoku: poza, wygląd, sprzęt. Broń z dłoni od razu spada.
func take_over(c3: Node2D, side: float) -> void:
	_morph_reset(false)                          # przebrany ran nie ma, więc te, które już są, dostał po demaskacji
	_start_as(side)
	take_look(c3._char_node)
	adopt(c3._sk)
	take_gear(c3)

func _start_as(side: float) -> void:
	_dressed = true
	_t = maxf(_t, 1.0)                           # model liczy pozę od tej klatki, a „pierwsza klatka” staje od razu w docelowym zwrocie
	_face = side
	_face_head = side
	_face_chest = side
	_last_flip = side < 0.0
	_cam_c = side
	rotation.y = -PI * 0.5 + PI * 0.5 * side - atan(_lane_b)      # przed `adopt`: korzeń szkieletu liczy się względem tego węzła, a po dawnym zwrocie stał tyłem
	_foot_locks.clear()
	_steps.clear()
	if _carry_gun != null:
		_carry_gun.queue_free()
		_carry_gun = null

func take_gear(c3: Node2D) -> void:
	var belt: bool = c3._back_acc == 3           # latarnia wisi na pasie biodrowym, nie na plecaku
	for it: Array in [["_tool", "Spine2", true], ["_stowed", "Spine2", true], ["_acc_back_node", "Hips" if belt else "Spine2", not belt],
			["_holster", "RightUpLeg", false], ["_sidearm", "RightUpLeg", false], ["_acc_head_node", "Head", false]]:
		var n: Node3D = c3.get(it[0])
		if n == null or not is_instance_valid(n) or not n.visible:
			continue
		c3.set(it[0], null)
		n.reparent(self, true)
		_own_layers(n, _mesh.layers)
		var at := _sk.global_transform * _gp(_b[it[1]])
		_worn.append([n, _b[it[1]], at.affine_inverse() * n.global_transform, it[2]])
	var gun: Node3D = c3._gun
	if gun != null and is_instance_valid(gun) and gun.visible and get_parent() != null:
		c3.set("_gun", null)
		gun.reparent(get_parent(), true)
		_own_layers(gun, _mesh.layers & ~EYE_LIT_LAYER)
		_carry_gun = gun
		_drop_carry()

func _own_layers(n: Node, layers: int) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false) + ([n] if n is MeshInstance3D else []):
		(mi as MeshInstance3D).layers = layers

## Wygląd materiałów i widoczność siatek z drugiego egzemplarza tego samego modelu.
func take_look(model: Node) -> void:
	_neck_mats.clear()
	_mod_k = Vector4.ONE
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var from := model.find_child(String(mi.name), true, false) as MeshInstance3D
		if from == null or mi.mesh == null or from.mesh == null:
			continue
		mi.visible = from.visible
		for i in mini(mi.mesh.get_surface_count(), from.mesh.get_surface_count()):
			var a := from.get_active_material(i) as ShaderMaterial
			var b := mi.get_active_material(i) as ShaderMaterial
			if a == null or b == null or not b in _mats:
				continue
			for u in b.shader.get_shader_uniform_list():
				var v: Variant = a.get_shader_parameter(u["name"])
				if v != null and not String(u["name"]) in OWN_UNIFORMS:
					b.set_shader_parameter(u["name"], v)
			var faded: Variant = a.get_shader_parameter("mod")
			if faded is Vector4:
				_mod_k = faded
			var fix: Variant = a.get_shader_parameter("neck_fix")
			if fix is Vector4 and fix != Vector4.ZERO:
				_neck_mats.append(b)

## `bare`: ta sama poza bez zmian przemiany (`_morph_bones` dołoży je sam). Poza `sk` co do kości, od razu na szkielecie (potrzebuje jej sprzęt i śmierć w tej samej klatce) i jako początek przejścia.
func adopt(sk: Skeleton3D, bare := []) -> void:
	_adopt_t = 0.0
	_adopt_pose.clear()
	_adopt_roots.clear()
	for i in _sk.get_bone_count():
		var j := sk.find_bone(_sk.get_bone_name(i))
		if j < 0:
			_adopt_pose.append([_sk.get_bone_pose_rotation(i), _sk.get_bone_pose_position(i), Vector3.ONE])
			continue
		var a: Array = bare[j] if j < bare.size() else [sk.get_bone_pose_rotation(j), sk.get_bone_pose_position(j), sk.get_bone_pose_scale(j)]
		_adopt_pose.append(a)
		if _sk.get_bone_parent(i) < 0:
			_adopt_roots[i] = global_transform.affine_inverse() * sk.global_transform * Transform3D(Basis(a[0] as Quaternion), a[1])
	_adopt_mix(1.0)
	_sk.force_update_all_bone_transforms()

func _adopt_step() -> void:
	if _adopt_pose.is_empty():
		return
	_adopt_mix(1.0 - smoothstep(0.0, ADOPT_S, _adopt_t))
	_adopt_t += _pose_dt

func _adopt_mix(w: float) -> void:
	var to_sk := _sk.global_transform.affine_inverse() * global_transform
	for i in _adopt_pose.size():
		var a: Array = _adopt_pose[i]
		if a[2] != Vector3.ONE:
			_sk.set_bone_pose_scale(i, a[2])           # warkocz ma skalę ustawioną przez Char3D na stałe
		if w <= 0.0:
			continue
		var r: Quaternion = a[0]
		var p: Vector3 = a[1]
		if _adopt_roots.has(i):
			var x: Transform3D = to_sk * (_adopt_roots[i] as Transform3D)
			r = x.basis.get_rotation_quaternion()
			p = x.origin
		_sk.set_bone_pose_rotation(i, _sk.get_bone_pose_rotation(i).slerp(r, w))
		_sk.set_bone_pose_position(i, _sk.get_bone_pose_position(i).lerp(p, w))

## Oporządzenie przy kościach po gotowej pozie (także na zwłokach) i szyja munduru (jak char3d.gd `_sync_skin_space`).
func _place_worn() -> void:
	for w in _worn:
		if is_instance_valid(w[0]):
			(w[0] as Node3D).global_transform = _sk.global_transform * _gp(w[1]) * (w[2] as Transform3D)
	if _neck_mats.is_empty():
		return
	var head := Projection(_sk.get_bone_global_rest(_b["Head"]) * _gp(_b["Head"]).affine_inverse())
	var neck := Projection(_sk.get_bone_global_rest(_b["Neck"]) * _gp(_b["Neck"]).affine_inverse())
	for m in _neck_mats:
		m.set_shader_parameter(&"head_rest", head)
		m.set_shader_parameter(&"neck_rest", neck)

## Ciało, które właśnie wstało (corpse3d.gd): ten sam strój, poza i sprzęt.
func take_corpse(c: Node3D, side: float) -> void:
	_start_as(side)
	take_look(c._model)
	adopt(c._sk, c.bare)
	if _pins != null and c._pins != null:       # trafiony, gdy wstawał: te same rany
		_pins.take(c._pins)
		_late_due = {}                         # dawne trafienie dostało już ciało, które wstawało
		_wound_due = c._wound_due
		if c._hit_seen >= 0:
			_hit_seen = c._hit_seen
	for w in c._worn:
		if is_instance_valid(w[0]):
			(w[0] as Node3D).reparent(self, true)
			_worn.append(w)
	c._worn = []

## Broń przebranego Mimika (SPEC `carry`, MIMIC_PLAN.md M1): model broni gracza, widoczny od pierwszej pozy.
func _build_carry() -> void:
	if not _spec.has("carry") or _sk == null or _carry_gun != null:
		return
	var gk := String(_spec["carry"])
	_carry_gun = GunModel.build(gk, [], Char3D.gun_info(gk)["muzzle"])
	_carry_gun.visible = false                     # do pierwszej pozy (`_place_carry`)
	_model.add_child(_carry_gun)
	for mi in _carry_gun.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = _mesh.layers   # warstwa jak ciało (view3d `_set_layer` przy budowie; przy restarcie broń powstaje na nowo)

## Środek dłoni w przestrzeni szkieletu: od nadgarstka dalej w kierunku przedramię → dłoń.
func _palm(side: String, along := PALM) -> Vector3:
	var h := _gp(_b[side + "Hand"]).origin
	var f := _gp(_b[side + "ForeArm"]).origin
	return h + (h - f).normalized() * along

## Środek zwiniętej dłoni (przestrzeń szkieletu): pomiędzy nadgarstkiem a zgiętymi środkowymi stawami palców — głaz leży w garści, nie na grzbiecie dłoni.
func _palm_cup(side: String) -> Vector3:
	var h := _gp(_b[side + "Hand"]).origin
	var side_sign := 1.0 if side == "Left" else -1.0
	var tips := Vector3.ZERO
	var count := 0
	for c in _claws:
		if float(c[4]) == side_sign and int(c[3]) == 2:
			tips += _gp(int(c[0])).origin
			count += 1
	if count == 0:
		return _palm(side, 0.20)
	return h.lerp(tips / float(count), 0.70)

## Pozycja środka dłoni w przestrzeni świata (widok 3D: prowadzenie skrzyni w zapowiedzi rzutu Wołka, WOLEK_PLAN.md W5).
func palm_world(side: String) -> Vector3:
	if _sk == null or not _b.has(side + "Hand"):
		return global_position
	return _sk.global_transform * _palm(side, 0.18 if kind == "wolek" else PALM)

## Tymczasowy głaz w prawej dłoni Wołka podczas zapowiedzi rzutu głazem (WOLEK_PLAN.md W5): ten sam model `rock_b.glb` co
## pocisk w `view3d.gd:_sync_boulders()`, chowany natychmiast w klatce wyrzutu, anulowania albo śmierci (bez duplikatu).
func _place_throw_rock() -> void:
	if kind != "wolek":
		return
	var show := not _dead and _sp == 3 and _throw_boulder and _clip != "attack" and _motion_weight > 0.05
	if not show:
		if _throw_rock != null:
			_throw_rock.visible = false
		return
	if _throw_rock == null:
		const ROCK_PATH := "res://art/items3d/rock_b.glb"
		if not _scene_cache.has(ROCK_PATH) and ResourceLoader.exists(ROCK_PATH):
			_scene_cache[ROCK_PATH] = load(ROCK_PATH) as PackedScene
		var rock_ps: PackedScene = _scene_cache.get(ROCK_PATH, null)
		_throw_rock = Node3D.new()
		_throw_rock.name = "ThrowRock"
		if rock_ps != null:
			var mdl := rock_ps.instantiate() as Node3D
			var big := 0.001
			for mi in mdl.find_children("*", "MeshInstance3D", true, false):
				var m3 := mi as MeshInstance3D
				if m3.mesh != null:
					big = maxf(big, m3.mesh.get_aabb().size.length())
				m3.layers = _mesh.layers
			_throw_rock_scale = 16.0 * PX / big
			mdl.scale = Vector3.ONE * _throw_rock_scale
			_throw_rock.add_child(mdl)
		else:
			var mi := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 7.0 * PX
			sph.height = 14.0 * PX
			mi.mesh = sph
			var sm := StandardMaterial3D.new()
			sm.albedo_color = Color(0.45, 0.42, 0.38)
			mi.material_override = sm
			mi.layers = _mesh.layers
			_throw_rock.add_child(mi)
		add_child(_throw_rock)
	var prog := _motion_time / maxf(Motion.contact("throw_boulder"), 0.001)
	var grow := smoothstep(0.10, 0.35, prog)
	_throw_rock.visible = grow > 0.01
	if _throw_rock.visible:
		var g := _sk.global_transform
		var pr := g * _palm_cup("Right")
		_throw_rock.global_position = pr
		_throw_rock.scale = Vector3.ONE * maxf(grow, 0.01)

## Broń w dłoniach przebranego (po IK rąk): chwyt w prawej dłoni, lufa ku lewej. Po demaskacji wypada z rąk (`_drop_carry`).
func _place_carry() -> void:
	if _unarmed or _dressed:
		if _carry_gun != null:
			_carry_gun.visible = false
		return
	if _carry_gun == null:
		if _spec.has("carry") and not _dead and _disguise_w >= 0.5:
			_build_carry()                             # restart misji: Mimik znów udaje, a poprzednia broń leży (albo już znikła)
		if _carry_gun == null:
			return
	if _dead or _disguise_w < 0.5:
		if _carry_gun.visible and not _dead and is_inside_tree():
			_drop_carry()
		elif _carry_gun != null:
			_carry_gun.visible = false
		return
	var gx := _sk.global_transform
	var pr := gx * _palm("Right")
	var pl := gx * _palm("Left")
	var x := pl - pr
	if x.length() < 0.01:
		return
	x = x.normalized()
	var up := Vector3.UP - x * x.dot(Vector3.UP)
	if up.length() < 0.01:
		up = Vector3.BACK
	up = up.normalized()
	var info: Dictionary = Char3D.gun_info(String(_spec["carry"]))
	var rear: Vector3 = info["rear"]
	# linia chwyt → łoże (nie oś lufy: w modelach z Meshy łoże leży wyżej niż chwyt) od prawej dłoni ku lewej
	var hold := (info["fore"] as Vector3) - rear
	var tilt := Basis(Vector3.BACK, -atan2(hold.y, hold.x))
	var b := (Basis(x, up, x.cross(up)) * tilt).scaled(Vector3.ONE * _scale)
	_carry_gun.global_transform = Transform3D(b, pr - b * rear)
	_carry_gun.visible = true

## Demaskacja: broń wypada z rąk i ląduje płasko na ziemi pod stopami; znika po CARRY_DROP_S. Model wroga dostaje nową przy wskrzeszeniu (restart).
const CARRY_DROP_S := 20.0
func _drop_carry() -> void:
	var g := _carry_gun
	_carry_gun = null
	var parent := get_parent()
	if g == null or parent == null:
		return
	var gt := g.global_transform
	g.get_parent().remove_child(g)
	parent.add_child(g)
	g.global_transform = gt
	_gun_drop = g
	var xh := Vector3(gt.basis.x.x, 0.0, gt.basis.x.z)
	xh = xh.normalized() if xh.length() > 0.01 else Vector3.RIGHT
	var yh := Vector3.UP.cross(xh).normalized()                 # broń leży na boku: „góra” modelu poziomo
	var lying := Basis(xh, yh, xh.cross(yh)).scaled(Vector3.ONE * _scale)
	var floor_at := Vector3(gt.origin.x + xh.x * 0.25, global_position.y + 0.03, gt.origin.z)
	var tw := g.create_tween()
	tw.set_parallel(true)
	tw.tween_property(g, "global_position", floor_at, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(g, "global_basis", lying, 0.42)
	tw.chain().tween_interval(CARRY_DROP_S)
	tw.chain().tween_callback(g.queue_free)

## W świetle latarki przebrany Mimik na chwilę patrzy w snop, a potem odwraca twarz od kamery i opuszcza głowę (MIMIC_PLAN.md M2, `light_turn`).
func _avert(w: float) -> void:
	if w < 0.001 or not _b.has("Head"):
		return
	var f := global_transform.basis * Vector3.RIGHT
	f.y = 0.0
	if f.length() < 0.01:
		return
	f = f.normalized()
	var head: int = _b["Head"]
	var world := _sk.global_transform.basis.orthonormalized()
	var face := world * (_gp(head).basis * (_sk.get_bone_global_rest(head).basis.inverse() * _eye_fwd))
	var turn := light_turn(_beam_t, _beam_back, f, face.normalized())
	if turn.get_angle() < 0.0001:
		return
	var axis := (world.inverse() * turn.get_axis()).normalized()
	_rot_world(_b["Neck"], axis, turn.get_angle() * w * 0.4)
	_rot_world(head, axis, turn.get_angle() * w * 0.6)

## Waga przemiany z czasu od demaskacji: 0 przed MORPH_AT.x, 1 od MORPH_AT.y (wygląd zostaje do restartu).
static func morph_weight(since: float) -> float:
	return 0.0 if since < 0.0 else smoothstep(MORPH_AT.x, MORPH_AT.y, since)

## Po IK: przedramiona, skręt głowy w szarpnięciu, nakładka materiału, plecak (MIMIC_PLAN.md M7).
func _morph_post() -> void:
	_morph_bones(_morph_w)
	_skull_up()
	if _hold_w > 0.001:
		_hold_arms()
	else:
		_hold_k.clear()
	if _since_reveal >= MORPH_HEAD.x and _since_reveal < MORPH_HEAD.y and _b.has("Head"):
		var u := (_since_reveal - MORPH_HEAD.x) / (MORPH_HEAD.y - MORPH_HEAD.x)
		var k := sin(PI * minf(u * 1.6, 1.0)) * (1.0 - smoothstep(0.7, 1.0, u))     # szybko za daleko, wolniej z powrotem
		var up := (_sk.global_transform.basis.inverse() * Vector3.UP).normalized()
		_rot_world(_b["Head"], up, deg_to_rad(MORPH_HEAD.z) * k)
		_rot_world(_b["Neck"], up, deg_to_rad(MORPH_HEAD.z) * 0.35 * k)
	morph_overlay(_morph_w)
	if _since_reveal >= GEAR_DROP_AT and not _gear_dropped and not _dead and is_inside_tree():
		_gear_dropped = true
		_drop_gear()

## Po przemianie głowa stojącego i biegnącego nie schodzi pod próg krytyka (72% wysokości strefy trafień, enemy.gd): grzbiet prostuje się tylko
## o tyle, ile brakuje. W chwycie i po trafieniu rządzi tamta poza.
func _skull_up() -> void:
	var w := _morph_w * (1.0 - _hold_w)
	if w < 0.001 or not _b.has("Head"):
		return
	var lr := (_gp(_b["RightArm"]).origin - _gp(_b["LeftArm"]).origin).normalized()
	var turned := 0.0
	for i in 3:
		var arm := _gp(_b["Head"]).origin - _gp(_b["Spine1"]).origin
		var miss := (SKULL_MIN - SKULL_TOP) * PX / _scale - _gp(_b["Head"]).origin.y
		var ahead := Vector2(arm.x, arm.z).length()
		if miss <= 0.0 or ahead < 0.05:
			break
		var th := minf(miss / ahead, deg_to_rad(SKULL_TURN) - turned) * w
		_rot_world(_b["Spine1"], lr, th)
		_rot_world(_b["Head"], lr, -th)
		turned += th

## Przedramiona dłuższe o MORPH_ARM × `w` (skala kości wzdłuż osi Y — do dłoni); dłoń bez rozciągnięcia. `bend`: ile z garbu (martwy na ziemi
## leży płasko, corpse3d.gd `fall_back`).
func _morph_bones(w: float, bend := 1.0) -> void:
	if w < 0.001 or _sk == null:
		return
	var s := 1.0 + MORPH_ARM * w
	for side in ["Left", "Right"]:
		_sk.set_bone_pose_scale(_b[side + "ForeArm"], Vector3(1.0, s, 1.0))
		_sk.set_bone_pose_scale(_b[side + "Hand"], Vector3(1.0, 1.0 / s, 1.0))
	# sylwetka, której nie ma żaden gracz (raport Mimik-AAA etap 2): garb, głowa wysunięta na długiej szyi, twarz przed siebie, długie palce.
	# Szyja i palce rosną przesunięciem następnej kości, nie skalą, więc skóra się rozciąga, a głowa i paznokcie nie
	var lr := (_gp(_b["RightArm"]).origin - _gp(_b["LeftArm"]).origin).normalized()      # oś barków: ciało może właśnie leżeć albo się skręcać
	_rot_world(_b["Spine1"], lr, -deg_to_rad(MORPH_HUNCH.x) * w * bend)
	_rot_world(_b["Spine2"], lr, -deg_to_rad(MORPH_HUNCH.y) * w * bend)
	_rot_world(_b["Neck"], lr, -deg_to_rad(MORPH_HUNCH.z) * w * bend)
	_rot_world(_b["Head"], lr, deg_to_rad(MORPH_HUNCH.x + MORPH_HUNCH.y + MORPH_HUNCH.z) * w * bend)
	for side in ["Left", "Right"]:
		_rot_world(_b[side + "Arm"], lr, deg_to_rad(MORPH_HUNCH.x + MORPH_HUNCH.y) * w * bend)      # ręce wiszą dalej tak, jak je ustawiła poza
	_sk.set_bone_pose_position(_b["Head"], _sk.get_bone_rest(_b["Head"]).origin * (1.0 + MORPH_NECK * w))
	if _fingers.is_empty():
		for i in _sk.get_bone_count():
			var n := String(_sk.get_bone_name(i))
			var seg := n.right(1).to_int()
			if not n.contains("Hand") or seg < 1:
				continue
			var hand := n.substr(0, n.find("Hand") + 4)
			var at := func(b: String) -> Vector3: return _sk.get_bone_global_rest(_sk.find_bone(hand + b)).origin
			var ahead: Vector3 = (at.call("Middle1") - at.call("")).normalized()
			var back: Vector3 = ahead.cross(at.call("Index1") - at.call("Pinky1")).normalized()
			back *= signf(back.y)                  # w spoczynku dłonie są zwrócone do dołu
			_fingers.append([i, (_sk.get_bone_global_rest(i).basis.orthonormalized().inverse() * back.cross(ahead)).normalized(), seg, TALON_THUMB if n.contains("Thumb") else 1.0])
	var talon := w * lerpf(1.0, TALON_HOLD, _hold_w)
	for f: Array in _fingers:
		var i: int = f[0]
		if int(f[2]) > 1:
			_sk.set_bone_pose_position(i, _sk.get_bone_rest(i).origin * (1.0 + MORPH_FINGER * w))
		_sk.set_bone_pose_rotation(i, _sk.get_bone_pose_rotation(i) * Quaternion(f[1] as Vector3, deg_to_rad(MORPH_TALON[int(f[2]) - 1]) * float(f[3]) * talon))

## Przemiana w palecie stroju i na skórze: mundur szarzeje, skóra sinieje i wychodzą na niej żyły. Budowana przy pierwszym użyciu.
func morph_overlay(w: float) -> void:
	if _morph_mats.is_empty() and _cloth_mats.is_empty():
		if w < 0.001 or _model == null:
			return
		for m in _model.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			if mi.mesh == null or String(mi.name) in MORPH_KEEP or String(mi.name).begins_with("eyebrow") 					or String(mi.name).begins_with("eyelash") or mi in _eyes:          # karty brwi i rzęs (każdy model ma inne, Q5)
				continue
			for i in mi.mesh.get_surface_count():
				var base := mi.get_active_material(i)
				if base in _mats:
					if String(mi.name) != "body":
						_cloth_mats.append(base as ShaderMaterial)
					if String(mi.name) in HUMAN_SKIN:
						_morph_mats.append(base)          # skóra (także szyja domalowana na stroju)
	for ov in _morph_mats:
		(ov as ShaderMaterial).set_shader_parameter("amount", w)
	for cloth in _cloth_mats:
		cloth.set_shader_parameter("decay", w)

## Plecak spada z pleców i zostaje na ziemi za Mimikiem: kopia siatki w pozie klatki piersiowej (sztywna bryła — bez wypieku skóry).
func _drop_gear() -> void:
	var parent := get_parent()
	if parent == null or _model == null:
		return
	var bb := AABB()
	var parts: Array = []
	var own_mats: Array = []
	var chest: int = _b["Spine2"]
	var carry := _sk.get_bone_global_pose(chest) * _sk.get_bone_global_rest(chest).affine_inverse()   # plecak jest sztywny: jedzie z klatką piersiową
	for m in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if not String(mi.name) in DROP_GEAR or not mi.visible:
			continue
		var copy := MeshInstance3D.new()
		copy.mesh = mi.mesh
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			if mat != null and mat in _mats:
				mat = mat.duplicate() as Material          # leżący plecak to rzecz, nie Mimik: bez błysku trafień i sylwetki
				(mat as ShaderMaterial).set_shader_parameter("mod", _mod_k)
				own_mats.append(mat)
			if mat != null:
				copy.set_surface_override_material(i, mat)
		copy.layers = mi.layers
		var xf := _sk.global_transform * carry * mi.transform
		parts.append([copy, xf])
		var wb: AABB = xf * copy.mesh.get_aabb()
		bb = wb if parts.size() == 1 else bb.merge(wb)
		mi.visible = false
	var hung := _worn.filter(func(w: Array) -> bool: return w[3] and is_instance_valid(w[0]))      # kilof, broń z pleców i dodatek spadają razem z plecakiem
	if parts.is_empty() and hung.is_empty():
		return
	if parts.is_empty():
		bb.position = (hung[0][0] as Node3D).global_position
	_gear_drop = Node3D.new()
	# kopie materiałów trzyma węzeł plecaka, nie tylko siatki: inaczej przy zwolnieniu materiał ginie przed instancją siatki w serwerze
	# renderowania i tryb headless loguje `material_get_instance_shader_parameters: Parameter "material" is null`
	_gear_drop.set_meta("mats", own_mats)
	parent.add_child(_gear_drop)
	var c := bb.get_center()
	_gear_drop.global_position = c
	for pr in parts:
		var copy: MeshInstance3D = pr[0]
		_gear_drop.add_child(copy)
		copy.global_transform = pr[1]
	for w in hung:
		(w[0] as Node3D).reparent(_gear_drop, true)
		_worn.erase(w)
	var back := -signf(_face) if absf(_face) > 0.01 else -1.0         # za plecami
	var lying := Basis(Vector3.BACK, deg_to_rad(80.0) * -back)
	var low := INF                                                       # najniższy wierzchołek po obrocie (względem środka) — leży na gruncie
	for pr in parts:
		var xf: Transform3D = pr[1]
		var mesh: Mesh = (pr[0] as MeshInstance3D).mesh
		for si in mesh.get_surface_count():
			for v in mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
				low = minf(low, (lying * (xf * (v as Vector3) - c)).y)
	for w in hung:
		for mi: MeshInstance3D in (w[0] as Node3D).find_children("*", "MeshInstance3D", true, false):
			if mi.is_visible_in_tree():
				for i in 8:
					low = minf(low, (lying * (mi.global_transform * mi.get_aabb().get_endpoint(i) - c)).y + 0.04)      # róg pudełka leży dalej niż broń
	if not is_finite(low):
		low = -minf(bb.size.x, bb.size.y) * 0.45
	var floor_at := Vector3(c.x + back * 0.30, global_position.y + 0.01 - low, c.z)
	var tw := _gear_drop.create_tween()
	tw.set_parallel(true)
	tw.tween_property(_gear_drop, "global_position", floor_at, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_gear_drop, "global_basis", lying, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# obwódka i światło oczu schodzą z plecaka w trakcie upadku: zdjęte od razu gasiły go w mroku w jednej klatce
	for m: ShaderMaterial in own_mats:
		for u: String in ["sil", "flare"]:
			var v0 = m.get_shader_parameter(u)
			if v0 != null and float(v0) > 0.0:
				tw.tween_method(func(v: float) -> void: m.set_shader_parameter(u, v), float(v0), 0.0, 0.45)
	tw.chain().tween_callback(_own_layers.bind(_gear_drop, _mesh.layers & ~EYE_LIT_LAYER))
	tw.chain().tween_interval(GEAR_DROP_S)
	tw.chain().tween_callback(_gear_drop.queue_free)

## Broń i plecak leżą w świecie widoku, a nie pod modelem, więc znikają razem z nim (zmiana mapy) i przy restarcie.
func _free_drops() -> void:
	for n in [_gear_drop, _gun_drop]:
		if n != null and is_instance_valid(n):
			(n as Node).queue_free()
	_gear_drop = null
	_gun_drop = null

func _exit_tree() -> void:
	_free_drops()

## Dołączający po przemianie: sprzęt spadł dawno temu i gdzie indziej, więc tu od razu go nie ma.
func gear_gone() -> void:
	_gear_dropped = true
	_disguise_w = 0.0
	_adopt_pose.clear()
	_free_drops()
	for w in _worn.duplicate():
		if w[3]:
			if is_instance_valid(w[0]):
				(w[0] as Node).queue_free()
			_worn.erase(w)
	if _carry_gun != null and is_instance_valid(_carry_gun):
		_carry_gun.queue_free()
	_carry_gun = null
	_dressed = true
	for m in _model.find_children("*", "MeshInstance3D", true, false):
		if String(m.name) in DROP_GEAR:
			(m as MeshInstance3D).visible = false

## Restart misji: Mimik znów udaje — sprzęt na plecach, bez nakładki; leżący plecak znika.
func _morph_reset(wounds := true) -> void:
	_dressed = false
	for w in _worn:
		if is_instance_valid(w[0]):
			(w[0] as Node).queue_free()
	_worn.clear()
	_morph_w = 0.0
	morph_overlay(0.0)
	_free_drops()
	_gear_dropped = false
	_hold_w = 0.0                              # restart w chwycie: następny zaczyna się od zera
	_hold_face = 0.0
	_hold_idle = 0.0
	_hold_at = Vector2.ZERO
	_hold_k.clear()
	if wounds:
		_clear_pins()
	if _model != null:
		for m in _model.find_children("*", "MeshInstance3D", true, false):
			if String(m.name) in DROP_GEAR:
				(m as MeshInstance3D).visible = true

## Nasłuch (IDLE_PLAN.md A5, I4): waga obrotu głowy rośnie w ~0,35 s, gdy wróg w spoczynku „prawie usłyszał" hałas, i opada w ~0,8 s.
## Bez Mimika (przebranie: SPEC `no_heed`), pełzaczy wiszących pod sufitem i modeli deformowanych (bez głowy).
func _heed_step(delta: float, rest: bool) -> void:
	if heed.z > 0.5:
		_heed_rel = Vector2(heed.x, heed.y)
	var want: bool = heed.z > 0.5 and rest and not _dead and not _spec.get("no_heed", false) and not _is_non_mixamo() and _inv_w < 0.01
	_heed_w = move_toward(_heed_w, 1.0 if want else 0.0, delta / (0.35 if want else 0.8))

## Uszy i głowa Podsłuchacza (SPEC `ears`; raport Podsluchacz-AAA, etap 2). Trzy stopnie do odczytania po samej sylwetce:
## • czuwa — głowa powoli przeszukuje otoczenie z postojami, ucho skierowane ku kamerze i dalsze strzygą każde w swoim rytmie;
## • usłyszał — uszy stają w górę i do przodu w HARK_IN s, oczy błyskają (`_hark_flash`), głowa zamiera;
## • zaraz krzyknie — uszy kładą się do tyłu razem z wdechem i zostają położone przez cały krzyk.
## Czas liczony z zapowiedzi w symulacji (`_motion_remaining`), więc drugi gracz i dołączający widzą ten sam stopień.
const HARK_IN := 0.09                        ## s: postawienie uszu po usłyszeniu
const HARK_HOLD := Vector2(0.34, 0.60)       ## część zapowiedzi, w której uszy przechodzą ze stojących w położone
const HARK_PERK := Vector2(26.0, 24.0)       ## ° uszu postawionych: w górę, do przodu
const HARK_FOLD := Vector2(4.0, -40.0)       ## ° uszu położonych
const HARK_LIMP := Vector2(25.0, 45.0)       ## ° uszu zwłok: w dół, do tyłu (przy 38 w dół ucho podpierało ciało 10 cm nad ziemią)
const HARK_SCAN := Vector2(-9.0, 27.0)       ## ° głowy w czuwaniu: od kamery, ku kamerze
const HARK_SCAN_T := 6.4                     ## s: przejście głowy tam i z powrotem
var _ears: Array = []                        ## [[kość, strona ±1], …]
var _ear_at: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]   ## ° uszu z ostatniej klatki (w górę, do przodu): stąd opadają u zwłok
var _hark_perk := 0.0
var _hark_fold := 0.0
var _hark_flash := 0.0                       ## 1 w chwili usłyszenia, gaśnie w ok. 0,3 s

func _hark_step(delta: float, anim: String) -> void:
	var winding_now := anim == "windup" and not _dead and is_finite(_motion_remaining) and _motion_duration > 0.0
	var perk := 0.0
	var fold := 0.0
	var flash := 0.0
	if winding_now:
		var since := maxf(_motion_duration - _motion_remaining, 0.0)
		var prog := clampf(since / _motion_duration, 0.0, 1.0)
		fold = smoothstep(HARK_HOLD.x, HARK_HOLD.y, prog)
		perk = 1.0 - fold
		flash = 1.0 - smoothstep(0.08, 0.34, since)
	elif anim == "windup" or (_clip == "attack" and _shouting):      # w wydechu, po polu, uszy już wstają
		fold = 0.0 if _dead else 1.0
	elif _wake_t < INF and not _dead:                                # zbudzony: uszy podrywają się, zanim wstanie; błysk oczu słabszy niż przy „usłyszał”
		perk = 1.0 - smoothstep(0.7, 1.0, _wake_t / float(_spec["wake"]["dur"]))
		flash = 0.6 * (1.0 - smoothstep(0.08, 0.34, _wake_t))
	_hark_perk = move_toward(_hark_perk, perk, delta / HARK_IN)
	_hark_fold = move_toward(_hark_fold, fold, delta / 0.14)
	_hark_flash = move_toward(_hark_flash, flash, delta / (0.03 if flash > _hark_flash else 0.12))

## Zwłoki: mięśnie uszu puszczają, uszy opadają na boki i do tyłu zamiast sterczeć.
func _ears_limp(k: float) -> void:
	_find_ears()
	var head: int = _b["Head"]
	var turn := _gp(head).basis.orthonormalized() * _sk.get_bone_global_rest(head).basis.orthonormalized().inverse()
	for i in _ears.size():
		_turn_ear(i, turn, _ear_at[i].lerp(-HARK_LIMP, k))        # z ułożenia w chwili śmierci (w krzyku położone, w zapowiedzi stojące), bez skoku

## Kości uszu znajdowane raz. Także z `_ears_limp`: zabity poza kadrem albo przed dołączeniem gracza nigdy nie był w `_hark_pose`.
func _find_ears() -> void:
	if not _ears.is_empty():
		return
	for n: String in _spec["ears"]:
		var bone := _sk.find_bone(n)
		var tip := _sk.find_bone(n.left(-1) + "2")
		if bone >= 0 and tip >= 0:
			_ears.append([bone, signf(_sk.get_bone_global_rest(tip).origin.z - _sk.get_bone_global_rest(_b["Head"]).origin.z)])

## Ucho `i` obrócone o `at` ° (w górę, do przodu) w osiach głowy `turn`.
func _turn_ear(i: int, turn: Basis, at: Vector2) -> void:
	var side: float = _ears[i][1]
	_rot_world(_ears[i][0], turn * Vector3.RIGHT, -side * deg_to_rad(at.x))
	_rot_world(_ears[i][0], turn * Vector3.UP, side * deg_to_rad(at.y))

## `w` — udział spokojnej postawy (0 w zapowiedzi, krzyku i po trafieniu). Osie obrotu idą za głową, więc uszy nie odklejają się przy przechyle.
func _hark_pose(w: float) -> void:
	var head: int = _b["Head"]
	_find_ears()
	var clock := _lt()
	var quiet := w * (1.0 - _heed_w)
	if quiet > 0.001:
		# postoje na końcach drogi: słucha, dopiero potem przesuwa głowę dalej
		var sweep := tanh(2.4 * sin(TAU * clock / HARK_SCAN_T)) / tanh(2.4)
		var yaw := lerpf(HARK_SCAN.x, HARK_SCAN.y, 0.5 + 0.5 * sweep) * quiet
		var toward := -_face           # ku kamerze: w lewo i w prawo odwrotny znak obrotu szkieletu; w zwrocie płynnie przez zero, bez skoku głowy
		_rot_world(_b["Neck"], Vector3.UP, deg_to_rad(yaw * 0.4) * toward)
		_rot_world(head, Vector3.UP, deg_to_rad(yaw * 0.6) * toward)
	var turn := _gp(head).basis.orthonormalized() * _sk.get_bone_global_rest(head).basis.orthonormalized().inverse()
	var heed_side := signf(_heed_rel.x) * _face
	for i in _ears.size():
		var side: float = _ears[i][1]
		var up := HARK_PERK.x * _hark_perk + HARK_FOLD.x * _hark_fold
		var ahead := HARK_PERK.y * _hark_perk + HARK_FOLD.y * _hark_fold
		if w > 0.001:
			up += 3.0 * sin(clock * 1.7 + side * 1.3) * w
			ahead += (6.0 * sin(clock * 0.9 + side * 2.1) + 2.5 * sin(clock * 2.3 - side)) * quiet
			if _life != null and _life.tic_sign == side:
				ahead += -10.0 * _life.tic_k * w                  # strzygnięcie jednym uchem
			# hałas niedosłyszany: oba uszy w górę, ku źródłu z przodu do przodu, zza pleców do tyłu
			up += 18.0 * _heed_w * w
			ahead += 20.0 * heed_side * _heed_w * w
		if _clip == "attack":
			up += 3.0 * smoothstep(0.5, 1.0, _hark_fold) * sin(_t * 47.0 + side)                      # drżenie w krzyku
		_ear_at[i] = Vector2(up, ahead)
		_turn_ear(i, turn, _ear_at[i])

## Obrót szyi i głowy ku hałasowi (po pozie, z wagą `w`). Kierunek liczony w świecie: przodem do źródła, jeśli jest przed wrogiem;
## zza pleców do HEED_YAW przez stronę kamery (twarz widać, ciało stoi); w pionie do HEED_PITCH. Obrót w przestrzeni szkieletu,
## więc działa przy odbiciu lustrem (scale.x = −1) i w trakcie obrotu ciała.
func _apply_heed(w: float) -> void:
	_turn_head(_heed_rel, w, HEED_YAW, HEED_PITCH)

## Obrót szyi i głowy ku punktowi `rel` (px względem wroga, y w dół) z wagą `w`; `yaw_max` ° — zza pleców przez stronę kamery,
## `pitch_max` ° w pionie (`_apply_heed`, śledzenie celu E5).
func _turn_head(rel: Vector2, w: float, yaw_max: float, pitch_max: float) -> void:
	if w < 0.001 or rel.length() < 1.0:
		return
	if _heed_bones.is_empty():
		var quad := bool(_spec.get("quad", false))
		_heed_bones = [_sk.find_bone("tripo__Spine_4") if quad else int(_b.get("Neck", -1)),
				_sk.find_bone("tripo__Head_0") if quad else int(_b.get("Head", -1))]
	if int(_heed_bones[1]) < 0:
		return
	var f := global_transform.basis * Vector3.RIGHT
	f.y = 0.0
	if f.length() < 0.01:
		return
	f = f.normalized()
	var n := Vector3(rel.x, -rel.y, 0.0).normalized()
	var front := n.x * signf(f.x) if absf(f.x) > 0.05 else 0.0
	var yaw := deg_to_rad(yaw_max) * smoothstep(0.3, -0.7, front)
	var pitch := clampf(atan2(n.y, maxf(absf(n.x), 0.05)), -deg_to_rad(pitch_max), deg_to_rad(pitch_max))
	var horiz := (f * cos(yaw) + Vector3.BACK * sin(yaw)).normalized()
	var want := horiz * cos(pitch) + Vector3.UP * sin(pitch)
	var inv := _sk.global_transform.basis.inverse()
	var f_sk := (inv * f).normalized()
	var d_sk := (inv * want).normalized()
	var axis := f_sk.cross(d_sk)
	if axis.length() < 0.0001:
		return
	axis = axis.normalized()
	var ang := f_sk.angle_to(d_sk) * w
	if int(_heed_bones[0]) >= 0:
		_rot_world(int(_heed_bones[0]), axis, ang * 0.35)
	_rot_world(int(_heed_bones[1]), axis, ang * 0.65)

## Siła wzroku i skradania Stalkera (ST4.2–ST4.3) ze stanu `st`: klęk, krawędź, mur i śmierć puszczają obie.
func _gaze_step(delta: float) -> void:
	var free := not _dead and _act == null
	var w := float(GAZE_W.get(_st_now, 0.0)) if free and look.z > 0.5 else 0.0
	if _st_now == STALKER_LISTEN:
		w *= lerpf(0.25, 1.0, smoothstep(GAZE_FEET.x, GAZE_FEET.y, absf(look.x)))
	_gaze_w = move_toward(_gaze_w, w, delta / GAZE_IN)
	_lurk_w = move_toward(_lurk_w, float(LURK_W.get(_st_now, 0.0)) if free else 0.0, delta / LURK_IN)

## Twarz ku `look` (ST4.2) z siłą `_gaze_w` × `hold`: szyja 35%, głowa 65% kąta od bieżącego kierunku twarzy do celu. Kierunek celu jest
## wygładzany w świecie, więc obrót ciała w zwrocie go nie ciągnie za sobą.
func _gaze_head(hold: float) -> void:
	var w := smoothstep(0.0, 1.0, _gaze_w) * hold
	if w < 0.001 or not is_inside_tree():
		_gaze_dir = Vector3.ZERO
		return
	var cfg: Array = _spec["gaze"]
	var head: int = _b["Head"]
	var g := _sk.global_transform
	var at := g * _gp(head).origin - global_position
	var face := (g.basis.orthonormalized() * _gp(head).basis.orthonormalized() * _sk.get_bone_global_rest(head).basis.orthonormalized().inverse() * Vector3.RIGHT).normalized()
	var fwd := global_transform.basis.x
	fwd.y = 0.0
	fwd = fwd.normalized()
	var dx := look.x * PX - at.x
	var dy := -look.y * PX - at.y
	var yaw_max := deg_to_rad(float(cfg[0]))
	var a := fwd.signed_angle_to(Vector3(1.0 if dx >= 0.0 else -1.0, 0.0, 0.0), Vector3.UP)
	if absf(a) > deg_to_rad(150.0):
		a = -absf(a) * signf(fwd.x)                          # za siebie zawsze przez stronę kamery
	var yaw := clampf(a, -yaw_max, yaw_max) * smoothstep(GAZE_SIDE.x * PX, GAZE_SIDE.y * PX, absf(dx))
	var back := absf(yaw) / yaw_max
	var near := (1.0 - smoothstep(GAZE_NEAR.y, GAZE_NEAR.x, _veil_to.length())) if _veil_to != Vector2.ZERO else 0.0
	yaw -= deg_to_rad(lerpf(GAZE_CAM.x, GAZE_CAM.y, near)) * fwd.x * (1.0 - back)
	var down := deg_to_rad(lerpf(float(cfg[1]), GAZE_DOWN, near * (1.0 - _sniff_w)))      # węszy z twarzą przy graczu: pochyla się do końca
	var pitch := clampf(atan2(dy, maxf(absf(dx), GAZE_STEEP * PX)), -down, deg_to_rad(float(cfg[2]))) * (1.0 - 0.35 * back)
	var want := (fwd.rotated(Vector3.UP, yaw) * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
	if _gaze_dir == Vector3.ZERO:
		_gaze_dir = face
	if _gaze_dir.angle_to(want) > 0.001:
		_gaze_dir = _gaze_dir.slerp(want, 1.0 - exp(-GAZE_LAG * _pose_dt)).normalized()
	var inv := g.basis.inverse()
	var f_sk := (inv * face).normalized()
	var d_sk := (inv * _gaze_dir).normalized()
	var axis := f_sk.cross(d_sk)
	if axis.length() < 0.0001:
		return
	axis = axis.normalized()
	var ang := minf(f_sk.angle_to(d_sk), GAZE_MAX) * w
	_rot_world(_b["Neck"], axis, ang * 0.35)
	_rot_world(head, axis, ang * 0.65)

## Siła pozy skradania: węszenie (ST3) ma własną, więc jej ustępuje.
func _lurk_k() -> float:
	return smoothstep(0.0, 1.0, _lurk_w) * (1.0 - _sniff_w)

func _lurk_pose(p: Dictionary) -> void:
	var w := _lurk_k()
	if w < 0.001:
		return
	p["lean"] = float(p["lean"]) + LURK_LEAN * w
	p["drop"] = float(p["drop"]) + LURK_DROP * w
	var free := w * (1.0 - _press_w)                          # osłona przedramieniem pod ogniem ma pierwszeństwo
	var swing := LURK_SWING * sin(_phase) * _gait_w
	for hand in ["hR", "hL"]:
		var sg := 1.0 if hand == "hR" else -1.0
		p[hand] = (p[hand] as Vector3).lerp(Vector3(_x0 + LURK_HANDS.x + swing * sg, LURK_HANDS.y + 0.04 * absf(swing) / LURK_SWING, LURK_HANDS.z * sg), free)

## Głowa węszącego Stalkera (ST3.3–ST3.4): ku obwąchiwanemu prowadzi ją wzrok (`_gaze_head`), tu podryw w każdym wdechu, w nasłuchu
## powolniejszy (ST6.1).
func _sniff_head() -> void:
	_rot_world(_b["Head"], Vector3.BACK, deg_to_rad(SNIFF_NOD * _sniff_pulse() * _sniff_w + SCENT_NOD * _scent_pulse() * _scent_w))

## Kierunek i waga śledzenia celu (E5): od oczu do celu, z opóźnieniem LOOK_LAG; we śnie, w trakcie wstawania i po śmierci — nie.
func _look_step(delta: float, anim: String) -> void:
	var tr: Array = _spec["track"]
	var wake_dur := float((_spec.get("wake", {}) as Dictionary).get("dur", 0.0))
	var hang_look := _stir_w > 0.0 and _inv_w > 0.9                 # Skoczek w poruszeniu (SPEC `ceiling_grip`): głowa za graczem do góry nogami
	var want := look.z > 0.5 and not _dead and ((anim != "sleep" and _inv_w < 0.01 and (_wake_t >= 0.25 * wake_dur)) or hang_look)
	if want:
		var to := Vector2(look.x, look.y + float(tr[0]) - float(tr[1]))
		_look_rel = to if _look_w <= 0.0 else _look_rel.lerp(to, 1.0 - exp(-LOOK_LAG * delta))
	_look_w = move_toward(_look_w, 1.0 if want else 0.0, delta / (0.4 if want else 0.6))

## Zegar spoczynku egzemplarza (oddech czworonoga i pełzacza): bez wspólnej fazy przy wczytaniu mapy.
func _lt() -> float:
	return _life.t if _life != null else _t

## Ciężki chód goryli (SPEC `gait: heavy`). Każda stopa: podpora przez GAIT_STANCE cyklu przesuwa ją liniowo do tyłu z prędkością
## ciała (długość kroku = prędkość z DEFS × cykl × podpora, więc stopa nie ślizga się w żadnym tempie), potem przenoszenie z uniesieniem.
## Ciało: najniżej przy postawieniu stopy i najwyżej nad podporą (odwrócone wahadło), ciężar przenosi się nad stopę podporową,
## miednica i klatka skręcają się przeciwnie, barki przechylają się ku podporze. Ręce: długi wymach przeciwny do nogi tej samej strony,
## dłoń z przodu unosi się, z tyłu zostaje nisko — jak przy podpieraniu na kostkach.
const GAIT_STANCE := 0.62
func _heavy_gait(p: Dictionary, ph: float) -> void:
	var u := fposmod(ph / TAU, 1.0)
	var reference: float = float((EnemyDefs.DEFS.get(kind, {}) as Dictionary).get("speed", 95.0))
	var stride := reference * PX * float(_spec.get("cycle", 1.0)) * GAIT_STANCE / _scale
	var swing := {}
	for side in ["Right", "Left"]:
		var k := fposmod(u + (0.0 if side == "Right" else 0.5), 1.0)
		var x := 0.0
		var y := 0.0
		if k < GAIT_STANCE:
			x = 0.5 - k / GAIT_STANCE                                  # +½ → −½ długości kroku, stała prędkość
		else:
			var s := (k - GAIT_STANCE) / (1.0 - GAIT_STANCE)
			x = -0.5 + smoothstep(0.0, 1.0, s)
			y = 0.16 * sin(PI * s)
		swing[side] = x
		var foot := _sk.get_bone_global_rest(_b[side + "Foot"]).origin
		var hip := _sk.get_bone_global_rest(_b[side + "UpLeg"]).origin
		var sg := 1.0 if side == "Right" else -1.0
		# stopy pod biodrami (w spoczynku Wołek trzyma je daleko z tyłu), rozstawione szerzej niż w spoczynku
		p["fR" if side == "Right" else "fL"] = Vector3(hip.x - foot.x - 0.04 + stride * x, y, 0.035 * sg)
	var hand_off: Vector3 = _spec.get("gait_hand", Vector3(0.10, -0.20, -0.12))
	var hand_amp := float(_spec.get("gait_hand_amp", 0.30))
	for side in ["Right", "Left"]:
		var sg := 1.0 if side == "Right" else -1.0
		var rest := _sk.get_bone_global_rest(_b[side + "Hand"]).origin
		var a := -float(swing[side]) * 2.0                                 # −1..1: dłoń z przodu, gdy noga tej strony z tyłu
		var forward := maxf(a, 0.0)
		# ramiona zwisają niżej i bliżej ciała niż w rozłożonej pozie spoczynkowej modelu (parametry `gait_hand` pozwalają Rzeźnikowi trzymać tasak poza fartuchem i gruntem)
		p["hR" if side == "Right" else "hL"] = rest + Vector3(hand_off.x + hand_amp * a, hand_off.y + 0.16 * forward * forward - 0.04 * maxf(-a, 0.0), hand_off.z * sg)
	var w := fposmod(2.0 * u, 1.0)                                           # 0 = postawienie stopy (dwa na cykl)
	p["bob"] = -0.045 * cos(TAU * w) - 0.025 * exp(-w * 18.0)                   # odwrócone wahadło + krótkie osiadanie ciężaru
	p["drop"] = 0.04
	p["sway"] = 0.045 * sin(TAU * u)                                         # ciężar nad stopą podporową
	p["roll"] = 7.0 * sin(TAU * u)
	p["pelvis_yaw"] = 7.0 * cos(TAU * u)
	p["chest_yaw"] = -11.0 * cos(TAU * u)
	p["hk"] = 0.45                                                           # głowa podniesiona względem tułowia: twarz widać

func _mix_p(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var o := {}
	for key in a:
		o[key] = lerp(a[key], b[key], k)
	return o

## Zwrot w miejscu (E7): start przy zmianie strony na postoju z obiema stopami w podporze (`feet` — kotwice sprzed zwrotu), potem
## dostawianie stóp po końcu obrotu. Ruszenie, cios, lot albo sen w trakcie: stopy płynnie wracają do celu stanu.
func _turn_update(delta: float, anim: String, turned: bool, feet: Dictionary, speed: float, flip: bool) -> void:
	# `speed` jest z okna 0,1 s (gait_speed.gd): Ślepiec, który odwraca się zaraz po zatrzymaniu, ma w nim jeszcze 24 px/s, więc pytamy o drogę z klatek
	var still := not is_finite(speed) or absf(speed) < 10.0 or _blind != null and _still_view >= STILL_IDLE
	var standing := (anim == "idle" or anim == "windup" and bool(_spec.get("turn_windup", false))) and still \
			and not _dead and not _airborne and (_clip == "" or _clip == "attack" and not _shouting and _spec.has("shout")) and _inv_w < 0.01 and _drag_to == 0.0 and delta < 0.1
	if turned and standing and _blind != null:
		_turn_air.clear()
		for side: String in ["Right", "Left"]:
			if _foot_world.has(side) and not feet.has(side):      # zatrzymany w pół kroku: stopa z powietrza też jest podporą, opada na miejscu
				feet[side] = _foot_world[side]
				_turn_air[side] = maxf((_sk.global_transform.affine_inverse() * (_foot_world[side] as Vector3)).y - _ground_y(side), 0.0)
		_turn_age = 0.0
	_turn_age += delta
	if turned and standing and feet.has("Right") and feet.has("Left"):
		_turn_on = true
		_turn_tail = 0.0
		_turn_w = 1.0
		_turn_feet = feet
		_turn_gap.clear()
	elif turned:
		_turn_on = false
	if not _turn_on:
		_turn_w = 0.0
		return
	if not standing:
		_turn_w = move_toward(_turn_w, 0.0, delta / 0.08)
		if _turn_w <= 0.0:
			_turn_on = false
		return
	var lead := float(_spec.get("turn_lead", 1.0))
	var left := absf(_face - (-1.0 if flip else 1.0))
	if left < 0.001 or lead < 1.0 and 1.0 - 0.5 * left >= lead:
		if _turn_tail <= 0.0:
			_turn_first = "Right" if float(_turn_gap.get("Right", 0.0)) >= float(_turn_gap.get("Left", 0.0)) else "Left"
		_turn_tail += delta
		if _turn_tail >= _turn_step_t() * 2.0 and left < 0.001:
			_turn_on = false
			_turn_w = 0.0

## Cel stopy w trakcie zwrotu (przestrzeń szkieletu): przytrzymana w świecie, potem krok z uniesieniem do celu stanu `target`.
func _turn_foot(side: String, target: Vector3) -> Vector3:
	var held: Vector3 = _sk.global_transform.affine_inverse() * (_turn_feet[side] as Vector3)
	held.y = target.y + float(_turn_air.get(side, 0.0)) * (1.0 - smoothstep(0.0, TURN_LAND_T, _turn_age))
	var dest := target
	if float(_spec.get("turn_lead", 1.0)) < 1.0 and absf(_face - _face_goal) > 0.001:
		# krok w trakcie obrotu (E4) celuje tam, gdzie stopa stanie po obrocie: postawiona nie jedzie już z obracającym się ciałem
		var turn := -PI * 0.5 + PI * 0.5 * sin(PI * 0.5 * _face_goal) - rotation.y
		var pivot := global_position
		var world := pivot + Basis(Vector3.UP, turn) * (_sk.global_transform * target - pivot)
		dest = _sk.global_transform.affine_inverse() * world
		dest.y = target.y
	var gap := held.distance_to(dest)
	if gap > 1.5 * (float(_leg_len[side][0]) + float(_leg_len[side][1])):
		return target                                   # przeniesienie (skok pozycji): bez przytrzymania; Wołek w rozkroku przestawia stopy o 0,55 m
	if _turn_tail <= 0.0:
		_turn_gap[side] = gap
	var st := _turn_step_t()
	var t0 := 0.0 if side == _turn_first else st
	var u := clampf((_turn_tail - t0) / st, 0.0, 1.0)
	var p := held.lerp(dest, smoothstep(0.0, 1.0, u))
	if u > 0.0 and u < 1.0:
		p.y += TURN_LIFT * sin(PI * u) * minf(gap / 0.08, 1.0)
	return target.lerp(p, _turn_w)

func _turn_step_t() -> float:
	return float(_spec.get("turn_step", TURN_STEP_T)) * (BlindMotion.COIL_TURN / float(_spec["turn_time"]) if _blind != null and _blind.mind == BlindMotion.Mind.COIL else 1.0)

## Głowa i barki wyprzedzają biodra w zwrocie (E4): odchylenie (rad wokół pionu szkieletu) ich zwrotu od zwrotu ciała.
func _turn_lead_yaw(face: float) -> float:
	return clampf(PI * 0.5 * (sin(PI * 0.5 * face) - sin(PI * 0.5 * _face)), -TURN_HEAD_MAX, TURN_HEAD_MAX)

## Modele bez szkieletu Mixamo (deformowane w shaderze lub własny szkielet `rig`, jak Żyła).
static func is_non_mixamo(k: String) -> bool:
	var s: Dictionary = SPEC.get(k, {})
	return s.has("deform") or s.has("rig")

func _is_non_mixamo() -> bool:
	return _spec.has("deform") or _spec.has("rig")

## Dwunożny z pozą z `_pose_biped` (kotwice stóp przetrwają zmianę animacji, E1); czworonogi, pełzacze, Łupacz, Żyła i modele deformowane — nie.
func _is_biped() -> bool:
	return not (_is_non_mixamo() or bool(_spec.get("quad", false)) or bool(_spec.get("crawler", false)) or bool(_spec.get("burrow_clips", false)))

## Podpora w chodzie z SPEC `stand` (A2): 0–1, jak mocno stopa stoi na ziemi w tej fazie klipu. Klip `zombie` na nogach Ślepca nie dotyka nią podłoża,
## więc kotwica łapała ją dopiero pod koniec podpory: niższa ze stóp wisiała średnio 2 cm, a co dziesiątą klatkę 5 cm nad ziemią.
const STAND_ON := 0.13                       ## części cyklu: tyle trwa postawienie i oderwanie stopy
const STAND_OFF := 0.14
const STAND_SPLAY := 0.4                     ## ułamek skrętu stopy z klipu: lewa jest w nim odwrócona o 41°, a na postoju stoi prosto
func _stand_k(side: String) -> float:
	if _cwalk_raw <= 0.0 or not _cw.has("walk") or not _spec.has("stand"):
		return 0.0
	var span: Array = _spec["stand"][side]
	var u := fposmod(_phase / TAU - float(span[0]), 1.0)
	var end := fposmod(float(span[1]) - float(span[0]), 1.0)
	# stopa, która dopiero dogania krok po ruszeniu (`_foot_ease`), staje, gdy dogoni: postawiona wcześniej zostawała za ciałem i zaraz się odrywała
	var late: float = clampf(float(_foot_ease[side][1]) / FOOT_EASE_T, 0.0, 1.0) if _foot_ease.has(side) else 1.0
	return smoothstep(0.0, STAND_ON, u) * (1.0 - smoothstep(end - STAND_OFF, end, u)) * late * float(_cw["walk"]) / _cwalk_raw

## Faza, od której rusza z postoju: obie stopy stoją wtedy pod ciałem, więc krok musi się zacząć tam, gdzie jedna niesie ciężar, a druga właśnie ją mija.
## Z przypadkowej fazy pierwszy krok gubił obie stopy na 10 klatek. Najbliższa z dwóch dobrych części cyklu: para nadal nie idzie krok w krok.
const START_PHASES := [[0.23, 0.42], [0.86, 1.0]]
func _start_phase(phase: float) -> float:
	var u := fposmod(phase / TAU, 1.0)
	var best := INF
	for span: Array in START_PHASES:
		for lap in [-1.0, 0.0, 1.0]:
			var d: float = clampf(u, float(span[0]) + lap, float(span[1]) + lap) - u
			if absf(d) < absf(best):
				best = d
	return phase + best * TAU

## Staje w połowie kroku (SPEC `stand`): stopa z ziemi zostaje, niesiona dochodzi do postawy krokiem z uniesieniem. Gdy opadała razem z gasnącym klipem,
## szorowała po ziemi. `_halt`: od tej chwili miejsce stopy nie idzie już z klipu, tylko jej kąt.
var _halt := false
var _walked := false
func _halt_step(key: String) -> void:
	if key == "walk" or _cwalk_raw <= 0.0:
		_halt = false
	elif _walked and key in ["idle", "windup"] and _foot_world.has("Right") and _foot_world.has("Left") and not _airborne and not _dead:
		_halt = true
		var stay := ""
		for side in ["Right", "Left"]:
			if _foot_locks.has(side):
				stay = side
		if stay == "":
			stay = "Right" if (_foot_world["Right"] as Vector3).y <= (_foot_world["Left"] as Vector3).y else "Left"
			_foot_locks[stay] = _foot_world[stay]
		var swing := "Left" if stay == "Right" else "Right"
		if not _foot_locks.has(swing) and not _steps.has(swing):
			_steps[swing] = [_foot_world[swing], 0.0, 0.2 * (float(_leg_len[swing][0]) + float(_leg_len[swing][1]))]
		_foot_ease.clear()
	_walked = key == "walk"

## Stopa w chodzie z `stand`: pochylenie z klipu, w podporze płasko, skręt przez cały krok ten sam. Płaska dopiero po złapaniu kotwicy obracała się
## o 40–57° w jednej klatce.
func _stand_basis(fb: Basis, rest: Basis, k: float) -> Basis:
	var r := rest.orthonormalized()
	var f := fb.orthonormalized() * r.inverse() * Vector3.RIGHT
	var yaw := atan2(-f.z, f.x)
	return (Basis(Vector3.UP, -yaw * (1.0 - STAND_SPLAY)) * fb.orthonormalized()).slerp(Basis(Vector3.UP, yaw * STAND_SPLAY) * r, k)

## Cel stopy w tej klatce (przestrzeń szkieletu): poza stanu i klip chodu, na gruncie pod nią.
func _foot_goal(side: String, p: Dictionary) -> Vector3:
	var rest := _sk.get_bone_global_rest(_b[side + "Foot"])
	var target: Vector3 = rest.origin + (p["fR"] if side == "Right" else p["fL"])
	target.y += _ground_y(side) - rest.origin.y
	if _cwalk_raw > 0.0 and not _halt:
		target += ((_cfoot[side] as Transform3D).origin - rest.origin) * _cfoot_k
		target.y = lerpf(target.y, _ground_y(side), _stand_k(side))
	return target

## `one_step`: czy stopa `other` stoi dalej od swojego celu niż druga i to ona ma teraz zrobić krok (`far` jest puste u pozostałych wrogów).
func _farther(other: String, far: Dictionary) -> bool:
	return far.has(other) and far.size() == 2 and float(far[other]) > float(far["Left" if other == "Right" else "Right"]) \
		and float(far[other]) >= STEP_AT * (float(_leg_len[other][0]) + float(_leg_len[other][1])) and _gait_w < STEP_GAIT

## Krok stopy z kotwicy do celu (E1): kotwica (miejsce w świecie) staje się początkiem kroku.
func _begin_step(side: String, gap: float) -> void:
	if not _foot_locks.has(side):
		return
	_steps[side] = [_foot_locks[side], 0.0, gap]
	_foot_locks.erase(side)

## Cel stopy w kroku (przestrzeń szkieletu): z miejsca startu do bieżącego celu stanu `target` (ten jedzie z ciałem), z uniesieniem
## w połowie drogi; po STEP_T s stopa staje w celu i dostaje kotwicę.
func _foot_step(side: String, target: Vector3, leg: float) -> Vector3:
	var s: Array = _steps[side]
	var u := clampf(float(s[1]) / STEP_T, 0.0, 1.0)
	if u >= 1.0:
		_steps.erase(side)
		_foot_locks[side] = _sk.global_transform * target
		return target
	var from: Vector3 = _sk.global_transform.affine_inverse() * (s[0] as Vector3)
	var k := u * u * (3.0 - 2.0 * u)
	var p := from.lerp(target, k)
	p.y += STEP_LIFT * leg * sin(PI * u) * minf(float(s[2]) / (0.2 * leg), float(s[3]) if s.size() > 3 else 1.0)
	return p

## Stopa zwolniona z podpory albo z kroku (`ofs`: miejsce, w którym była, minus nowy cel; m szkieletu) dochodzi do celu w FOOT_EASE_T s.
func _ease_from(side: String, ofs: Vector3) -> void:
	if ofs.length() < 0.01:
		_foot_ease.erase(side)
		return
	_foot_ease[side] = [ofs, 0.0]

func _ease_ofs(side: String) -> Vector3:
	var e: Array = _foot_ease[side]
	return (e[0] as Vector3) * (1.0 - smoothstep(0.0, FOOT_EASE_T, float(e[1])))

## Sprężyna pochylenia przy ruszaniu i hamowaniu (SPEC `heft`). Szarża i ogłuszenie mają własne pozy, w locie i po śmierci sprężyna gaśnie.
func _heft_step(delta: float, speed: float) -> void:
	var heft := float(_spec.get("heft", 0.0))
	if heft <= 0.0:
		return
	if _dead or delta >= 0.1 or not is_finite(speed) or _airborne or _sp == 2 or _sp == 4 or _sp == 5:
		_heft_speed = speed if is_finite(speed) else NAN
		_heft_push = 0.0
		_heft_lean = move_toward(_heft_lean, 0.0, delta * 40.0)
		_heft_lean_v = 0.0
		return
	if is_finite(_heft_speed):
		var acc := (absf(speed) - absf(_heft_speed)) / maxf(delta, 0.001)
		var k := clampf(absf(acc) / HEFT_ACC, 0.0, 1.0)
		if acc > 0.0 and absf(_heft_speed) < 40.0:
			_heft_push = maxf(_heft_push, k)                       # rusza z postoju albo z wolnego kroku
		elif acc < 0.0:
			_heft_push = minf(_heft_push, -k)
	_heft_speed = speed
	_heft_push = move_toward(_heft_push, 0.0, delta / 0.15)
	var target := heft * (HEFT_LEAN.x * _heft_push if _heft_push > 0.0 else HEFT_LEAN.y * _heft_push)
	var steps := maxi(ceili(delta * 120.0), 1)
	var h := delta / float(steps)
	for i in steps:
		_heft_lean_v += ((target - _heft_lean) * HEFT_SPRING.x * HEFT_SPRING.x - _heft_lean_v * 2.0 * HEFT_SPRING.y * HEFT_SPRING.x) * h
		_heft_lean += _heft_lean_v * h

## Krok klipu chodu (ENEMY_POLISH_PLAN.md E4): prędkość stopy w podporze względem bioder na cykl klipu (m szkieletu na cykl; podpora —
## pas 2 cm nad 10. percentylem wysokości stopy, jak char3d.gd `_stride_of`) i środek toru każdej stopy w osi x szkieletu. Klip grany sam
## w pozie spoczynkowej; poza szkieletu wraca na miejsce. Raz na model i klip (`_clip_strides`). [m na cykl, środek x lewej, prawej] albo [].
static var _clip_strides := {}
const STRIDE_SAMPLES := 32
func clip_stride(state := "walk") -> Array:
	if _tree == null or not CharClips.has(state, _cset):
		return []
	var key := "%s|%s|%s" % [kind if model_path == "" else model_path, _cset, CharClips.file_key(state, _cset)]
	if _clip_strides.has(key):
		return _clip_strides[key]
	var keep: Array = []
	for i in _sk.get_bone_count():
		keep.append([_sk.get_bone_pose_position(i), _sk.get_bone_pose_rotation(i)])
	var tr := {"Left": [], "Right": []}
	for k in STRIDE_SAMPLES:
		_sk.reset_bone_poses()
		CharClips.drive(_tree, {state: 1.0}, float(k) / STRIDE_SAMPLES, 0.0, {})
		for side in tr:
			(tr[side] as Array).append(_gp(_b[side + "Foot"]).origin)
	for i in _sk.get_bone_count():
		_sk.set_bone_pose_position(i, keep[i][0])
		_sk.set_bone_pose_rotation(i, keep[i][1])
	var speeds := 0.0
	var n := 0
	var mid := {}
	for side in tr:
		var pts: Array = tr[side]
		var lo_x := INF
		var hi_x := -INF
		var ys: Array = []
		for q: Vector3 in pts:
			ys.append(q.y)
			lo_x = minf(lo_x, q.x)
			hi_x = maxf(hi_x, q.x)
		ys.sort()
		var low: float = ys[STRIDE_SAMPLES / 10]
		mid[side] = (lo_x + hi_x) * 0.5
		for k in STRIDE_SAMPLES:
			var a: Vector3 = pts[k]
			var b: Vector3 = pts[(k + 1) % STRIDE_SAMPLES]
			if a.y <= low + 0.02 and b.y <= low + 0.02:
				speeds += absf(b.x - a.x) * STRIDE_SAMPLES
				n += 1
	_clip_strides[key] = [speeds / n, mid["Left"], mid["Right"]] if n > 0 else []
	return _clip_strides[key]

## Tempo kroku z klipu (ENEMY_POLISH_PLAN.md E4, jak char3d.gd `_step_rate`). SPEC `tempo` = [a, b, c_min, c_max, k_min, k_max]: naturalna
## kadencja c = a + b · v (cykle/s, v w m/s świata) w granicach, a resztę różnicy między prędkością i krokiem klipu (`clip_stride`) bierze
## długość kroku — stopy klipu rozsuwają się wzdłuż ruchu wokół środka toru (`_stride_k` w granicach k, `_spread_foot`); dopiero gdy i to nie
## wystarcza, tempo wychodzi poza naturalne. Droga ciała na cykl = krok klipu × `_stride_k` tej klatki, więc stopa w podporze stoi na ziemi
## przy każdym k. Bez profilu tempa albo klipu: 0 (wtedy `reference × cycle` jak dawniej). Wynik w px na cykl.
const STRIDE_RATE := 6.0                     ## 1/s: jak szybko długość kroku goni docelową (jak char3d.gd)
var _stride_k := 1.0                         ## bieżący mnożnik długości kroku klipu (1 = jak w nagraniu)
var _cycle_px := 0.0                         ## droga ciała na cykl kroku w ostatniej klatce (px; testy: `gait_cycle_px`)
const RUSH_V := 30.0                         ## px/s: szybciej — zamach z szarży jeszcze niesie za graczem (enemy_blind.gd PRESS), nogi dalej biegną
const RUSH_STILL := 0.025                    ## s bez drogi: stanął (`horizontal_speed` to średnia z 0,1 s, a przy 144 kl./s droga ma zera co drugą klatkę)
var _rush_still := 0.0
var _rush_feet := false                      ## stanął: stopy bez resztki pozy biegu
const RUSH_RISE := 28.0                      ## °: o tyle prostuje się w ostatnich 14 px przed graczem
const RUSH_SINK := 5.0                       ## m/s: najszybsze opadanie bioder do wykroku w zamachu z biegu
const RUSH_LIFT_W := 0.35                    ## waga pozy biegu, od której stopa w przenoszeniu jest już na pełnej wysokości
const RUSH_IN := 0.10                        ## s: tułów i ręce z pozy szarży do zamachu
var _rush_on := false                        ## ten zamach zaczął się z biegu
var _rushing := false                        ## zamach z biegu, zanim stanie: nogi z szarży, tułów i ręce z zamachu
var _foot_max := INF                         ## x szkieletu: dalej palce wchodzą w lico ściany (`_feet_off_wall`), więc stojąca stopa od razu się cofa
var _charge_m := 0.0                         ## pół wykroku szarży w m szkieletu (ostatnia szarża; `_charge_step`)
func _clip_cycle_px(speed_px: float, delta: float) -> float:
	var g: Array = _spec.get("tempo", [])
	var sd: Array = clip_stride() if not g.is_empty() and clips_on else []
	if sd.is_empty() or float(sd[0]) < 0.01:
		_stride_k = 1.0
		return 0.0
	if _lurk_w > 0.0:
		var slow: Array = _spec.get("tempo_lurk", g)             # skradanie Stalkera (ST4.3): rzadszy, dłuższy krok
		var mix := []
		for i in g.size():
			mix.append(lerpf(float(g[i]), float(slow[i]), smoothstep(0.0, 1.0, _lurk_w)))
		g = mix
	return _tempo_px(g, float(sd[0]), speed_px, delta)

## Tempo `g` (SPEC `tempo`) dla kroku klipu `stride_m` (m szkieletu na cykl): ustawia `_stride_k` i zwraca drogę ciała na cykl (px).
func _tempo_px(g: Array, stride_m: float, speed_px: float, delta: float) -> float:
	var stride := stride_m * _scale / PX
	var c := clampf(float(g[0]) + float(g[1]) * speed_px * PX, float(g[2]), float(g[3]))
	var k := clampf(speed_px / maxf(c * stride, 0.001), float(g[4]), float(g[5]))
	_stride_k = lerpf(_stride_k, k, 1.0 - exp(-STRIDE_RATE * delta))
	return stride * _stride_k

## Droga ciała na cykl kroku z ostatniej klatki (px) — tempo kroku = prędkość / ta droga.
func gait_cycle_px() -> float:
	return _cycle_px

## Stopa klipu rozsunięta wzdłuż ruchu wokół środka swojego toru o `_stride_k` (tylko udział chodu w mieszance klipów: zapowiedź i cios
## mają własne stopy). `cf` w przestrzeni szkieletu.
func _spread_foot(cf: Transform3D, side: String, share: float) -> Transform3D:
	if absf(_stride_k - 1.0) < 0.001 or share <= 0.0:
		return cf
	var sd := clip_stride()
	if sd.is_empty():
		return cf
	var mid := float(sd[1 if side == "Left" else 2])
	cf.origin.x = mid + (cf.origin.x - mid) * lerpf(1.0, _stride_k, share)
	return cf

## Galop na kostkach (SPEC `gallop`, raport Wolek-AAA A1): ułamki cyklu, w których kończyna stoi na gruncie — [początek, długość].
## Najpierw lewa, potem prawa dłoń (galop poprzeczny, „ta-dam” kostek), potem obie stopy odbijają ciało, na końcu lot bez podparcia.
const GALLOP_LIMBS := {"hL": [0.00, 0.26], "hR": [0.07, 0.26], "fL": [0.45, 0.30], "fR": [0.52, 0.30]}
## Nadgarstek w podporze kostek (ułamek wysokości bioder): pięść z pazurami Wołka sięga ok. 0,7 wysokości bioder pod nadgarstek, więc kostki
## stają na gruncie przy prawie prostej ręce; resztę dociąga `_arm_above_floor` (otoczka dłoni nad podłożem).
const GALLOP_WRIST := 0.52
const GALLOP_CONTACTS := [0.0, 0.45]          ## ułamki cyklu zdarzeń kroku galopu: para dłoni, para stóp (`_fx_step`)

## Tor kończyny w galopie: [przesunięcie wzdłuż ruchu względem środka podparcia (m), uniesienie (m)]. Podpora przesuwa kończynę liniowo
## z prędkością ciała (stoi w świecie), przenoszenie wraca łukiem. `amp` — pół drogi podparcia.
static func _gallop_track(u: float, start: float, span: float, amp: float, lift: float) -> Vector2:
	var v := fposmod(u - start, 1.0)
	if v < span:
		return Vector2(amp * (1.0 - 2.0 * v / span), 0.0)
	var w := (v - span) / (1.0 - span)
	return Vector2(-amp + 2.0 * amp * (0.5 - 0.5 * cos(PI * w)), lift * sin(PI * w))

## Poza galopu (A1): tułów nisko i pochylony do dłoni, rogi w przód, dłonie zaciśnięte w pięści podpierają się kostkami przed barkami,
## stopy odbijają pod biodrami; w locie ciało idzie w górę, przy podporze dłoni przód opada, przy podporze stóp się podnosi.
## Pół drogi podparcia z drogi na cykl, więc kończyna w podporze stoi w świecie przy każdej prędkości i każdym FPS.
func _gallop_params(p: Dictionary, ph: float) -> void:
	var cfg: Dictionary = _spec["gallop"]
	var h := _sk.get_bone_global_rest(_b["Hips"]).origin.y
	var u := fposmod(ph / TAU, 1.0)
	var cycle_m := float(cfg["cycle"]) * PX / _scale
	p["lean"] = float(cfg["lean"]) + 4.0 * cos(TAU * (u - 0.15))
	p["drop"] = 0.13 * h
	p["bob"] = 0.035 * h * cos(2.0 * TAU * (u - 0.40))
	p["hk"] = 0.45
	p["shift"] = 0.04 * h
	p["pelvis_yaw"] = 4.0 * sin(TAU * (u - 0.45))
	p["chest_yaw"] = -5.0 * sin(TAU * (u - 0.05))
	for key in GALLOP_LIMBS:
		var window: Array = GALLOP_LIMBS[key]
		var side := "Right" if String(key).ends_with("R") else "Left"
		var sg := 1.0 if side == "Right" else -1.0
		var amp := float(window[1]) * cycle_m * 0.5
		if String(key).begins_with("f"):
			var t := _gallop_track(u, float(window[0]), float(window[1]), amp, 0.24 * h)
			var foot := _sk.get_bone_global_rest(_b[side + "Foot"]).origin
			var hip := _sk.get_bone_global_rest(_b[side + "UpLeg"]).origin
			p[key] = Vector3(hip.x - foot.x - 0.08 * h + t.x, t.y, 0.0)
		else:
			var t := _gallop_track(u, float(window[0]), float(window[1]), amp, 0.26 * h)
			p[key] = Vector3(_x0 + 0.66 * h + t.x, GALLOP_WRIST * h + t.y, 0.62 * h * sg)
			p["wrist" + ("R" if side == "Right" else "L")] = 10.0 if t.y <= 0.0 else -20.0 * t.y / (0.26 * h)

## Ślepiec po uderzeniu w ścianę (raport Slepiec-AAA L1; `_sp` 4, SPEC `crash`): zegar pozy i wejście w nią w CRASH_IN s — mur zatrzymuje
## ciało od razu, zwykłe przejście wag (BLEND_RATE) rozmywało uderzenie na ćwierć sekundy. Symulacja trzyma go przy murze przez `CRASH_HOLD` s
## (enemy_blind.gd, 0,12), dłużej niż trwa to wejście, więc dłonie leżą na niej na wysokości głowy i barków, zanim ciało się odbije. Stopy z biegu
## puszczają kotwice: przednia zostawała w murze.
const CRASH_IN := 0.10
var _crash_t := 0.0                        ## s od uderzenia; po ogłuszeniu stoi, żeby poza gasła z tego, w czym się skończyła, nie od muru
var _crashed := false
func _crash_step(delta: float) -> void:
	var on := _sp == 4 and not _dead
	if on and not _crashed:
		_crash_t = 0.0
		_crash_x = global_position.x
		_start_blend(CRASH_IN)
		_foot_locks.clear()                    # stopa w drodze (`_foot_ease`) idzie dalej: bez tego przeskakiwała o 3,5 px
		_steps.clear()
		_w.clear()
		_w["stun"] = 1.0
	elif on:
		_crash_t += delta
	_crashed = on

## Lico ściany przed nim (x szkieletu) albo INF: sonda `wall` widoku, do WALL_NEAR px. Sonda zna tylko kafle, więc po uderzeniu w drzwi albo kratę
## lico jest tam, gdzie ciało stanęło (`_crash_x`); dłoń staje wtedy CLAW_LEN przed nim, bo `_arm_off_wall` też widzi tylko kafle.
const WALL_NEAR := 13.0
const CLAW_LEN := 0.26                     ## m modelu od nadgarstka do czubków pazurów
var _crash_x := 0.0
var _wall_tiles := false                   ## lico z sondy (znane przed uderzeniem), nie z miejsca uderzenia
func _wall_face(reach := 0.0) -> float:
	if not is_inside_tree():
		return INF
	var dir := 1.0 if _face >= 0.0 else -1.0
	var px := float(wall.call(dir, 2.0, 20.0, WALL_NEAR)) if wall.is_valid() else WALL_NEAR
	_wall_tiles = px < WALL_NEAR
	if not _wall_tiles:
		if _sp != 4:
			return INF
		px = (EnemyDefs.DEFS[kind]["size"] as Vector2).x * 0.5 + (_crash_x - global_position.x) * dir / PX
	return (_sk.global_transform.affine_inverse() * (global_position + Vector3(dir * px * PX, 0.0, 0.0))).x - (0.0 if _wall_tiles else reach)

## Stopy przed ścianą (SPEC `crash`, tylko szarża i ogłuszenie): wykrok szarży sięga ok. 10 px przed oś ciała, a mur zatrzymuje je po 6 px.
const TOE_LEN := 0.27                      ## m modelu od kostki do czubka pazurów stopy
func _feet_off_wall(p: Dictionary) -> void:
	var face := _wall_face()
	if face == INF:
		return
	_foot_max = face - TOE_LEN
	var w := 1.0 if _wall_tiles else smoothstep(0.0, CRASH_IN, _crash_t)      # za licem drzwi stopa była już przed uderzeniem: wraca, nie przeskakuje
	for side in ["Right", "Left"]:
		var key := "fR" if side == "Right" else "fL"
		var f: Vector3 = p[key]
		f.x = lerpf(f.x, minf(f.x, face - TOE_LEN - _sk.get_bone_global_rest(_b[side + "Foot"]).origin.x), w)
		p[key] = f

## x szkieletu, za którym palce stopy byłyby w nogach ofiary (SPEC `claw_stop`), albo INF: krok szarży sięga dalej niż odstęp, w którym staje, więc
## przednia stopa wychodziła za graczem (raport Slepiec-AAA etap 3, runda 1 krytyka).
func _prey_foot_max() -> float:
	if not _spec.has("claw_stop") or not is_finite(_prey) or _dead or signf(_prey) != (1.0 if _face >= 0.0 else -1.0):
		return INF
	var front := global_position + Vector3(signf(_prey) * maxf(absf(_prey) - PREY_HALF, 0.0) * PX, 0.0, 0.0)
	return (_sk.global_transform.affine_inverse() * front).x - TOE_LEN

func _feet_off_prey(p: Dictionary) -> void:
	var most := _prey_foot_max()
	if most == INF:
		return
	for side in ["Right", "Left"]:
		var key := "fR" if side == "Right" else "fL"
		var f: Vector3 = p[key]
		f.x = minf(f.x, most - _sk.get_bone_global_rest(_b[side + "Foot"]).origin.x)
		p[key] = f

## Fazy: 0–0,1 s rozpłaszczony na murze (dłonie na ścianie, czaszka odrzucona), do 0,35 s zatacza się w tył, potem trzyma się za czaszkę
## na ugiętych nogach i kiwa, w ostatnich 0,2 s opuszcza dłonie i otrząsa głowę. Dłonie idą do lica muru także, gdy ciało już się odbija
## (`_arm_off_wall` zatrzymuje pazury na nim).
func _crash_pose(p: Dictionary) -> void:
	var t := _crash_t
	var dur := float((EnemyDefs.DEFS[kind].get("lunge", {}) as Dictionary).get("crash", 0.9))
	var off := smoothstep(0.12, 0.30, t)                       # odkleja się od muru
	var face := _wall_face(CLAW_LEN)
	var held := smoothstep(0.16, 0.40, t) * (1.0 - smoothstep(dur - 0.22, dur - 0.04, t))
	var dz := sin(t * 7.5)
	p["lean"] = lerpf(lerpf(-10.0, -20.0, smoothstep(0.0, 0.18, t)), 16.0 + 5.0 * dz, smoothstep(0.18, 0.46, t))
	p["drop"] = lerpf(0.02, 0.20, smoothstep(0.05, 0.42, t))
	p["bob"] = 0.012 * sin(t * 15.0)
	p["hk"] = 0.0
	p["nod"] = lerpf(-30.0, 26.0, smoothstep(0.08, 0.42, t))
	p["head_roll"] = 14.0 * dz * smoothstep(0.3, 0.5, t) + 16.0 * sin((t - dur + 0.24) * 46.0) * smoothstep(dur - 0.26, dur - 0.18, t)
	p["roll"] = 5.0 * dz * off
	p["fR"] = Vector3(lerpf(0.10, 0.24, off), 0.0, 0.02)
	p["fL"] = Vector3(lerpf(-0.16, -0.26, off), 0.0, -0.02)
	var head := _sk.get_bone_global_rest(_b["Head"]).origin
	for side in ["Right", "Left"]:
		var sg := 1.0 if side == "Right" else -1.0
		var wall_h := Vector3(face if face < INF else _x0 + 0.30, head.y * (0.85 if side == "Right" else 0.76), 0.30 * sg)
		var low := Vector3(_x0 + 0.14 + 0.05 * dz * sg, head.y * 0.52, 0.34 * sg)
		var skull := Vector3(_x0 + 0.28, head.y * 0.95 - float(p["drop"]), 0.24 * sg)
		var h := wall_h.lerp(low, off).lerp(skull, held)
		p["hR" if side == "Right" else "hL"] = h
		p["elbowR" if side == "Right" else "elbowL"] = Vector3(0.15, -0.6, 0.75 * sg) * held

## Staje w zamachu: stopa, która niesie ciężar, zostaje, gdzie stała, a ta w powietrzu dochodzi do postawy krokiem z miejsca, w którym była.
## Podporowa dostawia się dopiero potem, zwykłym krokiem (`one_step`): gdy obie szły naraz, przez 10 klatek wisiał nad ziemią.
func _rush_stop() -> void:
	_rush_feet = true
	if not _foot_world.has("Right") or not _foot_world.has("Left"):
		return
	var swing := ""
	if _foot_locks.has("Right") != _foot_locks.has("Left"):
		swing = "Left" if _foot_locks.has("Right") else "Right"
	elif not _foot_locks.has("Right"):
		var stand: String = _blind.landing() if _blind != null else "Left" if (_foot_world["Right"] as Vector3).y > (_foot_world["Left"] as Vector3).y else "Right"
		swing = "Left" if stand == "Right" else "Right"
		_land_foot(stand)
	if swing != "":
		_steps[swing] = [_foot_world[swing], 0.0, 0.4 * (float(_leg_len[swing][0]) + float(_leg_len[swing][1])), 2.0]
		_foot_ease.erase(swing)

## Stanął w locie między krokami: noga, która miała wylądować, ląduje pod sobą, najdalej LAND_REACH przed biodrami albo za nimi. Kotwica w powietrzu
## przeskakiwała na ziemię w postawie o 6–9 px w jednej klatce.
const LAND_T := 0.05                         ## s
const LAND_REACH := 0.45                     ## ułamek długości nogi
var _land := {}                              ## strona → [m od kotwicy w świecie, s]
func _land_foot(side: String) -> void:
	var g := _sk.global_transform
	var at: Vector3 = g.affine_inverse() * (_foot_world[side] as Vector3)
	var hip := _gp(_b[side + "UpLeg"]).origin.x
	var reach := LAND_REACH * (float(_leg_len[side][0]) + float(_leg_len[side][1]))
	var down := g * Vector3(minf(clampf(at.x, hip - reach, hip + reach), _prey_foot_max()), _ground_y(side), at.z)
	_land[side] = [(_foot_world[side] as Vector3) - down, 0.0]
	_foot_locks[side] = down
	_steps.erase(side)
	_foot_ease.erase(side)

## Wyhamował szarżę: zaparta noga stoi, a tylna, niesiona w hamowaniu, dostawia się krokiem; zaparta wraca do postawy dopiero po niej (`one_step`).
const SKID_STEP := 0.05                      ## s: tyle kroku ma już za sobą, bo stopa jest w powietrzu; pełny wisiał 0,2 s nad ziemią
## `_skid_rest`: po zatrzymaniu gra podaje jeszcze 2–3 klatki marszu. Klip chodu zdążył wejść w cel dostawianej nogi i zaraz z niego znikał (`_halt`), więc
## stopa przeskakiwała w jednej klatce o 1,9 px (runda 3 krytyka etapu 3).
var _skidded := false
var _skid_rest := false
func _skid_stop(on: bool) -> void:
	if _skidded and not on and not _dead and not _airborne and _sp == 0 and _foot_world.has("Right") and _foot_world.has("Left"):
		var lead: String = _blind.lead
		var back := "Left" if lead == "Right" else "Right"
		if not _foot_locks.has(lead):
			_land_foot(lead)
		_rush_feet = true
		_steps[back] = [_foot_world[back], SKID_STEP, 0.4 * (float(_leg_len[back][0]) + float(_leg_len[back][1])), 0.3]
		_foot_locks.erase(back)
		_foot_ease.erase(back)
		_skid_rest = true
	_skidded = on

## Znów rusza w tym samym zamachu, bo gracz właśnie odszedł: bieg zaczyna się od fazy, w której stopa bardziej z tyłu stoi tam, gdzie stoi, więc
## odpycha się nią, a druga od razu idzie w przód. Bez tego sunął za graczem w postawie, a stopy przeskakiwały po ziemi o 5 px.
func _rush_go() -> void:
	_rush_feet = false
	var step := _charge_step("run")
	var push := ""
	var at := INF
	for side: String in ["Right", "Left"]:
		var x := _gp(_b[side + "Foot"]).origin.x - _sk.get_bone_global_rest(_b[side + "UpLeg"]).origin.x
		if _foot_locks.has(side) and x < at:
			push = side
			at = x
	if push == "" or step <= 0.0:
		return
	_phase = _blind.run_start(step, push)

## Podsłuchacz czuwa na stojąco (SPEC `watch_roll`): głowa przechylona, bliższe kamerze ucho wyżej i unosi się z oddechem, bliższa dłoń zawisa
## przed piersią. `_face` przechodzi płynnie przez zwrot, więc strony zamieniają się w obrocie, a obraz jest ten sam w lewo i w prawo.
## Zapowiedź przejmuje klip (`_authored_biped`).
const WATCH_HAND := Vector3(0.17, 0.27, -0.06)      ## m modelu: przesunięcie zawieszonej dłoni (przód, góra, do osi ciała)
func _watch_pose(p: Dictionary, ph: float) -> void:
	p["head_roll"] = -(float(_spec["watch_roll"]) + 3.0 * sin(ph - 0.55)) * _face
	p["lean"] = float(p["lean"]) + 3.5 + 1.2 * sin(ph)
	for side: String in ["hR", "hL"]:
		var sg := 1.0 if side == "hR" else -1.0
		var near := clampf(0.5 + 0.5 * sg * _face, 0.0, 1.0)
		var up := WATCH_HAND + Vector3(0.0, 0.015 * sin(ph - 0.9), 0.0)
		p[side] = (p[side] as Vector3) + Vector3(up.x, up.y, up.z * sg) * near

## Szarża z liniową podporą (`charge` w `_biped_params`): pół wykroku stopy w m szkieletu albo 0 (nie szarżuje). Wołek i Rzeźnik (`body_motion`
## + `stun`, `_sp` 2): droga ciała na cykl = prędkość rodzaju z DEFS (jak dawny cykl 1,0), najwyżej 0,9 długości nogi. Ślepiec w szarży
## (`Ai.LUNGE` wysyła „run”; SPEC `lunge_pose` = ułamek długości nogi): krok z budowy ciała, nie z prędkości — przy 168 px/s klip chodu
## musiałby iść ok. 9 kroków na sekundę. Ta sama wartość wyznacza tempo (`pose`) i tor stopy, więc stopa w podporze stoi.
func _charge_step(anim: String) -> float:
	if _dead or not _leg_len.has("Right") or not _leg_len.has("Left"):
		return 0.0
	var legs := minf(float(_leg_len["Right"][0]) + float(_leg_len["Right"][1]), float(_leg_len["Left"][0]) + float(_leg_len["Left"][1]))
	if _sp == 2 and bool(_spec.get("body_motion", false)) and bool(_spec.get("stun", false)):
		return minf(float(EnemyDefs.DEFS[kind].speed) * PX / (4.0 * _scale), legs * 0.9)      # Rzeźnik v2: krótkie nogi (0,39 wzrostu) potrzebują 0,88
	if anim == "run" and _spec.has("lunge_pose"):
		return legs * float(_spec["lunge_pose"])
	return 0.0

var _feet_was := {}
func _pose_biped(anim: String, delta: float) -> void:
	if _blind != null:
		for side: String in ["Right", "Left"]:
			_feet_was[side] = _gp(_b[side + "Foot"]).origin
	_sk.reset_bone_poses()
	if _skipped and not _dead:
		_blade_was = Vector3.ZERO
		_blade_side = Vector3.ZERO
		_blade_turn = 0.0
		_w.clear()                                    # wejście w kadr (sfera cięcia ma zapas ok. 40 px): od razu bieżąca poza, bez starych kotwic
		_steps.clear()
		_foot_ease.clear()
		_foot_locks.clear()
		_hip_lower = 0.0
	if _wake_start:
		_wake_start = false
		_start_blend()                                # pierwsza klatka wstawania z ostatniej klatki snu
		_w.clear()                                    # wstaje choreografią `_wake_pose` do postawy, nie wagami z pozy snu (E3)
		_foot_locks.clear()
		_steps.clear()
		_foot_ease.clear()
	_skipped = false
	var skid_from := {}                               # stopy z poprzedniej klatki (Ślepiec w hamowaniu)
	if _blind != null and _blind.mind == BlindMotion.Mind.SKID:
		skid_from = _feet_was
	var key := "walk" if anim == "run" else anim
	if not ["idle", "walk", "windup", "sleep", "air", "stun", "charge", "skid"].has(key):
		key = "idle"                                  # nazwa spoza zestawu (np. sprite bossa) — stoi
	if _act != null and not _dead:
		key = "idle"                                  # krawędź (ST2.5): klip chodu gaśnie, pozę niesie `_climb_pose`
	elif _airborne and not _dead:
		key = "air"                                   # skok / spadanie: poza lotu
	elif _sp == 4 and not _dead and (_spec.get("stun", false) or _spec.get("crash", false)):
		key = "stun"                                  # oszołomiony po uderzeniu szarżą
	elif _sp == 2 and not _dead and _spec.get("stun", false):
		key = "charge"                                # szarża: tułów nisko, ręce odrzucone, długie kroki
	elif _sp == 5 and not _dead and _spec.get("stun", false):
		key = "skid"                                  # hamowanie po szarży: odchylony, zaparty, pięści orzą grunt (stan 5, Wołek)
	elif _blind != null and not _dead and anim == "run" and _blind.mind == BlindMotion.Mind.SKID:
		key = "skid"                                  # koniec szarży: zapiera się i hamuje (raport Slepiec-AAA A3)
	elif anim == "run" and not _dead and _spec.has("lunge_pose"):
		key = "charge"                                # Ślepiec w szarży `Ai.LUNGE`: pochylony, pazury przed sobą, długi krok (E4)
	elif _blind != null and not _dead and key == "walk" and _blind.coil > 0.0 and _blind.mind == BlindMotion.Mind.COIL:
		key = "idle"                                  # zapowiedź szarży zaczęta w marszu: krok gaśnie od razu, nie po wyhamowaniu
	elif _skid_rest and key == "walk":
		key = "idle"                                  # wyhamował i już stoi, a gra jeszcze przez kilka klatek podaje marsz: bez klipu chodu (`_skid_stop`)
	if _spec.has("stand"):
		if key == "walk" and _gait_w < 0.06:              # po samym zwrocie (0,3 s) marsz jeszcze nie zgasł do zera
			_phase = _start_phase(_phase)
		_halt_step(key)
	if _blind != null and (key == "skid" or _skidded):
		_skid_stop(key == "skid")
	if _w.is_empty():
		_w[key] = 1.0
	# wagi póz bazowych dążą do 1 dla bieżącej animacji (płynne przejścia idle ↔ chód ↔ zapowiedź ↔ sen)
	var kk := 1.0 - exp(-BLEND_RATE * (_blind.haste() if _blind != null else 1.0) * delta)
	var sum := 0.0
	for n in ["idle", "walk", "windup", "sleep", "air", "stun", "charge", "skid"]:
		var cur := float(_w.get(n, 0.0))
		_w[n] = lerpf(cur, 1.0 if n == key else 0.0, kk)
		sum += float(_w[n])
	_gait_w = (float(_w["walk"]) + float(_w["charge"])) / maxf(sum, 0.0001)
	# klipy: drzewo ustawia biodra, tułów i nogi (chód wg fazy kroku; zapowiedź i cios — klip ataku); stopy, kolana i dłonie z klipu
	# zapamiętujemy jako cele IK
	var has_clip := _tree != null and clips_on and CharClips.has("walk", _cset)
	_ck = move_toward(_ck, 1.0 if (has_clip and not _dead) else 0.0, delta * 8.0)
	if key == "windup":
		_windup_t += delta
	elif float(_w["windup"]) < 0.01 * sum:
		_windup_t = 0.0
	var w_att := 0.0                                              # cios: klip przejmuje pozę na czas ciosu (szybko wchodzi, miękko wraca)
	if _catt and _clip == "attack" and not _dead:
		var ua := _clip_t / clip_duration("attack")
		w_att = smoothstep(0.0, 0.12, ua) * (1.0 - smoothstep(0.8, 1.0, ua)) * _ck
		_cprog["attack"] = ua
	var w_walk := float(_w["walk"]) / maxf(sum, 0.0001) * _ck * (1.0 - w_att)
	var w_wind := (float(_w["windup"]) / maxf(sum, 0.0001) * _ck * (1.0 - w_att)) if _catt else 0.0
	_cw.clear()
	if w_walk > 0.002:
		_cw["walk"] = w_walk
	if w_wind > 0.002:
		_cw["windup"] = w_wind
		_cprog["windup"] = _windup_t
	if w_att > 0.002:
		_cw["attack"] = w_att
	_cwalk = 0.0
	_cwalk_raw = 0.0
	_carm = 0.0
	_crise = 0.0
	if not _cw.is_empty():
		_cwalk = w_walk + w_wind + w_att
		_cwalk_raw = _cwalk
		_carm = w_wind + w_att
		CharClips.drive(_tree, _cw, _phase / TAU, _t, _cprog)
		for side in ["Left", "Right"]:
			var cf := _spread_foot(_gp(_b[side + "Foot"]), side, w_walk / maxf(_cwalk, 0.0001))      # krok klipu × `_stride_k` (E4)
			_cfoot[side] = cf
			_cknee[side] = _gp(_b[side + "Leg"]).origin - (_gp(_b[side + "UpLeg"]).origin + cf.origin) * 0.5
			_chand[side] = _gp(_b[side + "Hand"]).origin
		_chips = _gp(_b["Hips"]).origin - _sk.get_bone_global_rest(_b["Hips"]).origin
		_crise = CharClips.param("walk", "rise", 0.0, _cset) * _sk.get_bone_global_rest(_b["Hips"]).origin.y * w_walk
	var p := {}
	var acc := 0.0
	var run_y := Vector2.ZERO                         # uniesienie stóp w biegu Ślepca, zanim jego poza przeważy (pierwszy krok szorował po ziemi)
	for n in ["idle", "walk", "windup", "sleep", "air", "stun", "charge", "skid"]:
		var w := float(_w[n]) / maxf(sum, 0.0001)
		if w < 0.004:
			continue
		var bp := _biped_params(n)
		if n == "charge" and key == n and _blind != null:
			run_y = Vector2((bp["fR"] as Vector3).y, (bp["fL"] as Vector3).y) * smoothstep(0.0, RUSH_LIFT_W, w)
		if n == "windup" and _catt and _ck > 0.0:
			bp = _mix_p(bp, _biped_params("idle"), _ck)       # zapowiedź z klipu: z profilu zostaje zwykła postawa, ruch niesie klip
		if p.is_empty():
			p = bp
			acc = w
		else:
			acc += w
			p = _mix_p(p, bp, w / acc)
	if p.is_empty():
		p = _biped_params("idle")
	if run_y != Vector2.ZERO:
		p["fR"].y = maxf(p["fR"].y, run_y.x)
		p["fL"].y = maxf(p["fL"].y, run_y.y)
	if _rush_feet:
		# stanął w zamachu: stopy dochodzą krokiem do postawy (`_rush_stop`); mieszanka z wygasającą pozą biegu sunęła je po ziemi
		var stand := _biped_params("idle")
		p["fR"] = stand["fR"]
		p["fL"] = stand["fL"]
		_rush_feet = float(_w["charge"]) + float(_w["skid"]) > 0.004 * sum and anim != "run"
	if key == "skid" and not skid_from.is_empty():
		_blind.skid_feet(p, skid_from, delta)
	if not _dead and not _motion_values.is_empty():
		p = _authored_biped(p)
		# gest bez kanałów stóp (Kapłan: ritual, summon, bless) w marszu nie zatrzymuje kroku: stopy dalej z klipu chodu, a gest niesie
		# tułów i dłonie — do 1.7.890 stopy stawały w spoczynku, ciało jechało dalej i kotwice zrywały się co krok (10–17 cm w klatce)
		var mk := _motion_weight
		if not (_motion_values.has("fR") or _motion_values.has("fL")) and _cwalk_raw > 0.0:
			mk *= 1.0 - clampf(w_walk / _cwalk_raw, 0.0, 1.0)
		elif _spec.has("run_through"):
			mk *= 1.0 - _gait_w                    # Mimik po przemianie od razu biegnie: nogi robią kroki, gdy ręce kończą jeszcze chwyt
		_cwalk *= 1.0 - mk
		_cfoot_k = 1.0 - mk
		_chand_k = 1.0 - _motion_weight
	else:
		_cfoot_k = 1.0
		_chand_k = 1.0
	# `hunch` (°) i `crouch` (m modelu) z profilu (A6e): stały garb i ugięte kolana dla modeli wyprostowanych w spoczynku — Ślepiec z Tripo
	# miał garb ok. 21° i ugięte nogi w samej siatce, a model z Meshy stoi prosto. Po zapowiedzi z `motion.tres` (ta nadpisuje pochylenie),
	# poza snem (poza snu ma własny przysiad i mieści się w hitboxie).
	var prof: Dictionary = _spec.get("prof", {})
	if not _dead and prof.has("hunch"):
		var awake := 1.0 - float(_w["sleep"]) / maxf(sum, 0.0001)
		p["lean"] = float(p["lean"]) + float(prof["hunch"]) * awake
		p["drop"] = float(p["drop"]) + float(prof.get("crouch", 0.0)) * awake
	if not _dead and _landing_t < Motion.recovery("landing"):
		var landing := Motion.sample("landing", _landing_t)
		p["drop"] = float(p["drop"]) + float(landing.get("drop", 0.0)) * _landing_strength
		p["lean"] = float(p["lean"]) + float(landing.get("lean", 0.0)) * _landing_strength
		# Tułów amortyzuje i wygasza lot, ale stopy mają kontakt już w klatce lądowania.
		p["fR"].y = 0.0
		p["fL"].y = 0.0
	if not _dead and _heft_lean != 0.0:
		p["lean"] = float(p["lean"]) + _heft_lean * (1.0 - float(_w["sleep"]) / maxf(sum, 0.0001))
	if not _dead and _act != null:
		_climb_pose(p)
	if not _dead and _spec.has("react"):
		_react_pose(p)
	if _lurk_w > 0.0 and not _dead:
		_lurk_pose(p)
	if not _dead and _wake_t < float((_spec.get("wake", {}) as Dictionary).get("dur", 0.0)):
		p = _wake_pose(p)
	var hears := 0.0
	if _blind != null and not _dead:
		hears = clampf((float(_w["idle"]) + float(_w["walk"])) / maxf(sum, 0.0001), 0.0, 1.0) * (1.0 - w_att)
		_blind.body(p, hears, float(_w["sleep"]) / maxf(sum, 0.0001) * (1.0 - w_att))
	if not _dead and _face_chest != _face:
		p["chest_yaw"] = float(p["chest_yaw"]) + rad_to_deg(_turn_lead_yaw(_face_chest))      # barki przed biodrami w zwrocie (E4)
	if not _dead and not _xf_from.is_empty() and _xf_t < _xf_len:
		var at := [p["shift"], p["drop"], p["bob"]]
		p = _blend_from(_xf_from, p, smoothstep(0.0, _xf_len, _xf_t))
		if _act != null:
			p["shift"] = at[0]                          # biodra wchodzą w ruch po krawędzi z rozpędem (`_climb_settle`), nie z migawki
			p["drop"] = at[1]
			p["bob"] = at[2]
	_xf_t += delta
	if _rushing:
		var legs := _biped_params("charge")                   # zamach z szarży, zanim stanie: nogi dalej biegną
		p["fR"] = legs["fR"]
		p["fL"] = legs["fL"]
		_cfoot_k = 0.0
	_foot_max = INF
	if not _dead and _spec.get("crash", false) and (_sp == 4 or float(_w.get("charge", 0.0)) > 0.01):
		_feet_off_wall(p)
	if _rushing or key == "charge":
		_feet_off_prey(p)
	_last_p = p.duplicate()
	var tilt := 0.0
	var lift := 0.0
	var amp := float(_spec.get("clip_amp", 1.0))
	var hx := _x0
	if _dead:
		var dd := _death_dur()
		var u := clampf(_dead_t / dd, 0.0, 1.0)
		var dk: Dictionary = _spec.get("death", {"dir": -1.0, "lean": 32.0, "tilt": 84.0})
		if _death_dir < 0.0 and float(dk.get("dir", -1.0)) > 0.0:
			dk = dk.merged(DEATH_PRONE, true)                                          # kula z tyłu albo rozpęd (die): na twarz zamiast na plecy
		var dir := float(dk.get("dir", -1.0))                                          # −1: upadek twarzą w przód, +1: na plecy
		var dlean := float(dk.get("lean", 32.0)) + _death_var.x
		if not _dead_from.is_empty():
			p = _dead_from.duplicate()
		if _dead_spring != Vector4.ZERO and _dead_t < DEATH_SPRING_T:
			_apply_hit_spring(p, _dead_spring * (1.0 - smoothstep(0.0, DEATH_SPRING_T, _dead_t)))
		var jerk := smoothstep(0.0, 0.14, u) * (1.0 - smoothstep(0.14, 0.34, u))     # szarpnięcie od trafienia: z przodu w tył, z tyłu w przód
		var knees_end := float(dk.get("knees", 0.55 if kind == "kaplan" else 0.48))
		var buckle := smoothstep(0.16, 0.60 if kind == "mimik" else knees_end, u)
		# z przodu (i ze strony nieznanej) tułów odskakuje do −16° jak dotąd; z tyłu — 16° w przód od bieżącego pochylenia (garbaty Ślepiec
		# stoi pochylony bardziej niż 16°, więc cel bezwzględny prostował go w tył mimo kuli w plecy)
		var jerk_to := -16.0 if _death_rel >= 0.0 else maxf(float(p["lean"]), 0.0) + 16.0
		p["lean"] = lerp(p["lean"], jerk_to, jerk) + dlean * buckle
		# Ugięte nogi nie prostują się tuż przed upadkiem. Środek ciężkości
		# schodzi już w trakcie reakcji tułowia.
		# Mimik wychodzi z głębokiego przykurczu. Najpierw rozluźnij biodra, zanim ugną się kolana.
		var release := jerk if kind == "mimik" else 0.5 * buckle
		p["drop"] = float(p["drop"]) * (1.0 - release) + (0.50 if kind == "kaplan" else 0.40) * buckle
		p["bob"] = 0.0
		var limp := 0.3 + 0.7 * buckle
		var hand_goal := Vector3(hx + 0.34 * limp, 0.95 - 0.55 * buckle, 0.55)
		if dk.has("hands"):
			# ręce rozrzucone (x od bioder, wysokość, rozstaw): opuszczone pod klatkę podpierały po przewrocie zwłoki jak przy pompce
			var hands: Array = dk["hands"]
			hand_goal = Vector3(hx + float(hands[0]), float(hands[1]), float(hands[2]))
		var goal_r := hand_goal
		var goal_l := hand_goal * Vector3(1.0, 1.0, -1.0)
		if dk.has("hand_near"):
			# ręka od strony kamery leży na skos w przód: rozrzucona w bok wychodziła 1,3 m przed krawędź gruntu i wisiała na przekroju
			var n: Array = dk["hand_near"]
			if _face_goal >= 0.0:
				goal_r = Vector3(hx + float(n[0]), float(n[1]), float(n[2]))
			else:
				goal_l = Vector3(hx + float(n[0]), float(n[1]), -float(n[2]))
		p["hR"] = (p["hR"] as Vector3).lerp(goal_r, buckle * 0.9 + jerk * 0.3)
		p["hL"] = (p["hL"] as Vector3).lerp(goal_l, buckle * 0.9 + jerk * 0.3)
		# Stopy (x prawej i lewej) i przesunięcie bioder w ugięciu. Biodra kończą upadek mniej więcej tak wysoko, jak daleko leżą od
		# stopy po stronie upadku, więc na plecy obie stopy idą przed biodra (pośladki ku piętom), a na twarz — za biodra (klęk).
		# Krok w tył przy upadku na plecy zostawiał stopę ok. 0,5 m za biodrami i zwłoki leżały oparte na złożonej nodze.
		var back := dir > 0.0 and bool(_spec.get("death_floor", false))
		var feet: Array = dk.get("feet", [0.20, 0.12] if back else [0.16, -0.20])
		p["fR"] = (p["fR"] as Vector3).lerp(Vector3(float(feet[0]), 0.0, 0.0), buckle)
		p["fL"] = (p["fL"] as Vector3).lerp(Vector3(float(feet[1]), 0.0, 0.0), buckle)
		if dk.has("kpole"):
			# upadek na kolana (przegląd Kapłana E7): kolana w przód i w dół, stopy za biodrami — klęka, zanim przewróci się na plecy
			p["kpole"] = (p["kpole"] as Vector3).lerp(dk["kpole"], buckle)
		if back or dk.has("shift"):
			p["shift"] = lerp(float(p["shift"]), float(dk.get("shift", -0.10)), buckle)
		var start := float(dk.get("start", 0.32 if kind == "kaplan" else (0.17 if kind == "slepiec" else 0.25)))
		var contact := _body_contact_phase()
		# Przyspieszenie w trakcie przewrotu, krótka kompresja na końcu.
		var topple := clampf((u - start) / (contact - start), 0.0, 1.0)
		topple = smoothstep(0.0, 1.0, topple) * 0.72 + topple * 0.28
		if _land_t > 0.0:
			topple = smoothstep(0.0, _land_t + 0.15, _dead_t)
		var twist := 16.0 if kind == "mimik" else (12.0 if kind == "rzeznik" else 7.0)
		p["roll"] = float(p["roll"]) + _death_side * twist * sin(PI * topple)
		p["sway"] = float(p["sway"]) + _death_side * 0.09 * buckle
		if back:
			# Po kontakcie biodra jedna noga prostuje się przed drugą. W układzie
			# leżącego modelu o wysokości pięty decyduje głównie lokalne X.
			var settle := smoothstep(contact - 0.12, contact + 0.15, u)
			p["drop"] = lerpf(float(p["drop"]), 0.015, settle)
			p["shift"] = lerpf(float(p["shift"]), 0.0, settle)
			for side: String in ["R", "L"]:
				var lead := (side == "R") == (_death_side > 0.0)
				var relax := smoothstep(contact - (0.18 if lead else 0.09), contact + (0.12 if lead else 0.22), u)
				var foot := "f" + side
				var hand := "h" + side
				p[foot] = (p[foot] as Vector3).lerp(Vector3(-0.04 if lead else 0.035, 0.0, 0.0), relax)
				p[hand] = (p[hand] as Vector3).lerp(Vector3(hx - 0.12, 0.59 if lead else 0.83, 0.65 if side == "R" else -0.65), relax)
			p["lean"] = lerpf(float(p["lean"]), -3.0, settle)
		elif kind == "wolek" or kind == "rzeznik":
			var brace := sin(PI * topple)
			# bliska ręka z bronią omija udo łukiem od strony kamery i dopiero na końcu kładzie się na skos
			var arc := float(dk["hand_near"][3]) if dk.has("hand_near") and _face_goal >= 0.0 else -0.12
			p["hR"] = (p["hR"] as Vector3) + Vector3(0.12, -0.24, arc) * brace
			p["hL"] = (p["hL"] as Vector3) + Vector3(-0.08, -0.11, 0.04) * brace                                         # przewraca się
		if dk.has("straighten"):
			# leżący na brzuchu ma proste nogi: sztywno obrócony przysiad zadzierał biodra i stopy nad ziemię
			# (Rzeźnik ma ugięte kolana już w spoczynku: biodra idą do pełnego zasięgu nogi, stopy pod biodra).
			var straight := float(dk["straighten"]) * smoothstep(0.52, 1.0, topple)
			for side in ["Right", "Left"]:
				var hip := _sk.get_bone_global_rest(_b[side + "UpLeg"]).origin
				var foot := _sk.get_bone_global_rest(_b[side + "Foot"]).origin
				var reach: float = (_leg_len[side][0] + _leg_len[side][1]) * 0.995
				var foot_key := "fR" if side == "Right" else "fL"
				p[foot_key] = (p[foot_key] as Vector3).lerp(Vector3(hip.x + float(p["shift"]) - foot.x, 0.0, 0.0), straight)
				if side == "Right":
					p["drop"] = lerp(float(p["drop"]), -maxf(reach - (hip.y - foot.y), 0.0), straight)
			p["toe"] = deg_to_rad(float(dk.get("toe", 70.0))) * straight                     # stopy wyprostowane: palce nie wbijają się w ziemię
		tilt = deg_to_rad(minf(float(dk.get("tilt", 84.0)) + _death_var.y, 90.0)) * dir * topple * topple
		var elapsed := _dead_t - (_land_t + 0.15 if _land_t > 0.0 else contact * dd)
		if elapsed > 0.0:
			tilt -= dir * deg_to_rad(3.2 if back else 2.0) * sin(PI * clampf(elapsed / 0.16, 0.0, 1.0))
		if not _spec.get("death_floor", false):
			lift = 0.22 * absf(sin(tilt))                                          # z podparciem otoczką wysokość ustala `_hull_penetration`
		_sink(_dead_t - _settle_t())
	elif _clip == "hit":
		var u := _clip_t / clip_duration("hit")
		var k := sin(PI * minf(u * 1.35, 1.0)) * (1.0 - u) * amp
		p["lean"] = float(p["lean"]) - 14.0 * k
		p["drop"] = float(p["drop"]) + 0.05 * k
		p["hk"] = 0.8 - 0.9 * k
		p["hR"] = (p["hR"] as Vector3) + Vector3(-0.16 * k, 0.10 * k, 0.0)
		p["hL"] = (p["hL"] as Vector3) + Vector3(-0.16 * k, 0.10 * k, 0.0)
	elif _clip == "attack" and _motion_weight < 0.001:
		var u := _clip_t / clip_duration("attack")
		var s_in := smoothstep(0.0, 0.26, u)
		var w := s_in * (1.0 - smoothstep(0.34, 1.0, u))                               # uderzenie szybko, powrót miękko
		if _catt:
			w *= 1.0 - _ck                                                             # cios z klipu: poza z kodu tylko, gdy klip wygasł
		var hy2 := float((_spec.get("prof", {}) as Dictionary).get("hy", 0.62))
		var ak := String(_spec.get("attack_kind", "smash"))
		# lean, drop, x ręki, wysokość ręki, rozstaw rąk (ułamek hy), stopa prawa, stopa lewa, głowa
		var A: Dictionary = {
			"cleave": [18.0, 0.10, 0.12, 1.15, 0.70, 0.14, -0.10, 0.8],
			"smash": [26.0, 0.16, 0.80, 0.45, 0.45, 0.20, -0.14, 0.8],
			"claw": [20.0, 0.10, 0.78, 1.10, 0.90, 0.22, -0.10, 0.8],
			"scream": [-26.0, 0.0, 0.25, 1.72, 0.90, 0.06, -0.06, 1.1],
			"grab": [16.0, 0.08, 0.95, 1.18, 0.40, 0.24, -0.12, 0.8],
		}
		var a: Array = A.get(ak, A["smash"])
		p["lean"] = lerp(float(p["lean"]), float(a[0]), w)
		p["drop"] = lerp(float(p["drop"]), float(a[1]), w)
		p["hR"] = (p["hR"] as Vector3).lerp(Vector3(_x0 + float(a[2]), float(a[3]), hy2 * float(a[4])), w)
		p["hL"] = (p["hL"] as Vector3).lerp(Vector3(_x0 + float(a[2]), float(a[3]), -hy2 * float(a[4])), w)
		if ak == "cleave":
			p["hR"] = (p["hR"] as Vector3).lerp(Vector3(_x0 + 0.85, 0.85, hy2 * 0.7), w)
		p["fR"] = (p["fR"] as Vector3).lerp(Vector3(float(a[5]), 0.0, 0.0), w * 0.8)
		p["fL"] = (p["fL"] as Vector3).lerp(Vector3(float(a[6]), 0.0, 0.0), w * 0.8)
		p["hk"] = lerp(float(p["hk"]), float(a[7]), w)
	if not _dead and _hr_x != Vector4.ZERO:
		_apply_hit_spring(p, _hr_x)
	if not _dead:
		_sink_y = 0.0
	_tilt.basis = Basis(Vector3.BACK, tilt)
	_tilt.position = Vector3(0.0, lift, 0.0)
	if _carry_gun != null and _disguise_w > 0.001 and not _dead:
		# przebrany Mimik (MIMIC_PLAN.md M1): obie dłonie na broni opuszczonej lufą w dół — jak gracz, ale nigdy nie celuje
		var cw := _disguise_w * (1.0 - _air_w)
		p["hR"] = (p["hR"] as Vector3).lerp(Vector3(_x0 + CARRY_R.x, CARRY_R.y, CARRY_R.z), cw)
		p["hL"] = (p["hL"] as Vector3).lerp(Vector3(_x0 + CARRY_L.x, CARRY_L.y, CARRY_L.z), cw)
	if _hold_w > 0.001 and not _dead:
		_hold_pose(p)
	if _morph_w > 0.0 and not _dead:
		p["shift"] = float(p["shift"]) - MORPH_BACK / _scale * _morph_w
	_squeeze_pose(p)
	_curl_claws(delta, float(_w["walk"]) / maxf(sum, 0.0001), float(_w["windup"]) / maxf(sum, 0.0001), 1.0 if _clip == "attack" else 0.0,
			float(_w["sleep"]) / maxf(sum, 0.0001))
	_apply_biped(p)
	if not _dead and _spec.get("climbs", false):
		_climb_track()
	if _dead:
		var phase := clampf(_dead_t / _death_dur(), 0.0, 1.0)
		var delay := 0.76 if kind == "podsluchacz" else 0.65
		var turn := smoothstep(delay, 1.0, phase)
		_rot_world(_b["Neck"], Vector3.UP, deg_to_rad(13.0) * _death_side * turn)
		_rot_world(_b["Head"], Vector3.BACK, deg_to_rad(6.0) * sin(turn * PI))
		if _spec.has("ears"):
			_ears_limp(smoothstep(0.15, 0.7, phase))
	if not _dead:
		var rest_w := (float(_w["idle"]) + float(_w["sleep"])) / maxf(sum, 0.0001) * (0.0 if _act != null else 1.0)
		var calm := (0.0 if _clip == "hit" else 1.0) * (1.0 - _hit_busy())
		if _spec.has("gaze"):
			# pod kulami patrzy dalej, tylko słabiej; gest (wabik, klęk), szarpnięcie na światło i krawędź prowadzą głowę same
			_gaze_head((1.0 - 0.5 * _hit_busy()) * (1.0 - _gesture_w()) * (1.0 - _lit_jerk()) * (1.0 - 0.6 * _press_w))
		_idle_post(rest_w * (1.0 - w_att) * (1.0 - _air_w) * (1.0 - _motion_weight) * calm)
		_apply_heed(_heed_w * rest_w * (1.0 - w_att) * (1.0 - _air_w) * (1.0 - _motion_weight) * calm)
		if _blind != null:
			_blind.head(hears * calm)
		if _look_w > 0.001:
			# w geście głowa dalej patrzy na cel, ale słabiej (gest niesie własny ruch głowy)
			var tr: Array = _spec["track"]
			_turn_head(_look_rel, _look_w * (1.0 - _air_w) * (1.0 - 0.6 * maxf(_motion_weight, w_att)) * (1.0 - _hit_busy()), float(tr[2]), float(tr[3]))
		if _sniff_w > 0.001 or _scent_w > 0.001:
			_sniff_head()
		_avert(_lit_w * _disguise_w * rest_w)
		if _spec.has("ears"):
			_hark_pose(rest_w * (1.0 - w_att) * (1.0 - _air_w) * (1.0 - _motion_weight) * calm)
		_adopt_step()
		if _spec.get("morph", false):
			_morph_post()
	elif _spec.get("morph", false):
		_morph_bones(_morph_w)                 # zwłoki po przemianie: przedramiona nie skracają się w chwili śmierci
		for side in _hold_k:
			var k: Vector2 = (_hold_k[side] as Vector2).lerp(Vector2.ONE, smoothstep(0.0, HOLD_DIE, _dead_t))
			_stretch_arm(side, k.x, k.y)      # zabity w chwycie: ręce kurczą się płynnie
	if _blind != null:
		_blind.jaw()
	_place_carry()
	_place_throw_rock()
	if _spec.has("death_blade"):
		_aim_blade()
	var db_spec: Dictionary = _spec.get("death_blade", {})
	var w_sleep := float(_w["sleep"]) / maxf(sum, 0.0001)
	var w_stun := float(_w["stun"]) / maxf(sum, 0.0001)
	var w_charge := float(_w["charge"]) / maxf(sum, 0.0001)
	var w_skid := float(_w["skid"]) / maxf(sum, 0.0001)
	if not _dead and db_spec.has("stun_dir") and w_stun > 0.001:
		_aim_blade_dir(w_stun, db_spec["stun_dir"])
	if not _dead and db_spec.has("charge_dir") and w_charge > 0.001:
		_aim_blade_dir(w_charge, db_spec["charge_dir"])
	if not _dead and db_spec.has("skid_dir") and w_skid > 0.001:
		_aim_blade_dir(w_skid, db_spec["skid_dir"])
	if not _dead and db_spec.has("wall_dir") and _sq_wall > 0.001:
		_aim_blade_dir(_wall_aim(), db_spec["wall_dir"])      # niski korytarz kończy się ścianą: ostrze ustawia się przed nią pionowo
	if not _dead and _spec.has("death_blade"):
		var lay_w := w_sleep if db_spec.has("stun_dir") else (w_sleep + w_stun)
		_face_blade(1.0 - lay_w)
	if not _dead and db_spec.has("sleep_dir"):
		var lay_w := w_sleep if db_spec.has("stun_dir") else (w_sleep + w_stun)
		_lay_blade(lay_w, db_spec["sleep_dir"])      # sen (i ogłuszenie bez `stun_dir`): płasko przed sobą
	if not _dead and _spec.has("death_blade"):
		_clamp_blade()
		if _spec.has("squeeze_ease"):
			_ease_blade()
	if _dead:
		_lay_blade(smoothstep(0.3, 0.85, clampf(_dead_t / _death_dur(), 0.0, 1.0)), _spec["death_blade"]["dir"] if _spec.has("death_blade") else [])
		# Przewrót wokół stóp wbijał dwunożnych głową, rogami i barkami w podłogę: ciało (SPEC `death_floor`) opiera się na najniższym
		# punkcie skóry (broń w dłoni kładzie najpierw `_lay_blade`). Zapadanie się (_sink_y) liczymy od podparcia.
		if _spec.get("death_floor", false):
			_pivot_on_foot()
			var progress := clampf(_dead_t / _death_dur(), 0.0, 1.0)
			var contact := _body_contact_phase()
			var rest := smoothstep(contact - 0.18, contact + 0.12, progress)
			var bank := 19.0 if kind == "mimik" else (11.0 if kind == "kaplan" else 5.0)
			_tilt.basis = Basis(Vector3.RIGHT, deg_to_rad(bank) * rest * _death_side) * _tilt.basis
			# Przekazanie podparcia ze stopy na biodro lub ramię. Kotwica względem
			# korzenia pozwala zachować przesunięcie całego modelu podczas hamowania.
			if progress >= contact - 0.09:
				var joint: String = "Hips" if _death_dir > 0.0 else ("RightForeArm" if kind == "wolek" else "RightArm")
				var x := (_transform_under(_sk, self) * _gp(_b[joint]).origin).x
				if not is_finite(_death_support_x):
					_death_support_x = x
				_tilt.position.x += clampf(_death_support_x - x, -0.22, 0.22) * smoothstep(contact - 0.09, contact + 0.04, progress)
			# Po przejęciu ciężaru przez tułów dociągnij otoczkę do podłoża także od góry.
			var clearance := 0.004
			if _spec.has("skirt"):
				clearance += 0.014 + 0.012 * sin(PI * progress)
			var floor_gap := global_position.y + clearance - _hull_lowest()
			if is_finite(floor_gap):
				_tilt.position.y += maxf(floor_gap, 0.0) + minf(floor_gap, 0.0) * rest
			if progress > contact - 0.07 and is_inside_tree():
				_settle_limbs(progress, contact)
				_tilt.position.y += _hull_penetration()
		_tilt.position.y += _sink_y
	_drape_hair()
	_chains_above_floor()
	if _dead and _spec.has("skirt") and is_inside_tree():
		# Złożenie płata zmienia najniższy punkt także po ustawieniu tułowia.
		_tilt.position.y += _hull_penetration()
	if not _spring_list().is_empty():
		_clamp_body()                 # fartuch i szata ze sprężyn po pozie: wypad ciosu kładł dół fartucha w ścianę przy ziemi
	_squeeze_feedback()

## Włosy (SPEC `drape`: rdzeń nazwy pasma → kość odniesienia na człon, STALKER_PLAN.md ST3): cel pasma nie idzie za obrotem głowy. Płat z tyłu
## leży na grzbiecie (człon odchylony od spoczynku tak jak jego kręg), więc w klęku, przy węszeniu i przy spojrzeniu w górę nie wychodzi
## przez kark na przód; pasma przy twarzy („”) wiszą pionowo. Resztę robią sprężyny i kapsuły tułowia, a w niskiej jakości zostaje ta poza.
func _drape_hair() -> void:
	var drape: Dictionary = _spec.get("drape", {})
	if drape.is_empty():
		return
	for s in _spec.get("springs", []):
		var first := String(s[0])
		var part := first.get_slice("_", 0)
		if not drape.has(part):
			continue
		var refs: Array = drape[part]
		for k in refs.size():
			var bi := _sk.find_bone("%s_%d" % [first.left(first.rfind("_")), k + 1])
			if bi < 0:
				break
			var turn := Basis.IDENTITY
			if String(refs[k]) != "":
				var ref: int = _b[String(refs[k])]
				turn = _gp(ref).basis.orthonormalized() * _sk.get_bone_global_rest(ref).basis.orthonormalized().inverse()
			_set_global_basis(bi, turn * _sk.get_bone_global_rest(bi).basis)

## Łańcuchy `springs` nad podłogą także bez sprężyn (niska jakość) i jako cel sprężyn: kość, której koniec schodzi pod grunt, obraca się
## wokół swojej głowy w przód modelu na wierzch gruntu. Dół szaty wisi z bioder, więc w klęku snu wchodził 0,2 m w podłogę; położony
## w tył albo za nogą i tak schodził pod grunt (to rura wokół kości, przód i tył szaty wychodzą wtedy w dół), w przód — szata
## przed kolanami na ziemi, skóra nad podłogą. `up`: o tyle m wyżej.
func _chains_above_floor(up := 0.0) -> void:
	var list: Array = _spring_list()
	if list.is_empty() or not is_inside_tree():
		return
	var g := _sk.global_transform
	# Grubszy brzeg szaty potrzebuje zapasu także między punktami łańcucha.
	var floor_y := global_position.y + up + (0.045 if _dead and kind == "kaplan" else 0.02)
	var fwd := Vector3(g.basis.x.x, 0.0, g.basis.x.z).normalized()           # przód modelu to +X szkieletu
	var axis := g * _gp(_b["Hips"]).origin if _b.has("Hips") else global_position
	for s in list:
		var root := _sk.find_bone(String(s[0]))
		var end := _sk.find_bone(String(s[1]))
		if root < 0 or end < 0:
			continue
		# pierścień szaty fałduje się na ziemi do środka, pod klęczącego: łańcuchy leżą na zewnętrznej powierzchni szaty, więc wewnętrzne
		# warstwy (do osi) przy obrocie do środka idą w górę — przy kładzeniu na zewnątrz szły w dół, 0,2 m pod podłogę, a szata wychodziła
		# 0,25 m poza hitbox. Przedmioty u pasa — w przód.
		var out := g * _gp(root).origin - axis
		out.y = 0.0
		# Fartuch (`fold: out`) to jeden płat przed udami: do środka szedłby w uda, więc kładzie się na zewnątrz, przed kolana.
		# Włosy z grzbietu (`drape`) opadają za biodrami, więc kładą się w tył — w przód szły między nogami — i człon po członie: każdy ma
		# własny kierunek, więc załamują się dopiero przy gruncie.
		var sk: Dictionary = _spec.get("skirt", {})
		var drape: bool = (_spec.get("drape", {}) as Dictionary).has(String(s[0]).get_slice("_", 0))
		var dir := -fwd if drape else fwd
		if String(s[0]).begins_with(String(sk.get("name", "hem")) + "_") and out.length() > 0.01:
			dir = out.normalized() * (1.0 if String(sk.get("fold", "in")) == "out" else -1.0)
		var bones: Array[int] = [root, end]
		if drape:
			bones = [end]
			while bones[0] != root and _sk.get_bone_parent(bones[0]) >= 0:
				bones.push_front(_sk.get_bone_parent(bones[0]))
		for n in bones.size():
			var i := bones[n]
			var head := g * _gp(i).origin
			var tip := g * _gp(bones[mini(n + 1, bones.size() - 1)]).origin
			if i == end:
				var along := head - g * _gp(root).origin
				if drape:
					var rest := _sk.get_bone_global_rest(i)
					along = g.basis * (_gp(i).basis * rest.basis.inverse() * (rest.origin - _sk.get_bone_global_rest(_sk.get_bone_parent(i)).origin))
				tip = head + along.normalized() * float(s[5]) * g.basis.get_scale().x
			if tip.y >= floor_y:
				continue
			var d := tip - head
			var l := d.length()
			var drop := clampf(head.y - floor_y, -0.9 * l if up > 0.0 else 0.0, l)
			var want := dir * sqrt(l * l - drop * drop) + Vector3.DOWN * drop
			var q := Quaternion((g.basis.inverse() * d).normalized(), (g.basis.inverse() * want).normalized())
			_set_global_basis(i, Basis(q) * _gp(i).basis)

## Cel dłoni `t` (układ szkieletu, m modelu) pod stropem nad nią (`ceiling`): Kapłan z rękami w górze przebijał dłońmi strop, pod którym
## sam się mieści (gest sięga ~56 px), Rzeźnik — tasakiem (58 px). Dłoń nad barkiem — palce w górze (`CEIL_HAND_UP`), niżej — w przód. Strop
## niżej niż bark to kładka albo półka przed nim (2 kafle nad podłogą: spód 29 px, wierzch 32 px, bark ~33 px) — ręka idzie nad nią, nie
## ściągamy jej w deski; schylony pod kratą (`_squeeze_pose`) ma bark niżej, więc krata go dotyczy. Stalker (SPEC `phase`) — bez ograniczeń.
## Keszowana sonda `ceiling` na jedną klatkę `pose()` (półkolumny 8 px: zachowuje progi `test_headroom.gd` co 8 px,
## a redukuje ~390 sond na wroga w `_arm_under_ceiling` do ~4). Zawsze pyta z limitem ≥ CEIL_PROBE, żeby mniejszy limit z `_path_room` nie przyciął wyniku.
func _ceil_at(dx: float, lim: float) -> float:
	if not ceiling.is_valid():
		return lim
	var k := int(floor((global_position.x / PX + dx) / 8.0))
	if _ceil_cache.has(k):
		return minf(float(_ceil_cache[k]), lim)
	var ask := maxf(lim, CEIL_PROBE)
	var r := float(ceiling.call(dx, ask))
	_ceil_cache[k] = r
	return minf(r, lim)

## Keszowana sonda `wall` na jedną klatkę `pose()` (klucz: dokładny pas, zawsze z limitem ≥ 64 px): usuwa setki powtórzonych wywołań
## `wall.call()` w `_blade_over` przy obrocie dłoni w `_clamp_blade` (tam wysokość punktu jest zaokrąglona do 1 px).
func _wall_at(dir: float, h0: float, h1: float, lim: float) -> float:
	if not wall.is_valid():
		return lim
	var k := Vector3i(1 if dir >= 0.0 else -1, roundi(h0 * 100.0), roundi(h1 * 100.0))
	if _wall_cache.has(k):
		return minf(float(_wall_cache[k]), lim)
	var ask := maxf(lim, 64.0)
	var r := float(wall.call(1.0 if dir >= 0.0 else -1.0, h0, h1, ask))
	_wall_cache[k] = r
	return minf(r, lim)

func _cap_hand(t: Vector3, side: String) -> Vector3:
	if not ceiling.is_valid() or _dead or _spec.get("phase", false):
		return t
	var px_m := _scale / PX                                         # px świata na metr modelu
	var dx := (t.x - _x0) * px_m * sin(PI * 0.5 * _cam_c)           # model +x → świat: przód zwrotu (rotation.y w `update`)
	var shoulder := _gp(_b[side + "Arm"]).origin.y
	var room := CEIL_PROBE
	for off in [-CEIL_HAND_R * px_m, 0.0, CEIL_HAND_R * px_m]:
		var r := _ceil_at(dx + off, CEIL_PROBE)
		if r >= shoulder * px_m:
			room = minf(room, r)
	if room >= CEIL_PROBE:
		return t
	var cap := room / px_m - (CEIL_HAND_UP if t.y > shoulder else CEIL_HAND_FWD)
	if t.y > cap:
		t.y = cap
	return t

## Zestawy próbek otoczki skóry do ściany (CLEARANCE_PLAN.md E2): „Right” / „Left” — przedramię, dłoń, pazury (i broń w dłoni), „head” — szyja,
## głowa, barki i górny kręgosłup. Z każdego najwyżej 26 skrajnych punktów (w spoczynku, 26 kierunków) — dłoń Wołka sięga ~9 px przed kość
## dłoni, głowa ~7 px przed kość głowy, więc stały promień nie wystarczał. Liczone raz na rodzaj (z otoczki `_prepare_hull`).
static var _clip_cache: Dictionary = {}
var _clip_sets: Dictionary = {}
var _clip_reach: Dictionary = {}             ## klucz zestawu → m modelu od jego kości bazowej (dłoń, głowa) do najdalszej próbki
var _hand_hull: Dictionary = {}              ## „Right” / „Left” → skrajne punkty skóry dłoni i palców (podparcie nad podłogą W2)
var _clip_flat: Dictionary = {}              ## te same zestawy w zwartych tablicach (skin_hull.gd `Flat`); dłonie z `_hand_hull` jako „palmRight” / „palmLeft”
var _clip_far: Dictionary = {}               ## „Right”, „palmRight”… → m modelu od kości dłoni, dalej próbka nie sięgnie w żadnej pozie (`farthest`)

func _prepare_clip_sets() -> void:
	var key := kind + model_path + ",".join(hull_skip) + "/%d" % hull_stride
	if _clip_cache.has(key):
		_clip_sets = _clip_cache[key][0]
		_clip_reach = _clip_cache[key][1]
		_hand_hull = _clip_cache[key][2]
		_clip_flat = _clip_cache[key][3]
		_clip_far = _clip_cache[key][4]
		return
	if _hull.is_empty():
		_prepare_hull()
	var owner_of := _hull_owner_map()
	var group := {}
	for side in ["Right", "Left"]:
		var stack: Array = [_b[side + "ForeArm"]]
		while not stack.is_empty():
			var bi: int = stack.pop_back()
			group[bi] = side
			stack.append_array(Array(_sk.get_bone_children(bi)))
	var stack2: Array = [_b["Neck"]]
	while not stack2.is_empty():
		var bi: int = stack2.pop_back()
		group[bi] = "head"
		stack2.append_array(Array(_sk.get_bone_children(bi)))
	for n in ["Spine2", "LeftShoulder", "RightShoulder"]:
		if _b.has(n):
			group[_b[n]] = "head"
	if _spec.get("crawler", false):
		for bi in _sk.get_bone_count():
			group[bi] = "body"                   # pełzacz: całe ciało jednym zestawem (`_pose_crawler` przesuwa biodra)
	elif _b.has("Hips"):
		var legs := {}                           # dwunożny: tułów (biodra, brzuch, fartuch, szata) poza rękami, głową i nogami (`_clamp_body`)
		for side in ["Right", "Left"]:
			if _b.has(side + "UpLeg"):
				var stack3: Array = [_b[side + "UpLeg"]]
				while not stack3.is_empty():
					var bi: int = stack3.pop_back()
					legs[bi] = true
					stack3.append_array(Array(_sk.get_bone_children(bi)))
		for bi in _sk.get_bone_count():
			if not group.has(bi) and not legs.has(bi):
				group[bi] = "body"
	var best := {}                               ## zestaw → kierunek → [iloczyn, próbka, punkt]
	for sample in _hull:
		var g := String(group.get(_hull_main(sample, owner_of), ""))
		if g == "":
			continue
		var rest := Vector3.ZERO
		for inf in sample:
			rest += _sk.get_bone_global_rest(int(inf[0])) * (inf[1] as Vector3) * float(inf[2])
		if not best.has(g):
			best[g] = {}
		for x in [-1.0, 0.0, 1.0]:
			for y in [-1.0, 0.0, 1.0]:
				for z in [-1.0, 0.0, 1.0]:
					var d := Vector3(x, y, z)
					if d == Vector3.ZERO:
						continue
					if not (best[g] as Dictionary).has(d) or rest.dot(d) > float(best[g][d][0]):
						best[g][d] = [rest.dot(d), sample, rest]
	var sets := {}
	var reach := {}
	for g in best:
		var base: Vector3 = _sk.get_bone_global_rest(_b["Head"] if g == "head" else (_b["Hips"] if g == "body" else _b[String(g) + "Hand"])).origin
		var list: Array = []
		var r := 0.0
		for d in best[g]:
			var entry: Array = best[g][d]
			if not list.has(entry[1]):
				list.append(entry[1])
				r = maxf(r, ((entry[2] as Vector3) - base).length())
		sets[g] = list
		reach[g] = r
	_clip_sets = sets
	_clip_reach = reach
	# Osobny podzbiór dłoni i palców z `_hull` (bez przedramienia): w zaciśniętej pięści najniżej schodzą kłykcie, nie czubki palców.
	var hand_hull := {"Right": [], "Left": []}
	var hand_owner := {}
	for side in ["Right", "Left"]:
		if not _b.has(side + "Hand"):
			continue
		var hs: Array = [_b[side + "Hand"]]
		while not hs.is_empty():
			var bi: int = hs.pop_back()
			hand_owner[bi] = side
			hs.append_array(Array(_sk.get_bone_children(bi)))
	for sample in _hull:
		var hs_side := String(hand_owner.get(_hull_main(sample, owner_of), ""))
		if hs_side != "":
			(hand_hull[hs_side] as Array).append(sample)
	_hand_hull = hand_hull
	var flats := {}
	var far := {}
	for g in sets:
		flats[g] = SkinHull.Flat.new(sets[g])
	for side in ["Right", "Left"]:
		flats["palm" + side] = SkinHull.Flat.new(hand_hull[side])
		if _b.has(side + "Hand"):
			for g in [side, "palm" + side]:
				if flats.has(g):
					far[g] = (flats[g] as SkinHull.Flat).farthest(_sk, _b[side + "Hand"])
	_clip_flat = flats
	_clip_far = far
	_clip_cache[key] = [sets, reach, hand_hull, flats, far]

## O ile (px, ze znakiem: przesunięcie w x świata) zestaw `key` wchodzi w ścianę (`wall`): punkty otoczki po bieżącej pozie, ściana w pasie
## ich wysokości w stronę, w którą wystają od osi ciała; 0 — przed ścianą. Najpierw tanie sprawdzenie kością bazową `base` i promieniem zestawu.
## `face_at` — inna sonda niż ściana świata (ciało gracza, `_arm_off_prey`).
func _wall_shift(key: String, base: int, face_at := Callable()) -> float:
	var probe := face_at if face_at.is_valid() else wall
	if not probe.is_valid() or _dead or _spec.get("phase", false) or not is_inside_tree() or not _clip_sets.has(key):
		return 0.0
	var g := _sk.global_transform
	var bw := g * _gp(base).origin
	var bx := (bw.x - global_position.x) / PX
	var bh := (bw.y - global_position.y) / PX
	var r := float(_clip_reach[key]) * _scale / PX
	var near := false
	for dir in [1.0, -1.0]:
		var lim: float = dir * bx + r
		if lim > 0.0 and float(probe.call(dir, bh - r, bh + r, lim + 1.0)) < lim:
			near = true
	if not near:
		return 0.0
	_shift_far = Vector2.ZERO
	var aimed: bool = _spec.has("squeeze_ease") and not _blade.is_empty() and base == int(_blade[0])
	var skin: SkinHull.Flat = _clip_flat[key]
	if aimed:
		skin.aim(_sk, g, _held_bones, _blade_aim())
	else:
		skin.aim(_sk, g)
	var at := global_position
	var sliced := _spec.has("squeeze_ease") or (_spec.has("wall_bands") and _drag_w <= 0.0)      # `wall_bands`: samo liczenie pasami (Żerca: stopień za piętą to nie mur za plecami), nie w ciągnięciu
	var pts := PackedVector2Array()              ## SPEC `squeeze_ease`, `wall_bands`: obrys zestawu (x px od osi ciała, wysokość px) do `_wall_into`
	var hi := Vector3(-INF, INF, -INF)           ## x: najdalej w prawo, y/z: pas wysokości prawej strony
	var lo := Vector3(INF, INF, -INF)            ## x: najdalej w lewo, y/z: pas wysokości lewej strony
	for q in skin.outline():
		var dx := (q.x - at.x) / PX
		var h := (q.y - at.y) / PX
		if sliced:
			pts.append(Vector2(dx, h))
		if dx > 0.0:
			hi = Vector3(maxf(hi.x, dx), minf(hi.y, h), maxf(hi.z, h))
		elif dx < 0.0:
			lo = Vector3(minf(lo.x, dx), minf(lo.y, h), maxf(lo.z, h))
	_shift_far = Vector2(maxf(hi.x, 0.0), maxf(-lo.x, 0.0))
	if hi.x > 0.0:
		var face := float(probe.call(1.0, hi.y, hi.z, hi.x + 1.0))
		if face < hi.x:
			return -_wall_into(pts, 1.0) if sliced else face - hi.x
	if lo.x < 0.0:
		var face := float(probe.call(-1.0, lo.y, lo.z, -lo.x + 1.0))
		if face < -lo.x:
			return _wall_into(pts, -1.0) if sliced else -lo.x - face
	return 0.0

const WALL_GRAZE := 1.5                      ## px (`_wall_into`)

## O ile (px) obrys punktów `pts` (x od osi ciała, wysokość) wchodzi w ścianę po stronie `dir`, liczone pasami wysokości po 2 px (SPEC
## `squeeze_ease`): cienka płyta kładki zatrzymuje tylko to, co jest na jej wysokości. Jeden pas na cały zestaw łączył przedramię
## na wysokości płyty z czubkiem tasaka nisko przed nim i w ciosie przed kładką cofał dłoń za biodro (skok 8,5 px w klatce kontaktu).
## Wierzch zestawu wsunięty w płytę od dołu najwyżej o WALL_GRAZE to sprawa stropu, nie ściany (odpychał głowę o 13 px w klatce).
func _wall_into(pts: PackedVector2Array, dir: float) -> float:
	var hull := Geometry2D.convex_hull(pts)
	var top := -INF
	var h := INF
	for q in hull:
		top = maxf(top, q.y)
		h = minf(h, q.y)
	h = maxf(floorf(h * 0.5) * 2.0, 0.0)
	var over := 0.0
	while h < top - WALL_GRAZE:
		var h1 := minf(h + 1.99, top - WALL_GRAZE)
		var out := _outline_x(hull, h, h1, dir)
		if out > over:
			over = maxf(over, out - _wall_at(dir, h, h1, out + 1.0))
		h += 2.0
	var tip := _outline_x(hull, top - WALL_GRAZE, top, dir)
	if tip > over:                                            # mur sięga też niżej: liczy się i sam wierzch
		over = maxf(over, tip - _wall_at(dir, top - WALL_GRAZE - 0.5, top - WALL_GRAZE, tip + 1.0))
	return over

## Najdalszy punkt wypukłego obrysu `hull` w stronę `dir` w pasie wysokości h0…h1 (px od osi ciała, najmniej 0).
static func _outline_x(hull: PackedVector2Array, h0: float, h1: float, dir: float) -> float:
	var out := 0.0
	for i in range(1, hull.size()):
		var a := hull[i - 1]
		var b := hull[i]
		if maxf(a.y, b.y) < h0 or minf(a.y, b.y) > h1:
			continue
		for y: float in [clampf(a.y, h0, h1), clampf(b.y, h0, h1)]:
			var x := (a.x if a.y == y else b.x) if is_equal_approx(a.y, b.y) else lerpf(a.x, b.x, (y - a.y) / (b.y - a.y))
			out = maxf(out, x * dir)
	return out

## Ręka przed ścianą (CLEARANCE_PLAN.md D5): po IK dłoń, pazury i przedramię (zestaw otoczki) w ścianie → cel dłoni cofnięty w poziomie o tyle,
## ile wchodzą, wysokość gestu zostaje (`_apply_biped` rozwiązuje rękę jeszcze raz, najwyżej dwa razy). Przyciśnięty do ściany zgina rękę wzdłuż
## niej — dłoń najdalej do osi ciała (pięść Wołka sięga ~9 px przed kość dłoni, więc „do barku” zostawiało ją w ścianie). Symulacja ciosu (zasięg,
## linia wzroku) bez zmian — to tylko obraz. Bez wejścia — ten sam cel.
func _arm_off_wall(side: String, target: Vector3) -> Vector3:
	return _arm_back(target, _wall_shift(side, _b[side + "Hand"]))

## Pazury na ciele ofiary (SPEC `claw_stop`, px w głąb od jej przodu; raport Slepiec-AAA A4): Ślepiec stoi 8,5–10 px od osi gracza, a w szarży i w ciosie
## sięga 12–14 px, więc ręka przechodziła przez tors na drugą stronę. Ofiara za plecami rąk nie zatrzymuje.
const PREY_HALF := 2.5                       ## px od osi gracza do przodu jego tułowia w widoku 3D
var _shift_far := Vector2.ZERO               ## px od osi ciała do skrajnego punktu z ostatniego `_wall_shift`: w prawo, w lewo
var _claw_ext := {}                          ## strona → px, o ile pazury wystawały przed kość dłoni w poprzedniej klatce (tylko przy ofierze)
func _arm_off_prey(side: String, target: Vector3) -> Vector3:
	if not is_finite(_prey) or _dead or not _spec.has("claw_stop"):
		return target
	var ahead := signf(_prey)
	if ahead != (1.0 if _face >= 0.0 else -1.0):
		return target
	var face := _prey_face()
	_shift_far = Vector2.ZERO
	var shift := _wall_shift(side, _b[side + "Hand"], func(dir: float, _lo: float, _hi: float, limit: float) -> float:
		return minf(face, limit) if dir == ahead else limit)
	var far := _shift_far.x if ahead > 0.0 else _shift_far.y
	if far > 0.0:
		_claw_ext[side] = far - ((_sk.global_transform * _gp(_b[side + "Hand"]).origin).x - global_position.x) / PX * ahead
	else:
		_claw_ext.erase(side)
	return _arm_back(target, shift)

func _prey_face() -> float:
	return maxf(absf(_prey) - PREY_HALF + float(_spec["claw_stop"]), 1.0)

## Cel dłoni przed ofiarą, zanim ręka się policzy: pazury wystają przed dłoń prawie tyle co w poprzedniej klatce. Sam `_arm_off_prey` cofał ją
## dopiero po IK, więc przy graczu całe ramię liczyło się dwa razy; zostaje jako kontrola dokładna.
func _arm_near_prey(side: String, target: Vector3) -> Vector3:
	if not _claw_ext.has(side):
		return target
	if not is_finite(_prey) or _dead or signf(_prey) != (1.0 if _face >= 0.0 else -1.0):
		_claw_ext.erase(side)
		return target
	var g := _sk.global_transform
	var w := g * target
	var ahead := signf(_prey)
	var x := (w.x - global_position.x) / PX * ahead
	var most := maxf(_prey_face() - float(_claw_ext[side]) - 0.1, 0.0)
	if x <= most:
		return target
	w.x = global_position.x + most * ahead * PX
	return g.affine_inverse() * w

## Czaszka przed ofiarą (jak `claw_stop`): w szarży i w ciosie pochylony wsuwał ją w plecak i bark gracza. Tułów prostuje się w biodrach, najdalej do
## 1 px przed osią ciała, więc gracz, który sam w niego wejdzie, nie wygina go w tył.
const PREY_HEAD := 5.9                       ## px od osi gracza do kości głowy
func _head_off_prey() -> void:
	if not is_finite(_prey) or _dead or signf(_prey) != signf(_face):
		return
	var g := _sk.global_transform
	var pivot := g * _gp(_b["Hips"]).origin
	var head := g * _gp(_b["Head"]).origin
	var way := signf(_prey)
	var v := Vector2((head.x - pivot.x) * way, head.y - pivot.y)
	var want := (global_position.x - pivot.x) * way + maxf(absf(_prey) - PREY_HEAD, 1.0) * PX
	if v.x <= want or v.length() < 0.01:
		return
	var ang := minf(atan2(v.x, v.y) - asin(clampf(want / v.length(), -1.0, 1.0)), PI * 0.25)
	_rot_world(_b["Hips"], (g.basis.inverse() * Vector3.BACK).normalized(), ang * way)

## Cel dłoni cofnięty w poziomie o `shift` px ze znakiem, nie za oś ciała; wysokość gestu zostaje.
func _arm_back(target: Vector3, shift: float) -> Vector3:
	if absf(shift) < 0.05:
		return target
	var g := _sk.global_transform
	var w := g * target
	var nx := w.x + (shift + signf(shift) * 0.2) * PX
	if signf(nx - global_position.x) != signf(w.x - global_position.x):
		nx = global_position.x                                         # nie za oś ciała
	if is_equal_approx(nx, w.x):
		return target
	w.x = nx
	return g.affine_inverse() * w

## Ręka pod stropem po IK (CLEARANCE_PLAN.md E1): `_cap_hand` przycina sam cel dłoni ze stałym zapasem, a pięść, pazury i przedramię
## (zestaw otoczki) wystają nad kość dłoni różnie zależnie od gestu — zapowiedź Wołka i Rzeźnika pod kratą tuż obok wchodziła w nią 6–7 px.
## Strop nad barkiem: punkt zestawu nad spodem stropu swojej kolumny, do którego ręka wchodzi od dołu (z kolumny barku albo przez bok płyty
## niżej niż CEIL_PLATE nad jej spodem) → cel dłoni niżej o tyle, ile wchodzi; ręka nad krawędzią kraty z otwartej kolumny przechodzi nad płytą
## (lity strop obok to dla niej ściana — `_arm_off_wall`). Niska krata przed nim poniżej barku (Kapłan przy kracie 2 kafle nad podłogą): ręka
## nie schodzi przez płytę — punkt niżej niż jej wierzch, do którego ręka dochodzi z góry albo bokiem płyty, cofa cel dłoni w poziomie
## do krawędzi kolumny jak lico ściany (D5, wysokość gestu zostaje). Bez wejścia — ten sam cel.
func _arm_under_ceiling(side: String, target: Vector3) -> Vector3:
	if not ceiling.is_valid() or _dead or _spec.get("phase", false) or not is_inside_tree() or not _clip_sets.has(side):
		return target
	var g := _sk.global_transform
	var x0 := global_position.x / PX
	var sh := g * _gp(_b[side + "Arm"]).origin
	var sx := (sh.x - global_position.x) / PX
	var shh := (sh.y - global_position.y) / PX
	# Wczesne wyjście pod otwartym niebem (raport Rzeznik-AAA P1): jeśli w całym poziomym zasięgu ramienia nie ma stropu < CEIL_PROBE,
	# pomijamy kosztowną pętlę po ~150–180 próbkach `_hand_hull` (redukuje 389 wywołań/klatkę do ~4).
	var reach_px := (float(_arm_len[side][0]) + float(_arm_len[side][1]) + float(_clip_reach.get(side, 0.4))) * _scale / PX + 4.0
	var tightest := CEIL_PROBE
	var cx := sx - reach_px
	while true:
		tightest = minf(tightest, _ceil_at(cx, CEIL_PROBE))
		if cx >= sx + reach_px:
			break
		cx = minf(cx + 8.0, sx + reach_px)
	if tightest >= CEIL_PROBE:
		return target
	var s_col := floorf((x0 + sx) / 16.0)
	var over := 0.0                                  ## px: o ile niżej (strop od dołu)
	var back := 0.0                                  ## px: o ile w poziomie od kraty przed nim (od góry), ze znakiem w x świata
	var sq_gap := _squeeze_gap() if (is_finite(_sq_room) and _sq_room < _fit_px() + 1.0) else 0.0
	# Strop wyżej, niż ręka w tej pozie w ogóle sięga (opuszczone ręce w tunelu): próbki niczego nie zmienią. Dłoń z tasakiem obraca się jeszcze po IK
	# (`_blade_aim`) wokół tego samego stawu, więc zasięg się nie zmienia.
	var hand: int = _b[side + "Hand"]
	var hand_h := ((g * _gp(hand).origin).y - global_position.y) / PX
	var free := tightest - sq_gap if tightest >= shh else -INF
	var sets := []
	for key in [side, "palm" + side]:
		if hand_h + float(_clip_far.get(key, INF)) * _scale / PX >= free:
			sets.append(key)
	if sets.is_empty():
		return target
	# Dłoń z tasakiem dostaje po IK stały obrót (`_aim_blade`): strop mierzy broń i palce tam, gdzie będą narysowane, a nie ok. 30° obok —
	# inaczej pod kładką 44 px ręka uciekała w dół w złej fazie zamachu i łokieć przeskakiwał o 28° w jednej klatce (raport Rzeznik-AAA A3).
	var aim := Transform3D.IDENTITY
	var aimed: bool = not _blade.is_empty() and int(_blade[0]) == hand
	if aimed:
		aim = _blade_aim()
	var at := global_position
	var room_k := 0x7fffffffffff                    ## półkolumna `_ceil_at` poprzedniej próbki: sąsiednie leżą zwykle w tej samej
	var room := CEIL_PROBE
	for key: String in sets:
		var skin: SkinHull.Flat = _clip_flat[key]
		if aimed:
			skin.aim(_sk, g, _held_bones, aim)
		else:
			skin.aim(_sk, g)
		for q in skin.outline():
			var dx := (q.x - at.x) / PX
			var h := (q.y - at.y) / PX
			var k := int(floor((at.x / PX + dx) / 8.0))
			if k != room_k:
				room_k = k
				room = _ceil_at(dx, CEIL_PROBE)
			if room >= CEIL_PROBE:
				continue
			var col := floorf((x0 + dx) / 16.0)
			var hb := shh                                ## wysokość odcinka bark → punkt na brzegu kolumny punktu
			var bx := sx
			if col != s_col and absf(dx - sx) > 0.01:
				bx = (col if col > s_col else col + 1.0) * 16.0 - x0
				hb = shh + (h - shh) * clampf((bx - sx) / (dx - sx), 0.0, 1.0)
			var lim := room - sq_gap
			if room >= shh:
				if h > lim and (col == s_col or hb <= room + CEIL_PLATE):
					over = maxf(over, h - lim)
			elif col != s_col and room > 0.5 and h < room + CEIL_PLATE and hb > room and absf(dx - bx) > absf(back):
				back = bx - dx                           # stopień przy stopach (prześwit 0) to ściana — `_arm_off_wall`
	if over < 0.05 and absf(back) < 0.05:
		return target
	var w := g * target
	w.y -= (over + 0.3) * PX if over >= 0.05 else 0.0
	if absf(back) >= 0.05:
		var nx := w.x + (back + signf(back) * 0.3) * PX
		w.x = nx if signf(nx - global_position.x) == signf(w.x - global_position.x) else global_position.x      # nie za oś ciała
	return g.affine_inverse() * w

## Ręka nad podłożem po IK (WOLEK_PLAN.md W2): próbki otoczki skóry dłoni i palców (`_clip_sets[side]`) nie schodzą pod grunt
## pod stopami (`ground_profile`), także w ogłuszeniu, śnie `knuckle`, chodzie i ciosie `smash`. Pomija dłoń z tasakiem (ma własny `_clamp_blade`).
func _arm_above_floor(side: String, target: Vector3) -> Vector3:
	if _dead or _airborne or _inv_w > 0.01 or not is_inside_tree() or not _clip_sets.has(side):
		return target
	if _spec.has("death_blade") and side == String(_spec.get("grip", "")):
		return target
	var g := _sk.global_transform
	var floor_y := global_position.y + float((ground_profile.get(side, {}) as Dictionary).get("height", 0.0))
	var key := side if (_hand_hull.get(side, []) as Array).is_empty() else "palm" + side
	if (g * _gp(_b[side + "Hand"]).origin).y - float(_clip_far.get(key, INF)) * _scale > floor_y + 0.004:
		return target                                              # dłoń wyżej, niż sięga jej skóra: nie ma czego liczyć
	var lowest := (_clip_flat[key] as SkinHull.Flat).aim(_sk, g).lowest()
	var pen := floor_y + 0.004 - lowest
	if pen <= 0.001:
		return target
	var w := g * target
	w.y += pen * 0.65
	return g.affine_inverse() * w

## IK ręki do celu `target` z biegunem łokcia `pole`, a w ruchu z klipu ciała (`body_motion`) — nadgarstek wg `wristR` / `wristL`.
func _solve_arm(side: String, target: Vector3, pole: Vector3, p: Dictionary, body_motion: bool) -> void:
	_two_bone(_b[side + "Arm"], _b[side + "ForeArm"], _b[side + "Hand"], _arm_len[side][0], _arm_len[side][1], target, pole)
	if body_motion:
		var hand: int = _b[side + "Hand"]
		var wrist: float = p["wristR"] if side == "Right" else p["wristL"]
		if _motion_name == "cleave":
			var authored := Basis(Vector3.BACK, deg_to_rad(wrist)) * _sk.get_bone_global_rest(hand).basis
			_set_global_basis(hand, _gp(hand).basis.slerp(authored, _motion_weight))
		elif _motion_name in ["smash", "throw", "throw_boulder", "charge_butcher", "butcher_roar"] and absf(wrist) > 0.01 and _motion_weight > 0.001:
			# Zgięcie w płaszczyźnie profilu względem bieżącej orientacji przedramienia — bez skręcania nadgarstka w „cukierek”.
			_rot_world(hand, Vector3.BACK, deg_to_rad(wrist) * _motion_weight)

## Głowa przed ścianą (CLEARANCE_PLAN.md E2): pochylony w ciosie (Rzeźnik, Kapłan do 26°) albo w klipie wróg przy ścianie wkładał w nią głowę
## i bark. Po ustawieniu tułowia (przed nogami i rękami) całość obraca się w tył wokół bioder, aż zestaw „head” otoczki (głowa, szyja, barki)
## wyjdzie przed ścianę; najwyżej 45°, dwa przebiegi.
func _clamp_head() -> void:
	if not wall.is_valid() or _dead or _spec.get("phase", false):
		return
	var axis := Vector3.ZERO
	for it in 2:
		var shift := _wall_shift("head", _b["Head"])
		if absf(shift) < 0.05:
			return
		var g := _sk.global_transform
		if axis == Vector3.ZERO:
			axis = (g.basis.inverse() * Vector3.BACK).normalized()
		var pivot := g * _gp(_b["Hips"]).origin
		var head := g * _gp(_b["Head"]).origin
		var v := Vector2(head.x - pivot.x, head.y - pivot.y)
		var rad := v.length()
		if rad < 0.01:
			return
		var want := v.x + (shift - signf(shift) * 0.2) * PX
		var ang := clampf(atan2(v.x, v.y) - asin(clampf(want / rad, -1.0, 1.0)), -PI * 0.25, PI * 0.25)
		if absf(ang) < 0.001:
			return
		_rot_world(_b["Hips"], axis, ang)

## Tułów przed ścianą: zestaw „body” otoczki dwunożnego (biodra, brzuch, fartuch, szata — bez rąk, głowy i nóg) w wypadzie ciosu wchodził
## w ścianę przy ziemi (clip_audit: fartuch Rzeźnika 2,0 px w 1.3). Biodra cofają się o tyle, ile wchodzi (najwyżej dwa przebiegi, jak
## `_pose_crawler`), przed IK nóg — stopy zostają na gruncie. Tylko obraz.
func _clamp_body() -> void:
	if not wall.is_valid() or _dead or _spec.get("phase", false):
		return
	for it in 2:
		var shift := _wall_shift("body", _b["Hips"])
		if absf(shift) < 0.05:
			return
		_shift_global(_b["Hips"], _sk.global_transform.basis.inverse() * Vector3((shift + signf(shift) * 0.2) * PX, 0.0, 0.0))

## O ile (px) broń w dłoni wchodzi w świat: punkty `pts` (przestrzeń kości) przy pozie dłoni `hb` (układ szkieletu) — za ścianę w stronę,
## w którą punkt wystaje od osi ciała, w strop nad jego kolumną, pod którym jest dłoń, albo w strop nad dłonią, gdy ostrze wychodzi z jej
## kolumny wyżej niż jego spód (czubek nad otwartą kolumną obok, a ostrze przez narożnik kraty), albo z góry w niską kratę obok, poniżej
## dłoni (tasak uniesiony za głową opada przez płytę za plecami: o ile czubek jest niżej niż jej wierzch, CEIL_PLATE); 0 — w powietrzu.
func _blade_over(g: Transform3D, hb: Transform3D, pts: Array, stop_at := INF) -> float:
	var hw := g * hb.origin
	var hand_h := (hw.y - global_position.y) / PX
	var hand_dx := (hw.x - global_position.x) / PX
	var x0 := global_position.x / PX
	var hand_col := floorf((x0 + hand_dx) / 16.0)
	var hand_room := _ceil_at(hand_dx, CEIL_PROBE) if ceiling.is_valid() else CEIL_PROBE
	var over := 0.0
	for pt in pts:
		var q := g * (hb * (pt as Vector3))
		var dx := (q.x - global_position.x) / PX
		var h := (q.y - global_position.y) / PX
		if not _airborne and h < 0.5:
			over = maxf(over, 0.5 - h)                # raport Rzeznik-AAA A1: na ziemi ostrze nigdy nie schodzi pod podłogę (np. zapowiedź szarży)
		if wall.is_valid() and absf(dx) > 0.5:
			over = maxf(over, absf(dx) - _wall_at(signf(dx), roundf(h) - 0.5, roundf(h) + 0.5, absf(dx) + 1.0))
		if ceiling.is_valid():
			var room := _ceil_at(dx, CEIL_PROBE)
			var col := floorf((x0 + dx) / 16.0)
			if room < CEIL_PROBE and room >= hand_h:
				over = maxf(over, h - room)
			elif room < CEIL_PROBE and room > 0.5 and h < room + CEIL_PLATE and col != hand_col:
				var ex := (col + 1.0 if col < hand_col else col) * 16.0 - x0             # brzeg kolumny punktu od strony dłoni
				if hand_h + (h - hand_h) * clampf((ex - hand_dx) / (dx - hand_dx), 0.0, 1.0) > room:
					over = maxf(over, room + CEIL_PLATE - h)
			if hand_room < CEIL_PROBE and hand_room >= hand_h and h > hand_room and col != hand_col:
				var bx := (hand_col + 1.0 if col > hand_col else hand_col) * 16.0 - x0
				var hx := hand_h + (h - hand_h) * clampf((bx - hand_dx) / (dx - hand_dx), 0.0, 1.0)
				over = maxf(over, hx - hand_room)
		if over >= stop_at:
			return over
	return over

## Tasak Rzeźnika (SPEC `death_blade`) przy ścianie, pod stropem (CLEARANCE_PLAN.md E2) i nad podłogą (raport Rzeznik-AAA A1):
## ostrze w świecie lub pod podłogą (gdy `not _airborne`) → dłoń obraca je wokół osi do kamery (szukanie co 15°, najwyżej 120°, potem połowienie
## do ok. 1°: obrót rośnie płynnie z pozą, nie skokami po 15°), aż wyjdzie (BLADE_SLACK). Strona obrotu z poprzedniej klatki ma pierwszeństwo.
## Gdy wolne ułożenie jest daleko i nie bliżej pozy z klipu, a dotychczasowe wchodzi w mur albo strop (nie w grunt) najwyżej o BLADE_HOLD, zostaje dotychczasowe.
## Pierwszeństwo ma kierunek unoszenia w przód (symetrycznie dla obu zwrotów) oraz kąt anatomiczny nadgarstka (`dot(ostrze, przedramię) ≥ 0`),
## żeby w niskim schyleniu dłoń nie wykręcała się w głąb przedramienia.
func _clamp_blade() -> void:
	if _blade.size() < 4 or _spec.get("phase", false) or not is_inside_tree() or (_airborne and not wall.is_valid() and not ceiling.is_valid()):
		return
	var g := _sk.global_transform
	var hand: int = _blade[0]
	var hp := _gp(hand)
	var pts: Array = _blade[3]
	var best_over := _blade_over(g, hp, pts)
	if best_over <= BLADE_SLACK:
		_blade_turn = 0.0
		return
	var axis := (g.basis.inverse() * Vector3.BACK).normalized()
	var first := signf(_blade_turn) if _blade_turn != 0.0 else (1.0 if _face >= 0.0 else -1.0)
	var sgn_order := [first, -first]
	var blade_ax: Vector3 = _blade[1]
	var fa := Vector3.ZERO
	if _b.has("RightForeArm"):
		var dfa := hp.origin - _gp(_b["RightForeArm"]).origin
		if dfa.length_squared() > 1e-6:
			fa = dfa.normalized()
	var best := 0.0
	var fold := -2.0                                          # próg zgięcia nadgarstka, przy którym znaleziono kąt
	for min_dot: float in ([0.0, -0.35, -2.0] if fa != Vector3.ZERO else [-2.0]):
		for k in range(1, 9):
			for sgn in sgn_order:
				var a: float = float(sgn) * deg_to_rad(15.0 * k)
				var cb := Basis(axis, a) * hp.basis
				if fa != Vector3.ZERO and (cb * blade_ax).normalized().dot(fa) < min_dot:
					continue
				var o := _blade_over(g, Transform3D(cb, hp.origin), pts, best_over - 0.01)
				if o < best_over - 0.01:
					best_over = o
					best = a
					fold = min_dot
				if best_over <= BLADE_SLACK:
					break                                         # strona z poprzedniej klatki wystarcza: druga jej nie podmienia
			if best_over <= BLADE_SLACK:
				break
		if best_over <= BLADE_SLACK:
			break
	if best != 0.0 and best_over <= BLADE_SLACK:
		var bad := best - signf(best) * deg_to_rad(15.0)      # ostatni kąt, przy którym ostrze jeszcze wchodziło
		for i in 4:
			var mid := (bad + best) * 0.5
			var mb := Basis(axis, mid) * hp.basis
			if (fa == Vector3.ZERO or (mb * blade_ax).normalized().dot(fa) >= fold) and _blade_over(g, Transform3D(mb, hp.origin), pts, BLADE_SLACK + 0.01) <= BLADE_SLACK:
				best = mid
			else:
				bad = mid
	if absf(best - _blade_turn) > PI * 0.25 and absf(best) > absf(_blade_turn) - PI * 0.25:      # do mniejszego obrotu wraca od razu
		var held := Transform3D(Basis(axis, _blade_turn) * hp.basis, hp.origin)
		if _blade_over(g, held, pts, BLADE_HOLD + 0.01) <= BLADE_HOLD and pts.all(func(pt: Vector3) -> bool: return (g * (held * pt)).y >= global_position.y + (0.5 - BLADE_SLACK) * PX):
			best = _blade_turn
	_blade_turn = best
	if best != 0.0:
		_rot_world(hand, axis, best)

## Ostrze (SPEC `squeeze_ease`) obraca się o BLADE_SPIN na sekundę, a szybciej tylko wtedy, gdy przeszkoda nie zostawia innej drogi:
## gdy w obrocie ciała tuż przy murze dłoń zatacza łuk przez ścianę albo stan zmienia kierunek tasaka na przeciwny, nadgarstek przeskakiwał o 50–120° w jednej klatce. Gdy krok do celu wchodzi w świat, ostrze
## obchodzi przeszkodę: z kilku kroków (najpierw w bok, na zewnątrz prawej ręki, bo pod kładką 29 px nie przejdzie ani dołem, ani górą) wygrywa
## najtańszy — stopnie, które zostają do celu, połowa kroku za każdy px w świecie (najwyżej 2 px) i sześciokrotnie za obrót ponad BLADE_SPIN. Gdy brał
## pierwszą wolną drogę, wpadał w ślepą uliczkę: 4 razy na 160 obrotów przy murze ostrze przeskakiwało o 110–135°.
## Tak samo przewrót na drugi płaz: gdy tasak mija ustawienie krawędzią do kamery, `_face_blade` odwraca go o 180° naraz, a dłoń ma na to kilka
## klatek i kręci się przez swoje naturalne ułożenie, cały czas w tę samą stronę. Koszt px rośnie z krokiem, więc wybór drogi nie zależy od
## liczby klatek na sekundę, a po BLADE_LATE ostrze idzie prosto do celu: przed przeszkodą nigdy nie zostaje na dłużej.
func _ease_blade() -> void:
	var hand: int = _blade[0]
	var to_enemy := _transform_under(_sk, self).basis.orthonormalized()
	var hp := _gp(hand)
	var now := (to_enemy * (hp.basis.orthonormalized() * (_blade[1] as Vector3))).normalized()
	var most := deg_to_rad(BLADE_SPIN) * _pose_dt
	var turn := _blade_was.angle_to(now)
	var from := _blade_was
	_blade_late = _blade_late + _pose_dt if from != Vector3.ZERO and most > 0.0 and turn > most else 0.0
	if _blade_late > 0.0:
		var ahead := _blade_was.cross(now)
		ahead = ahead.normalized() if ahead.length() > 0.001 else _blade_was.cross(Vector3.BACK if absf(_blade_was.z) < 0.9 else Vector3.UP).normalized()
		var aside := _blade_was.cross(Vector3.BACK).normalized() if absf(_blade_was.z) < 0.999 else ahead
		var basis := hp.basis
		var per_px := rad_to_deg(most) * 0.48                     # 2 px to mniej niż krok: przejście wygrywa ze staniem przed przeszkodą
		var best := rad_to_deg(turn - most) * 6.0               # koszt przeskoku prosto do pozy z `_clamp_blade`
		for way in 10:                                    # prosto, w bok (na zewnątrz dłoni), prosto o pół kroku dalej, potem dookoła co 45°
			var axis := aside if way == 1 else ahead.rotated(_blade_was, maxi(way - 2, 0) * PI * 0.25)
			var step := most * (1.5 if way == 2 else 1.0)
			var at := _blade_was.rotated(axis, minf(step, _blade_was.angle_to(Vector3.BACK) if way == 1 else turn))
			var back := now.cross(at)
			back = back.normalized() if back.length() > 0.001 else Vector3.BACK
			var cb := Basis((to_enemy.inverse() * back).normalized(), now.angle_to(at)) * hp.basis
			var over := 0.0 if _blade_late > BLADE_LATE else _blade_over(_sk.global_transform, Transform3D(cb, hp.origin), _blade[3], 2.0)
			if way == 0 and over <= BLADE_SLACK:
				basis = cb
				break
			var cost := INF if over >= 2.0 else rad_to_deg(at.angle_to(now)) + over * per_px + rad_to_deg(step - most) * 6.0
			if cost < best:
				best = cost
				basis = cb
		_set_global_basis(hand, basis)
		now = (to_enemy * (basis.orthonormalized() * (_blade[1] as Vector3))).normalized()
	_blade_was = now
	var side := (to_enemy * (_gp(hand).basis.orthonormalized() * (_blade[2] as Vector3))).normalized()
	var flipping := 0.0
	if most > 0.0 and _blade_side != Vector3.ZERO and from != Vector3.ZERO:
		var was := Quaternion(from, now) * _blade_side
		was = (was - now * was.dot(now)).normalized()
		var roll := was.signed_angle_to(side, now)
		if absf(roll) > most:
			var dir := signf(roll)
			if absf(roll) > PI * 0.75:                    # prawie pół obrotu: strona, po której dłoń ma bliżej do przedramienia
				var over_natural := was.signed_angle_to(_blade_nat - now * _blade_nat.dot(now), now)
				dir = _blade_flip if _blade_flip != 0.0 else (signf(over_natural) if absf(over_natural) > 0.01 else dir)
			flipping = dir
			_rot_world(hand, (to_enemy.inverse() * now).normalized(), dir * most - roll)
			side = was.rotated(now, dir * most)
	_blade_side = side
	_blade_flip = flipping

## Wysokość modelu nad stopami (px, SPEC `fit` „height”); 0 — model dopasowany inną miarą.
func _fit_px() -> float:
	var fit: Array = _spec.get("fit", [])
	return float(fit[1]) if fit.size() == 2 and String(fit[0]) == "height" else 0.0

## Prześwit (px) nad drogą ciała: najmniejszy `ceiling` od tyłu ciała do przodu (`body_half`), u wroga „squeeze” także na drodze SQUEEZE_LEAD s
## w stronę ruchu — schyla się, zanim wejdzie. Omijający (Kapłan) liczy tylko nad sobą: staje na skraju kładki wyprostowany, a schyla się,
## gdy trafił pod nią (spadł, pchnięty). W dół od razu, w górę z wygładzeniem SQUEEZE_RISE (krawędź kraty bez drgań). SPEC `squeeze_ease`
## (Rzeźnik; 1/s, sprężyna krytyczna z rozwiązaniem dokładnym): w dół płynnie przez wyprzedzenie SQUEEZE_LEAD — 44 px w jednej klatce
## przerzucało mu łokieć przez dłoń i obracało tasak za plecy.
func _squeeze_room(need: float) -> float:
	var room := _path_room(need + 2.0, EnemyDefs.tall_mode(kind) == "squeeze", SQUEEZE_FRONT if _spec.has("squeeze_ease") else 0.0)
	if room <= _sq_room:
		var w := float(_spec.get("squeeze_ease", 0.0))
		if w > 0.0 and is_finite(_sq_room):
			var x := _sq_room - room
			var j := _sq_v + w * x
			var ex := exp(-w * _pose_dt)
			_sq_room = room + (x + j * _pose_dt) * ex
			_sq_v = (_sq_v - w * j * _pose_dt) * ex
		else:
			_sq_room = room
	else:
		_sq_v = 0.0
		_sq_room = lerpf(_sq_room, room, 1.0 - exp(-_pose_dt / SQUEEZE_RISE))
		if room - _sq_room < 0.05:
			_sq_room = room
	return _sq_room

## Najmniejszy `ceiling` (px, najwyżej `lim`) nad ciałem, z `ahead` także nad drogą SQUEEZE_LEAD s w stronę ruchu i `front` px przed twarzą.
func _path_room(lim: float, ahead: bool, front := 0.0) -> float:
	var fw := 1.0 if _face >= 0.0 else -1.0
	var a := -body_half + 0.5 - (front if fw < 0.0 else 0.0)
	var b := body_half - 0.5 + (front if fw > 0.0 else 0.0)
	if ahead:
		var lead := _fwd_speed * fw * SQUEEZE_LEAD      # px w świecie (+ w prawo)
		if lead > 0.0:
			b += lead
		else:
			a += lead
	var room := lim
	var x := a
	while true:
		var r := _ceil_at(x, lim)
		if r > CLEAVE_STEP or not (_spec.has("squeeze_ease") or _drag_w > 0.0):             # mur i stopień to nie strop: przed nimi się nie schyla
			room = minf(room, r)
		if x >= b:
			break
		x = minf(x + 8.0, b)
	return room

## Schylenie Stalkera pod skałą (SPEC `duck`, ST4.1; m modelu): tyle, ile wierzch głowy i barków bieżącej pozy (`_duck_top`) ma ponad prześwit,
## najwyżej `duck` px — resztę przenika. Sprężyna krytyczna z rozwiązaniem dokładnym: ten sam ruch przy każdym FPS. Na krawędzi (wspinaczka,
## skok, mur) i po śmierci się prostuje.
func _duck_amount() -> float:
	var want := 0.0
	var need := _fit_px()
	_duck_near = false
	if ceiling.is_valid() and not _dead and _act == null:
		var room := _path_room(need + 2.0, true, DUCK_FRONT)
		_duck_near = room < need + 1.5
		if _duck_near:
			want = clampf((_duck_top if is_finite(_duck_top) else need) - (room - DUCK_GAP), 0.0, float(_spec["duck"]))
	var e := exp(-DUCK_W * _pose_dt)
	var d := duck_px - want
	var c := _duck_v + DUCK_W * d
	duck_px = want + (d + c * _pose_dt) * e
	_duck_v = (_duck_v - c * DUCK_W * _pose_dt) * e
	if want == 0.0 and absf(duck_px) < 0.02 and absf(_duck_v) < 0.1:
		duck_px = 0.0
		_duck_v = 0.0
	squeeze_low = maxf(duck_px, 0.0) / (_scale / PX)
	return squeeze_low

## Wierzch głowy i barków po pełnej pozie (zestaw „head” otoczki skóry: od Spine2 w górę, bez rąk) — z niego `_duck_amount` następnej klatki.
## Liczony tylko pod skałą i dopóki się nie wyprostuje.
func _duck_feedback() -> void:
	if not (_duck_near or duck_px > 0.0) or not is_inside_tree():
		_duck_top = NAN
		squeeze_top = NAN
		return
	var top := -INF
	if _clip_flat.has("head"):
		top = (_clip_flat["head"] as SkinHull.Flat).aim(_sk, _sk.global_transform).highest()
	squeeze_top = (top - global_position.y) / PX
	var free := squeeze_top + maxf(duck_px, 0.0)
	_duck_top = free if not is_finite(_duck_top) else lerpf(_duck_top, free, 1.0 - exp(-10.0 * _pose_dt))

## Przy skręcie klatki Kapłana w rytuale szczyt siatki wychodzi wyżej niż próbka otoczki.
func _squeeze_gap() -> float:
	return 1.4 if kind == "kaplan" else SQUEEZE_GAP

## Obniżenie wierzchu (m modelu) wysokiego wroga (`tall` w enemy_defs) pod niskim stropem (CLEARANCE_PLAN.md E4): brak do prześwitu nad drogą
## ciała + poprawka sprzężenia zwrotnego (`_squeeze_feedback`). Stalker (SPEC `duck`) liczy swoje: `_duck_amount`.
func _squeeze_amount() -> float:
	if _spec.has("duck"):
		return _duck_amount()
	var need := _fit_px()
	if not ceiling.is_valid() or _dead or _spec.get("phase", false) or need <= 0.0 or EnemyDefs.tall_mode(kind) == "":
		_sq_fb = 0.0
		_sq_room = INF
		squeeze_low = 0.0
		squeeze_top = NAN
		return 0.0
	var room := _squeeze_room(need)
	if room >= need + 1.0:
		_sq_fb *= exp(-_pose_dt / SQUEEZE_RISE)
		if absf(_sq_fb) < 0.0005:
			_sq_fb = 0.0
	var want := maxf(need - (room - _squeeze_gap()), 0.0) / (_scale / PX)
	squeeze_low = maxf(want + _sq_fb, 0.0)
	return squeeze_low

## Schylenie dwunożnego (CLEARANCE_PLAN.md E4): obniżenie z `_squeeze_amount` — SQUEEZE_DROP z kolan (`drop`, najwyżej SQUEEZE_DROP_MAX
## wysokości bioder), reszta ze skłonu wokół bioder (`lean`, najwyżej SQUEEZE_LEAN_MAX). Ta sama poprawka trafia do `_last_p`, więc śmierć
## pod kratą zaczyna się od schylonej pozy.
func _squeeze_pose(p: Dictionary) -> void:
	_sq_wall = 0.0
	_sq_add = {}
	_wall_step()
	var low := _squeeze_amount()
	if _motion_name == "butcher_roar" and is_finite(_sq_room):        # pod niską kładką strop spycha rękę w dół: łokieć z klipu przerzucał się o 14 px
		_elbow_back(p, _motion_weight * clampf(_fit_px() + 2.0 - _sq_room, 0.0, 1.0))      # otwarte niebo: `_fit_px` + 2
	if not _dead:
		_squeeze_by = Vector3.ZERO
	if low <= 0.0:
		return
	var hips_h := _sk.get_bone_global_rest(_b["Hips"]).origin.y
	var px_m := _scale / PX
	var arm := maxf(_fit_px() / px_m - hips_h, 0.1)
	var cmin := cos(deg_to_rad(SQUEEZE_LEAN_MAX))
	var share := SQUEEZE_DROP
	var drop_max := hips_h * SQUEEZE_DROP_MAX
	if wall.is_valid():
		var reach := body_half + arm * px_m * 0.75                     # tyle przed osią sięgnęłaby głowa w głębokim skłonie
		# SPEC `squeeze_ease`: koniec płyty, pod którą może wejść, to nie mur — skłon idzie pod nią, liczy się tylko ściana niżej niż SQUEEZE_WALL
		# i przechodzi w przysiad płynnie przez SQUEEZE_NEAR px drogi — naraz biodra skakały o 4 px
		var roof := SQUEEZE_WALL if _spec.has("squeeze_ease") else _fit_px()
		var soft := SQUEEZE_NEAR if _spec.has("squeeze_ease") else 0.0
		var gap := float(wall.call(1.0 if _face >= 0.0 else -1.0, hips_h * (1.0 - SQUEEZE_DROP_WALL) * px_m, roof, reach + soft + 1.0))
		if gap < reach + soft:
			var k := 1.0 if gap < reach else 1.0 - smoothstep(0.0, soft, gap - reach)
			if _spec.has("squeeze_ease"):
				k *= absf(_face)                                     # w obrocie sonda zmienia stronę w jednej klatce: wtedy ściana nic nie waży
			share = lerpf(share, 1.0, k)
			_sq_wall = k * clampf(low * px_m / 8.0, 0.0, 1.0)
			drop_max = hips_h * lerpf(SQUEEZE_DROP_MAX, SQUEEZE_DROP_WALL, k)
	if _spec.has("squeeze_ease"):                                     # w głębokim przysiadzie dłoń mija bark o włos: łokieć zostaje z tyłu
		_elbow_back(p, _sq_wall)
	var drop := minf(low * share, drop_max)
	# wysocy schylają się od pozy wyprostowanej (brak do `_fit_px`), Stalker od bieżącej, już zgarbionej
	var top0 := cos(deg_to_rad(clampf(float(p["lean"]), 0.0, SQUEEZE_LEAN_MAX))) if _spec.has("duck") else 1.0
	var c := top0 - (low - drop) / arm
	if c < cmin:
		drop = clampf(low - arm * (top0 - cmin), drop, drop_max)
		c = maxf(top0 - (low - drop) / arm, cmin)
	var d_lean := maxf(rad_to_deg(acos(clampf(c, -1.0, 1.0))) - float(p["lean"]), 0.0)
	# SPEC `squeeze_ease`: biodra cofają się pod skłonem (równoważą tułów), a głowa nie wchodzi na gracza stojącego tuż przed nim
	var back := SQUEEZE_BACK / px_m * sin(deg_to_rad(d_lean)) if _spec.has("squeeze_ease") else 0.0
	if _spec.has("duck") or bool(_spec.get("squeeze_arms", false)) or bool(_spec.get("squeeze_hands", false)):
		# dłonie idą za barkami: zostawione na wysokości pasa zginały łokcie za plecy (Stalker `duck`, Rzeźnik `squeeze_arms`), a uniesione (Podsłuchacz `squeeze_hands`) łamały je ponad głowę;
		# u Rzeźnika z głębokim przysiadem pod 28 px dolny limit chroni dłoń (zwłaszcza prawą z tasakiem) przed zejściem pod grunt
		var l0 := deg_to_rad(float(p["lean"]))
		var l1 := l0 + deg_to_rad(d_lean)
		var sh := _sk.get_bone_global_rest(_b["RightArm"]).origin.y - hips_h
		var by := Vector3(sh * (sin(l1) - sin(l0)) - back, -sh * (cos(l0) - cos(l1)) - drop, 0.0)
		var min_l := 0.34 if bool(_spec.get("squeeze_arms", false)) else -INF
		var min_r := 0.56 if bool(_spec.get("squeeze_arms", false)) and _spec.has("death_blade") else min_l
		for hk in ["hR", "hL"]:
			var hp: Vector3 = (p[hk] as Vector3) + by
			hp.y = maxf(hp.y, min_r if hk == "hR" else min_l)
			p[hk] = hp
		if bool(_spec.get("squeeze_hands", false)) and not _spec.has("duck"):
			_squeeze_by = by
	p["drop"] = float(p["drop"]) + drop
	p["lean"] = float(p["lean"]) + d_lean
	if back > 0.0:
		p["shift"] = float(p["shift"]) - back
	if not _last_p.is_empty():
		if back > 0.0:
			_last_p["shift"] = float(_last_p.get("shift", 0.0)) - back
		_last_p["drop"] = float(_last_p.get("drop", 0.0)) + drop
		_last_p["lean"] = float(_last_p.get("lean", 0.0)) + d_lean
		if _spec.has("squeeze_ease"):
			_sq_add = {"shift": -back, "drop": drop, "lean": d_lean}

func _elbow_back(p: Dictionary, weight: float) -> void:
	p["elbowR"] = (p.get("elbowR", Vector3.ZERO) as Vector3).lerp(Vector3(-0.98, 0.0, 0.2), weight)

## Sprzężenie zwrotne schylania: wierzch otoczki skóry po pełnej pozie (klip, dłonie pod stropem, tasak) kontra prześwit — nadmiar albo
## zapas poprawia obniżenie w następnej klatce (SQUEEZE_GAIN). Liczone tylko pod stropem niższym niż model, otoczka to kilkaset punktów.
func _squeeze_feedback() -> void:
	if _spec.has("duck"):
		_duck_feedback()
		return
	if squeeze_low <= 0.0 and _sq_fb == 0.0 or not is_finite(_sq_room) or _sq_room >= _fit_px() + 1.0 or not is_inside_tree():
		squeeze_top = NAN
		return
	var top := (_hull_top() - global_position.y) / PX
	squeeze_top = top
	var px_m := _scale / PX
	var want := maxf(_fit_px() - (_sq_room - _squeeze_gap()), 0.0) / px_m
	_sq_fb = clampf(_sq_fb + (top - (_sq_room - _squeeze_gap())) / px_m * SQUEEZE_GAIN, -want, _fit_px() / px_m * 0.6)

## Najwyższy punkt otoczki skóry w bieżącej pozie (y świata; −INF bez otoczki).
func _hull_top() -> float:
	if _hull.is_empty():
		_prepare_hull()
	return _skin_in(_sk.global_transform).highest()

## Krawędź przenikania Stalkera (SPEC `phase`, CLEARANCE_PLAN.md E5, D3): okno PHASE_COLS × PHASE_ROWS kafli wokół stóp (zajętość z `cells`)
## do tekstury shadera (`PHASE_FN`) i rdzeń ciała (biodra). Kafle zaczynające się na wysokości stóp i niżej (podłoga) się nie liczą. Bez
## przeszkody w oknie efekt wyłączony (`phase_on`), tekstura bez przeładowania.
func _phase_update() -> void:
	if not cells.is_valid() or _mats.is_empty() or not is_inside_tree():
		return
	var feet := Vector2(global_position.x, -global_position.y) / PX
	var c0 := int(floor(feet.x / 16.0)) - (PHASE_COLS - 1) / 2       # okno symetryczne wokół kolumny stóp (PHASE_COLS nieparzyste)
	var r0 := int(floor((feet.y - 0.5) / 16.0)) - (PHASE_ROWS - 2)
	if _phase_img == null:
		_phase_img = Image.create(PHASE_COLS, PHASE_ROWS, false, Image.FORMAT_R8)
	var any := false
	for j in PHASE_ROWS:
		for i in PHASE_COLS:
			var v := 0.0
			if float(r0 + j) * 16.0 < feet.y - 1.0:
				v = clampf(float(cells.call(c0 + i, r0 + j)), 0.0, 1.0)
			any = any or v > 0.0
			_phase_img.set_pixel(i, j, Color(v, 0.0, 0.0))
	var hip := _sk.global_transform * _gp(_b["Hips"]).origin
	var core := Vector2(hip.x, -hip.y) / PX
	if _act != null and _edge.walled():
		# przez ścianę (ST2.3) widać tylko to, co jest po stronie powietrza: rdzeń nie wchodzi za lico muru
		var front := _edge.face_x() + 0.5 * _edge.air()
		core.x = maxf(core.x, front) if _edge.air() > 0.0 else minf(core.x, front)
	phase_core = _phase_core_free(core, c0, r0)
	phase_grid = Vector4(float(c0) * 16.0, float(r0) * 16.0, float(PHASE_COLS), float(PHASE_ROWS))
	phase_gate = -1
	if _act != null and is_finite(_act.gate_h) and _act_t >= _act.gate.x and _act_t < _act.gate.y:
		phase_gate = roundi((_edge.from.y - _act.gate_h) / 16.0) - r0
		if phase_gate < 0 or phase_gate >= PHASE_ROWS:
			phase_gate = -1
	var was := phase_on
	phase_on = any
	if any:
		if _phase_tex == null:
			_phase_tex = ImageTexture.create_from_image(_phase_img)
		else:
			_phase_tex.update(_phase_img)
	for m in _mats:
		var sm := m as ShaderMaterial
		if any:
			if not was:
				sm.set_shader_parameter("phase_cells", _phase_tex)
				sm.set_shader_parameter("phase_band", PHASE_BAND / PX)
				sm.set_shader_parameter("phase_px", 1.0 / PX)
			sm.set_shader_parameter("phase_grid", phase_grid)
			sm.set_shader_parameter("phase_core", phase_core)
		if phase_gate != _phase_gate_set:
			sm.set_shader_parameter("phase_gate", phase_gate)
		if any != was:
			sm.set_shader_parameter("phase_on", any)
	_phase_gate_set = phase_gate

## Rdzeń poza materiałem: biodra w grubości desek (kładka 2 kafle nad podłogą, ok. 5 px) chowały całe ciało na kilka klatek. Rdzeń schodzi
## wtedy tuż pod deski, od strony stóp.
func _phase_core_free(core: Vector2, c0: int, r0: int) -> Vector2:
	var i := int(floor(core.x / 16.0)) - c0
	var j := int(floor(core.y / 16.0)) - r0
	if i < 0 or j < 0 or i >= PHASE_COLS or j >= PHASE_ROWS:
		return core
	var v := _phase_img.get_pixel(i, j).r
	if v > 0.0 and v < 1.0 and core.y < (float(r0 + j) + v) * 16.0:
		return Vector2(core.x, (float(r0 + j) + v) * 16.0 + 0.5)
	return core

## To samo co `_phase_depth` w shaderze, po stronie CPU (testy): px > 0 — punkt świata gry `q` jest za przeszkodą patrząc z rdzenia ciała
## (odległość od wejścia promienia), < 0 — w powietrzu (minus odległość do najbliższej ściany albo stropu w sąsiednich kaflach).
func phase_depth_px(q: Vector2) -> float:
	if _phase_img == null or not phase_on:
		return -1000.0
	var cell := func(c: Vector2i) -> float:
		if c.x < 0 or c.y < 0 or c.x >= PHASE_COLS or c.y >= PHASE_ROWS:
			return 0.0
		return _phase_img.get_pixel(c.x, c.y).r
	var o := Vector2(phase_grid.x, phase_grid.y)
	var g := (q - o) / 16.0
	var a := (phase_core - o) / 16.0
	var te := 2.0
	for cy in range(int(floor(minf(a.y, g.y))), int(floor(maxf(a.y, g.y))) + 1):
		if cy == phase_gate:
			continue
		for cx in range(int(floor(minf(a.x, g.x))), int(floor(maxf(a.x, g.x))) + 1):
			var v: float = cell.call(Vector2i(cx, cy))
			if v > 0.0:
				te = minf(te, _seg_enter(a, g, Vector2(cx, cy), Vector2(cx + 1.0, cy + v)))
	if te <= 1.0:
		return (1.0 - te) * (g - a).length() * 16.0
	var qc := Vector2i(int(floor(g.x)), int(floor(g.y)))
	if qc.y == phase_gate:
		var gv: float = cell.call(qc)
		var f := g - Vector2(qc)
		if f.y < gv:
			var inside := f.y
			if gv < 1.0 or float(cell.call(qc + Vector2i(0, 1))) <= 0.0:
				inside = minf(inside, gv - f.y)
			if float(cell.call(qc + Vector2i(-1, 0))) <= 0.0:
				inside = minf(inside, f.x)
			if float(cell.call(qc + Vector2i(1, 0))) <= 0.0:
				inside = minf(inside, 1.0 - f.x)
			return inside * 16.0
	var dmin := 1000.0
	for j in range(-1, 2):
		for i in range(-1, 2):
			var c := qc + Vector2i(i, j)
			var v: float = cell.call(c)
			if v <= 0.0 or g.y < float(c.y):
				continue
			var dd := (Vector2(c) - g).max(g - (Vector2(c) + Vector2(1.0, v))).max(Vector2.ZERO)
			dmin = minf(dmin, dd.length() * 16.0)
	return -dmin

## Wejście odcinka a→b w prostokąt [lo, hi] (metoda płyt): t 0…1 albo 2, gdy nie wchodzi.
static func _seg_enter(a: Vector2, b: Vector2, lo: Vector2, hi: Vector2) -> float:
	var d := b - a
	var inv := Vector2(1.0 / d.x if absf(d.x) > 1.0e-5 else 1.0e9, 1.0 / d.y if absf(d.y) > 1.0e-5 else 1.0e9)
	var t0 := (lo - a) * inv
	var t1 := (hi - a) * inv
	var te := maxf(minf(t0.x, t1.x), minf(t0.y, t1.y))
	var tx := minf(maxf(t0.x, t1.x), maxf(t0.y, t1.y))
	return maxf(te, 0.0) if te <= tx and tx >= 0.0 and te <= 1.0 else 2.0

func _apply_biped(p: Dictionary) -> void:
	var hips: int = _b["Hips"]
	var body_motion := bool(_spec.get("body_motion", false))
	_shift_global(hips, Vector3(float(p["shift"]), -float(p["drop"]) + float(p["bob"]) + _crise, float(p["sway"])))
	var lean := deg_to_rad(float(p["lean"]))
	if body_motion:
		# Łańcuch ruchu: miednica -> kręgosłup -> klatka -> obręcz barkowa.
		# Jedna rotacja bioder zapadała całe ciało i nie dawała kontrrotacji.
		# Zachowaj kolejność obrotów w świecie, ale odśwież hierarchię tylko raz na kość.
		var bend := Basis(Vector3.BACK, -lean * 0.25)
		var pelvis := bend * Basis(Vector3.UP, deg_to_rad(float(p["pelvis_yaw"])))
		_set_global_basis(hips, pelvis * _gp(hips).basis)
		var roll := deg_to_rad(float(p["roll"]))
		var chest := Basis(Vector3.RIGHT, roll / 3.0) * Basis(Vector3.UP, deg_to_rad(float(p["chest_yaw"])) / 3.0) * bend
		for spine in ["Spine", "Spine1", "Spine2"]:
			var bone: int = _b[spine]
			_set_global_basis(bone, chest * _gp(bone).basis)
		if roll != 0.0:
			_rot_world(_b["Head"], Vector3.RIGHT, -roll * 0.7)           # głowa trzyma poziom
		if _pl_x != 0.0 and not _dead:
			# osiadanie po kroku (A4): klatka opada w przód, wyżej odbicie z opóźnieniem, barki w dół, głowa trzyma kierunek
			_rot_world(_b["Spine1"], Vector3.BACK, -_pl_x)
			_rot_world(_b["Spine2"], Vector3.BACK, _pl_x * 0.35)
			for side in ["Right", "Left"]:
				if _b.has(side + "Shoulder"):
					_rot_world(_b[side + "Shoulder"], Vector3.RIGHT, (1.0 if side == "Right" else -1.0) * _pl_x * 0.9)
			_rot_world(_b["Head"], Vector3.BACK, _pl_x * 0.5)
	else:
		_rot_world(hips, Vector3.BACK, -lean)
	if bool(_spec.get("turn", false)):                            # jak postać gracza: tułów zwrócony ku kamerze (Char3D.BODY_YAW)
		_rot_world(_b["Spine"], Vector3.UP, deg_to_rad(BODY_YAW) * _cam_c)
	if _alert_w > 0.0:
		_rot_world(_b["Head"], Vector3.RIGHT, deg_to_rad(19.0) * _alert_w)
		_rot_world(_b["Head"], Vector3.BACK, deg_to_rad(12.0) * _alert_w)
		for side in ["Left", "Right"]:
			if _b.has(side + "Shoulder"):
				_rot_world(_b[side + "Shoulder"], Vector3.RIGHT, (0.25 if side == "Left" else -0.25) * _alert_w)
	if _listen_w > 0.0:
		# nasłuch Stalkera: tanh trzyma przechył przy każdym barku i przechodzi przez środek szybciej
		var tilt := tanh(2.2 * sin(TAU * _lt() / LISTEN_PERIOD)) / tanh(2.2)
		_rot_world(_b["Head"], Vector3.RIGHT, deg_to_rad(LISTEN_ROLL) * tilt * _listen_w)
		_rot_world(_b["Head"], Vector3.BACK, -deg_to_rad(LISTEN_PITCH) * absf(tilt) * _listen_w)
	var head_roll := float(p.get("head_roll", 0.0))
	if head_roll != 0.0:
		_rot_world(_b["Head"], Vector3.RIGHT, deg_to_rad(head_roll))
	_rot_world(_b["Head"], Vector3.BACK, lean * float(p["hk"]))
	var nod := float(p.get("nod", 0.0))
	if nod != 0.0:
		_rot_world(_b["Head"], Vector3.BACK, -deg_to_rad(nod))              # skłon głowy w ° (dodatni — broda w dół), niezależny od pochylenia tułowia
	if not _dead and _spec.has("react"):
		_react_bones()
	if not _dead and _hd_x != Vector2.ZERO:
		_rot_world(_b["Head"], Vector3.BACK, _hd_x.x)                  # trafienie w głowę (A6): twarz odskakuje od źródła
		_rot_world(_b["Head"], Vector3.UP, _hd_x.y)
	if not _dead and _face_head != _face:
		_rot_world(_b["Head"], Vector3.UP, _turn_lead_yaw(_face_head) - _turn_lead_yaw(_face_chest))      # głowa prowadzi zwrot (E4)
	_clamp_head()
	_clamp_body()
	if _spec.has("claw_stop"):
		_head_off_prey()
	if _act != null and not _dead:
		_climb_limbs(p)
		return
	# Stopa stoi (kotwica w świecie), gdy cel jest najwyżej `stance_tol` nad gruntem. SPEC `stance_tol` (E4): klip `human` na krótkich nogach
	# Rzeźnika unosi stopę podporową w połowie podpory o ok. 3 cm — przy 1,5 cm kotwica puszczała i stopa sunęła z klipem. Tylko w udziale
	# klipu chodu: w szarży stopa z kodu przenoszona jest nisko i kotwica łapała ją w locie.
	var stance_tol := lerpf(0.015, float(_spec.get("stance_tol", 0.015)), clampf(float(_cw.get("walk", 0.0)), 0.0, 1.0))
	var yaw := rotation.y + atan(_lane_b)              # skręt pasa (`lanes`) to nie zwrot ciała: stopy stoją dalej
	var level := absf(yaw) < 0.05 or absf(yaw + PI) < 0.05
	var one: bool = _spec.get("one_step", false)
	var hold := 0.85 if one else 0.55                  # m: dalej od celu kotwica puszcza
	var far := {}                                      # `one_step`: m od stojącej stopy do jej celu
	for side in _steps:
		(_steps[side] as Array)[1] = float((_steps[side] as Array)[1]) + _pose_dt
	for side in _land.keys():
		(_land[side] as Array)[1] = float((_land[side] as Array)[1]) + _pose_dt
		if float((_land[side] as Array)[1]) >= LAND_T or not _foot_locks.has(side):
			_land.erase(side)
	for side in _foot_ease.keys():
		var ease: Array = _foot_ease[side]
		ease[1] = float(ease[1]) + _pose_dt
		if float(ease[1]) >= FOOT_EASE_T:
			_foot_ease.erase(side)
	if not _dead and not _airborne:
		# Korekta bioder do zasięgu obu nóg; samo ograniczenie celu IK unosiłoby podporową stopę.
		var lower := 0.0
		if one:
			for side in _foot_locks:
				far[side] = (_sk.global_transform.affine_inverse() * (_foot_locks[side] as Vector3)).distance_to(_foot_goal(side, p))
		var walks: bool = one and _cw.has("walk") and _spec.has("stand")
		for side in ["Right", "Left"]:
			var other := "Left" if side == "Right" else "Right"
			var hip := _gp(_b[side + "UpLeg"]).origin
			var target := _foot_goal(side, p)
			var reach: float = (_leg_len[side][0] + _leg_len[side][1]) * 0.97
			var free := hip.y - target.y - sqrt(maxf(reach * reach - Vector2(hip.x - target.x, hip.z - target.z).length_squared(), 0.0))
			# druga w powietrzu albo dalej od celu, więc pierwsza zrobi krok: ta niesie ciężar
			var last: bool = one and _foot_locks.has(side) and (_steps.has(other) and float(_cw.get("walk", 0.0)) < STEP_GAIT or _farther(other, far))
			var sink := WALK_SINK if walks and not _foot_locks.has(other) else LOCK_SINK      # w marszu: póki druga leci, ta trzyma dłużej
			if _foot_locks.has(side) and (last or target.y <= _ground_y(side) + stance_tol):
				var locked: Vector3 = _sk.global_transform.affine_inverse() * (_foot_locks[side] as Vector3)
				if locked.distance_to(target) < hold:
					var held := hip.y - locked.y - sqrt(maxf(reach * reach - Vector2(hip.x - locked.x, hip.z - locked.z).length_squared(), 0.0))
					# Podpora, która wymaga obniżenia bioder ponad krok (LOCK_SINK), kończy się: przy ruszaniu z postoju stopa stała
					# w miejscu, a Kapłan przysiadał przez 0,4 s o ćwierć wysokości bioder i podskakiwał przy zerwaniu kotwicy (0,55).
					if held - maxf(free, 0.0) > sink and not last:
						if level and _inv_w < 0.01 and not (_turn_on and _turn_w > 0.0 and _turn_feet.has(side)):
							_begin_step(side, Vector2(locked.x - target.x, locked.z - target.z).length())      # E1: krok, nie zerwanie
						else:
							_foot_locks.erase(side)
					else:
						target = locked
						free = held
			lower = maxf(lower, free)
		lower = minf(lower, minf(0.25, _hip_lower + RUSH_SINK * _pose_dt) if _rush_on else 0.25)      # w zamachu z biegu tylna stopa raczej się odrywa, niż ściąga biodra w jednej klatce
		_hip_lower = lower if lower >= _hip_lower else move_toward(_hip_lower, lower, HIP_RISE * _pose_dt)
		_shift_global(hips, Vector3(0.0, -_hip_lower, 0.0))
	else:
		_hip_lower = 0.0
	var stood := {}
	for side in ["Right", "Left"]:
		var foot: int = _b[side + "Foot"]
		var rest := _sk.get_bone_global_rest(foot)
		var off: Vector3 = p["fR"] if side == "Right" else p["fL"]
		var target := rest.origin + off
		target.y += _ground_y(side) - rest.origin.y
		var fb := rest.basis
		var pole: Vector3 = p.get("kpole", Vector3(1.0, 0.1, 0.0))
		var walks: bool = _cw.has("walk") and _spec.has("stand") and _cwalk_raw > 0.0 and _cfoot_k > 0.0
		if _cwalk_raw > 0.0 and _cfoot_k > 0.0:                   # stopa i kolano z klipu (odchylenie od spoczynku niesie już wagę klipu)
			var cf: Transform3D = _cfoot[side]
			if not _halt:
				target += (cf.origin - rest.origin) * _cfoot_k    # gest przejmuje stopy płynnie, nie w klatce, w której jego waga dochodzi do 1
			target.y = maxf(target.y, _ground_y(side))
			fb = rest.basis.orthonormalized().slerp(cf.basis.orthonormalized(), _cfoot_k) if _cfoot_k < 1.0 else cf.basis
			if walks:
				var stand := _stand_k(side)
				target.y = lerpf(target.y, _ground_y(side), stand)
				fb = _stand_basis(fb, rest.basis, stand)
			var ck: Vector3 = _cknee[side]
			if ck.length() > 0.02:
				pole = pole.lerp(ck.normalized(), _cwalk)
		var goal_free := target                            # cel bez kotwicy
		var grounded := not _dead and not _airborne and _inv_w < 0.01
		var planted := grounded and (target.y <= _ground_y(side) + stance_tol or one and _foot_locks.has(side) and _steps.has("Left" if side == "Right" else "Right"))
		# E1: krok i wygaszanie stopy tylko na stojąco w osi (obrót ciała i zwrot w miejscu prowadzą stopy po swojemu)
		var own := grounded and level and not (_turn_on and _turn_w > 0.0 and _turn_feet.has(side))
		var leg: float = float(_leg_len[side][0]) + float(_leg_len[side][1])
		var stepping := false
		var turn_down := false                             # `one_step`: stopa przytrzymana w zwrocie albo już postawiona po nim
		if not own:
			_steps.erase(side)
			_foot_ease.erase(side)
		if planted:
			target.y = _ground_y(side)
			if not walks:
				fb = rest.basis
			var normal: Vector3 = (ground_profile.get(side, {}) as Dictionary).get("normal", Vector3.UP)
			var local_normal := (_sk.global_transform.basis.inverse() * normal).normalized()
			fb = Basis(Quaternion(Vector3.UP, local_normal)) * fb
			var world_target := _sk.global_transform * target
			if _steps.has(side):
				target = _foot_step(side, target, leg)
				stepping = _steps.has(side)
			else:
				if _foot_ease.has(side) and not _foot_locks.has(side):
					# stopa w drodze do celu wraca na ziemię: podpora tam, gdzie jest; resztę drogi zrobi krok
					var eased := target + _ease_ofs(side)
					eased.y = target.y
					_foot_locks[side] = _sk.global_transform * eased
				_foot_ease.erase(side)
				if not _foot_locks.has(side):
					_foot_locks[side] = world_target
				var locked: Vector3 = _sk.global_transform.affine_inverse() * (_foot_locks[side] as Vector3)
				if one:
					locked.y = target.y
				elif absf(locked.y - target.y) > 0.02:
					locked = target
					_foot_locks[side] = world_target
				var gap := Vector2(locked.x - target.x, locked.z - target.z).length()
				var other := "Left" if side == "Right" else "Right"
				if own and not (_skidded and side == _blind.lead) and (gap >= STEP_AT * leg or locked.x > _foot_max + 0.01) and _gait_w < STEP_GAIT and (not _steps.has(other) and not _farther(other, far) or gap >= STEP_FORCE * leg and not one):
					_begin_step(side, gap if _foot_max == INF else maxf(gap, 0.2 * leg))      # od ściany ciało zaraz odskoczy: krok pełny, nie szurnięcie
					target = locked
					stepping = true
				# Skok pozycji, obrót albo przekroczenie zasięgu kończy podporę zamiast rozciągać kończynę.
				elif locked.distance_to(target) < hold and level:
					target = locked
					if _land.has(side):
						var fall: Array = _land[side]
						target += _sk.global_transform.basis.inverse() * (fall[0] as Vector3) * (1.0 - float(fall[1]) / LAND_T)
				else:
					if own:
						_ease_from(side, locked - target)
					_foot_locks.erase(side)
		else:
			if own and (_foot_locks.has(side) or _steps.has(side)) and _foot_world.has(side):
				# klip unosi stopę z podpory albo z kroku: dochodzi do celu z miejsca, w którym stała (bez skoku)
				_ease_from(side, _sk.global_transform.affine_inverse() * (_foot_world[side] as Vector3) - target)
			_foot_locks.erase(side)
			_steps.erase(side)
		if own and not stepping and not _foot_locks.has(side) and _foot_ease.has(side):
			target += _ease_ofs(side)
		if _turn_on and _turn_w > 0.0 and _turn_feet.has(side):
			# zwrot w miejscu (E7): stopa stoi w świecie, potem krok. Kotwicę zdejmujemy — wraca w celu postoju po kroku; inaczej poprawka
			# podeszwy w podłodze (niżej) przepisywała ją na stopę przytrzymaną i nogi zostawały skrzyżowane (Podsłuchacz, Rzeźnik)
			var goal := target.y
			target = _turn_foot(side, target)
			_foot_locks.erase(side)
			turn_down = one and absf(target.y - goal) < 0.001
		var rs := _hit_step_off(side, leg)
		if rs != Vector3.ZERO and own:
			# krok ratunkowy (A6): ciężkie trafienie cofa stopę po stronie pchnięcia pod odrzucone ciało; kotwica wraca w celu postoju
			target += rs
			_foot_locks.erase(side)
			_steps.erase(side)
			stepping = true
		# Cel ograniczamy zawsze, także przy proceduralnym kroku bez biblioteki klipów.
		if grounded:
			target.y = maxf(target.y, _ground_y(side))
		var tilt_f := 0.0 if planted and not stepping else 0.2 * maxf(0.0, (target.y - _ground_y(side)) / 0.14)
		fb = Basis(Vector3.BACK, -tilt_f - float(p.get("toe", 0.0)) - float(p.get("toeR" if side == "Right" else "toeL", 0.0))) * fb
		if grounded and _sole_points.has(side):
			var world := _sk.global_transform * target
			world.y = maxf(world.y, _sole_floor(side, fb))
			target = _sk.global_transform.affine_inverse() * world
		_two_bone(_b[side + "UpLeg"], _b[side + "Leg"], foot, _leg_len[side][0], _leg_len[side][1], target, pole)
		if _foot_locks.has(side) and _gp(foot).origin.distance_to(target) > 0.015:
			# IK nie może utrzymać podpory poza zasięgiem: zwolnij kotwicę, nie deklaruj nieruchomej stopy.
			_foot_locks.erase(side)
			if one and own:
				_ease_from(side, _gp(foot).origin - goal_free)      # dalej idzie z miejsca, w którym jest: w następnej klatce przeskakiwała do kroku klipu o 8–14 px
		_set_global_basis(foot, fb)
		if one and grounded and not _land.has(side) and (_foot_locks.has(side) or turn_down):
			stood[side] = [target, pole, fb]                    # podeszwę wyrównuje przebieg niżej, raz, gdy stoją już obie nogi
		elif grounded:
			for correction in 2:
				var penetration := _sole_penetration(side)
				if penetration < 0.001: break
				var world := _sk.global_transform * target
				world.y += penetration * 1.25
				target = _sk.global_transform.affine_inverse() * world
				_two_bone(_b[side + "UpLeg"], _b[side + "Leg"], foot, _leg_len[side][0], _leg_len[side][1], target, pole)
				_set_global_basis(foot, fb)
				if _foot_locks.has(side): _foot_locks[side] = world
		_foot_world[side] = _sk.global_transform * _gp(foot).origin
	# Stojąca stopa Ślepca równo z ziemią, gdy obie nogi mają już swoją pozę: skóra palców jednej stopy idzie w kilku procentach za drugą, więc
	# poprawka wyżej, liczona przed ruchem drugiej, zostawiała ją do 6 cm nad ziemią albo pod nią.
	for side: String in stood:
		var depth := clampf(_sole_depth(side), -0.08, 0.12)
		if absf(depth) < 0.004:
			continue
		var foot: int = _b[side + "Foot"]
		var at: Vector3 = _sk.global_transform.affine_inverse() * (_sk.global_transform * (stood[side][0] as Vector3) + Vector3(0.0, depth, 0.0))
		_two_bone(_b[side + "UpLeg"], _b[side + "Leg"], foot, _leg_len[side][0], _leg_len[side][1], at, stood[side][1])
		_set_global_basis(foot, stood[side][2])
		_foot_world[side] = _sk.global_transform * _gp(foot).origin
		if _foot_locks.has(side):
			_foot_locks[side].y = (_foot_world[side] as Vector3).y      # kotwica tam, gdzie stopa naprawdę stoi
	for side in ["Right", "Left"]:
		var sg := 1.0 if side == "Right" else -1.0                # prawa ręka po stronie kamery (+z)
		var target: Vector3 = p["hR"] if side == "Right" else p["hL"]
		if _cwalk_raw > 0.0 and _chand_k > 0.0:
			target += _chips * _chand_k                           # ręce idą za biodrami z klipu (kołysanie kroku)
			if _carm > 0.0:
				target = target.lerp(_chand[side], _carm * _chand_k)      # zapowiedź i cios: dłoń tam, gdzie w klipie
		target = _arm_near_prey(side, _cap_hand(_hand_blend(side, target, true), side))                  # po ruchu po krawędzi ręka wraca do marszu z barkiem (ST2.5)
		var elevation := smoothstep(_gp(_b[side + "Arm"]).origin.y - 0.12, _gp(_b[side + "Arm"]).origin.y + 0.45, target.y)
		var pole := Vector3(-0.4, -0.5, sg * 0.8)
		if body_motion:
			if _b.has(side + "Shoulder"):
				_rot_world(_b[side + "Shoulder"], Vector3.RIGHT, -sg * deg_to_rad(14.0) * elevation)
			pole = pole.lerp(Vector3(0.1, -0.35, sg * 0.9), elevation)
		var elbow: Vector3 = p.get("elbowR" if side == "Right" else "elbowL", Vector3.ZERO)
		if elbow != Vector3.ZERO:
			pole = pole.lerp(elbow, minf(elbow.length(), 1.0))          # kierunek łokcia z klipu (`cower`), długość = waga
		_solve_arm(side, target, pole, p, body_motion)
		for it in 3:                                              # dłoń, pazury i przedramię przed ścianą (D5), pod stropem i nad podłożem (W2)
			var moved := _arm_above_floor(side, _arm_under_ceiling(side, _arm_off_prey(side, _arm_off_wall(side, target))))
			if moved == target:
				break
			target = moved
			_solve_arm(side, target, pole, p, body_motion)

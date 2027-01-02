extends RefCounted
## Pełny aktywny ragdoll zwłok (ENEMY_DEATH_PLAN.md D8–D9). Cząstki leżą w stawach kości, w metrach układu gruntu wroga
## (enemy3d.gd `_apply_ragdoll`: węzeł wroga, a u Łupacza w tunelu — pochylony układ tunelu).
## Tułów jest ciałem sztywnym: jego cząstki mają własny pęd, a w każdej iteracji wracają do najlepiej dopasowanego obrotu
## i przesunięcia pozy animowanej (dopasowanie kształtu, obrót wg Müller i in. 2016). Głowa, kończyny i ogony to łańcuchy PBD:
## stała długość odcinka i stożek wokół kierunku pozy animowanej obróconej razem z tułowiem.
## Poza upadku z enemy3d.gd jest celem napędu: do kontaktu z gruntem tułów trzyma się jej mocno (choreografia upadku, najwyżej
## DRIVE_MAX), potem napęd słabnie i prowadzi już tylko obrót — o tym, gdzie ciało leży, decydują ciężar, tarcie i przeszkody: ciało
## oparte o ścianę osuwa się po niej, spada z krawędzi kładki na grunt albo kładzie się na wcześniejszych zwłokach.
## Kolizje: grunt układu (y = 0), lite kafle i pomosty mapy 2D (`Space.cells`, w płaszczyźnie gry, bez ograniczenia w głąb sceny)
## oraz cząstki innych zwłok ze wspólnej przestrzeni widoku. Poza kulami cząstek w kolizjach biorą udział punkty skóry (`fit_skin`):
## końce pazurów, tasaka, palców, uszu i obrys tułowia, sztywno związane z odcinkiem kończyny albo z bryłą tułowia.
## Wyłącznie obraz: serwer i symulacja 2D nie widzą ciał 3D, więc ułożenie zwłok może się różnić między klientami.
## Ten sam ragdoll kładzie powalonego gracza (char3d.gd, PLAYER_RAGDOLL_PLAN.md): bez węzła przechyłu (korekta tułowia na kościach-korzeniach),
## z uwięzią przy ciele 2D (`tether`) i z napięciem mięśni, które nie gaśnie do zera — powalony żyje.

const PX := 1.8 / 22.0                 ## m na piksel świata (jak Level3D.PX)
const TILE := 16.0                     ## px kafla (level.gd TILE)
const SUBSTEP := 1.0 / 60.0            ## s: najdłuższy podkrok (przy 60 kl./s jeden na klatkę)
const MAX_SUBSTEPS := 2                ## najwięcej podkroków na klatkę: do 30 kl./s czas biegnie równo, przy wolniejszej klatce ciało
                                       ## na chwilę zwalnia. Więcej podkroków po wolnej klatce spowalniało następną: tłum 8 upadków spadał
                                       ## do 17 kl./s (bench_corpse_crowd.gd --realtime); nadmiar czasu po zacięciu też nie wystrzeli ciała
const ITERATIONS := 3
const LIMB_K := 38.0                   ## 1/s²: napęd kończyn ku pozie animowanej względem tułowia; po lądowaniu wewnętrzny (bez części
                                       ## sztywnej, `_rigid_part`) i gaśnie razem z napędem tułowia — martwe mięśnie
const DRIVE_ZETA := 0.8               ## tłumienie napędu tułowia względem prędkości pozy animowanej (PD): szybki upadek bez przerzutu
const DRIVE_MAX := 24.0                ## m/s²: najsilniejsze przyspieszenie napędu tułowia opartego o ścianę albo zwłoki — choreografia
                                       ## upadku nie wciska ciała w przeszkodę, która stoi na drodze pozy animowanej
const ROOT_SHARE := 0.2                ## część korekty pierwszego odcinka, którą przejmuje staw tułowia (kończyna szarpie tułów)
const LINK_SHARE := 0.38               ## część korekty odcinka dla rodzica w łańcuchu
const CONE_LIMP := 0.6                 ## rad: o tyle szersze stożki po wygaszeniu napędu kończyn — martwe stawy są luźne (ciało oparte na
                                       ## zwłokach osuwa się zamiast stać na sztywnych nogach)
const CONE_GIVE := 0.5                 ## rad: o tyle szerszy stożek cząstki, która w poprzednim podkroku oparła się o ścianę albo zwłoki
                                       ## (przeszkoda wygrywa z napędem pozy, a kończyna nie wygina się dowolnie; grunt zna sama animacja)
const TORSO_KICK := 0.35               ## część pchnięcia trafienia dla tułowia (kończyny dostają całe)
const MAX_SPEED := 9.0                 ## m/s
const DRAG := Vector2(2.5, 6.0)        ## 1/s: tłumienie tułowia i kończyn
const FRICTION := 18.0                 ## 1/s: hamowanie cząstki dotykającej gruntu, ściany albo zwłok; nie na półce, z której zwisa tułów
                                       ## (`over_drop`)
const LIMP_DRAG := 10.0                ## 1/s: po rozluźnieniu (`free`) tłumienie odkształcenia ciała (`_damp_limp`) — martwe mięśnie i ubranie
                                       ## gaszą drgania kończyn, a ciało jako całość dalej spada, zsuwa się i przetacza
const MU := 0.7                        ## tarcie kul cząstek (Coulomb w PBD): ruch styczny do styku do MU × wypchnięcia znika — ciało
                                       ## leży na pochyłym grzbiecie innych zwłok zamiast z niego spływać
const SLEEP_MOVE := 0.012              ## m: ciało w spoczynku — żadna cząstka nie odeszła dalej od położenia sprzed SLEEP_TIME s (drgania styku
                                       ## PBD z gruntem rzędu milimetrów nie budzą, powolne pełzanie — tak)
const SLEEP_TIME := 0.3                ## s spoczynku do uśpienia (enemy3d.gd zamraża wtedy pozę)
const FALL_GAP := 0.08                 ## m: noga z takim luzem pod kulą cząstki…
const FALL_SPEED := 0.1                ## m/s: …i z taką prędkością w dół jeszcze opada (`leg_falling`)
const CELLS_TTL := 0.3                 ## s ważności zapamiętanych kafli (zniszczenia zmieniają mapę rzadko)
const NEAR_PAD := 0.3                  ## m zapasu pudła przy szukaniu sąsiednich zwłok
const MATCH_ITERATIONS := 3            ## obrót tułowia: iteracje Müllera (start z poprzedniego obrotu)
const FIT_PERCENTILE := 0.65           ## promień cząstki: ten percentyl odległości przypisanych jej punktów skóry
const FIT_RANGE := Vector2(0.7, 3.0)   ## promień ze skóry względem promienia z RIGS (granice)
const LIMB_SCALE := Vector2(0.8, 1.8)  ## kończyny: skala tułowia (grubszy potwór — grubsze ręce), w tych granicach
const TIPS := Vector2i(5, 16)          ## punkty skóry w fizyce: na odcinek kończyny (z dłonią, stopą, głową) i na tułów
const TIP_R := 0.012                   ## m: promień punktu skóry
const TIP_SPAN := 1.0                  ## m: zasięg skóry poza kulami cząstek (pudło szukania kafli ścian)
const TIP_SPREAD := 0.8                ## m: pchnięcie skóry tułowia — staw o tyle dalej niż najbliższy miejscu styku dostaje połowę
const TIP_LOW := 0.3                   ## m: bez ścian w pobliżu punkt skóry wyżej niż tyle nad gruntem (po ostatniej klatce) pomijamy
const DROP_ROWS := 24                  ## kafle: najgłębsza podpora pod krawędzią pomostu albo stopnia, której szukamy (głębiej — ta granica)
const DROP_EDGE := 0.3                 ## m: środek tułowia nad podporą niższą o tyle niż grunt układu — ciało przeszło przez krawędź
const DROP_MIN := 4.0                  ## px: podpora niżej o mniej niż tyle to wciąż grunt układu (stopy ciała 2D nie leżą co do piksela na kaflu)
const UNDER_DECK := 1.0                ## px: punkt niżej o tyle niż wierzch kafla pod stopami jest pod pomostem albo w bryle (podpiera go to, co niżej)
const AIR_DRAG := 0.15                 ## nad uskokiem cząstka bez styku ma tyle oporu DRAG — ciało spada z pomostu jak ciężar, nie jak w syropie
const DEPTH_LOW := 1.0                 ## m nad gruntem: niżej ciało trzyma się granic głębi (`depth`); wyżej, oparte o mur, może wystawać jak żywy
const DEPTH_FADE := 0.3                ## m: na tylu ostatnich poniżej DEPTH_LOW cofanie narasta — ciało, które osuwa się pod murem, nie dostaje szarpnięcia
const DEPTH_PUSH := 0.01               ## m: najdłuższe cofnięcie w granice głębi w jednej iteracji (ok. 1,8 m/s, bez rozpędu: `_slid`)
const DECK_SPAN := 2                   ## kafle: tyle deski kładki z każdej strony stawu, który w niej był w chwili śmierci (`_ignore`)
const NO_SIDE := Vector2i(-1000000, 1000000)      ## `_side` bez murów
const PLANK_PUSH := 0.015              ## m: najdłuższe wypchnięcie spod kładki nad głową w dół w jednej iteracji (`_plank_push`)
const WALL_SPAN := 6                   ## kafle: tak daleko w każdą stronę ciało ze spóźnioną fizyką szuka swojego muru (`_find_walls`; klip kładzie je do 4,6 m)
const WALL_PUSH := 0.015               ## m: ciało z granicami głębi — najdłuższe wypchnięcie kończyny z muru w jednej iteracji
const BODY_PUSH := 0.05                ## m: najdłuższe wypchnięcie z innych zwłok w jednej iteracji (ciało, które zginęło w trupie, wychodzi
                                       ## z niego w kilku klatkach; nakładanie z początku podkroku nie daje prędkości — bez kopnięcia)

## Wspólna przestrzeń zwłok jednego widoku 3D: kafle mapy i ciała do wzajemnych kolizji. Ciała trzymamy przez WeakRef —
## zwolnione (revive, usunięty model) wypadają same.
class Space extends RefCounted:
	var cells := Callable()            ## (c, r) → 1 bryła, ułamek 0…1 pomost tej grubości pod wierzchem kafla, 0 powietrze (level.gd `cell_shape`)
	var plane := Transform3D.IDENTITY  ## świat 3D → płaszczyzna gry w metrach (x = px · PX, y = −px · PX)
	var max_active := 0                ## najwięcej ciał w ruchu naraz (`has_room`); 0 — bez limitu. view3d.gd: MAX_ACTIVE_RAGDOLLS
	var max_starts := 0                ## najwięcej nowych ciał w jednej klatce silnika (`has_room`); 0 — bez limitu. view3d.gd: MAX_RAGDOLL_STARTS
	var _bodies: Array[WeakRef] = []
	var _start_frame := -1
	var _starts := 0

	## Nowe ciało (zwłoki albo powalony gracz) liczy się też do startów tej klatki (`starts`).
	func join(body: RefCounted) -> void:
		_bodies.append(weakref(body))
		var now := Engine.get_process_frames()
		if now != _start_frame:
			_start_frame = now
			_starts = 0
		_starts += 1

	## Ciała dołączone w tej klatce silnika. Start to budowa ragdolla i dopasowanie do skóry (ok. 3 ms na ciało w release) — wybuch
	## w tłumie kładzie kilku wrogów w jednej klatce, a z limitem startów reszta dołącza w następnych (enemy3d.gd `_rag_wait`).
	func starts() -> int:
		return _starts if Engine.get_process_frames() == _start_frame else 0

	## Ciała w ruchu: widoczne, nieuśpione i liczone w tej albo poprzedniej klatce silnika (świeżo utworzone też). Zastygłe zwłoki,
	## ukryte i te poza kadrem, których szkielet nie jest liczony, miejsca nie zajmują.
	func active() -> int:
		var now := Engine.get_process_frames()
		var count := 0
		var i := 0
		while i < _bodies.size():
			var other: Variant = _bodies[i].get_ref()
			if other == null:
				_bodies.remove_at(i)
				continue
			i += 1
			if other.solid and not other.asleep and now - int(other.awake_frame) <= 1:
				count += 1
		return count

	## Miejsce na kolejne ciało w ruchu. Koszt ragdolla rośnie z liczbą ciał (ok. 2–3 ms na ciało i podkrok w buildzie z edytora),
	## więc w tłumie wróg bez miejsca pada samym klipem i dołącza, gdy któreś ciało zastygnie (enemy3d.gd `_rag_wait`). Po `max_starts`
	## nowych ciałach w tej klatce miejsca też nie ma — do następnej.
	func has_room() -> bool:
		return (max_starts <= 0 or starts() < max_starts) and (max_active <= 0 or active() < max_active)

	## Inne ciała z pudłem (płaszczyzna gry, m) nachodzącym na `box`.
	func near(body: RefCounted, box: AABB) -> Array:
		var out := []
		var i := 0
		while i < _bodies.size():
			var other: Variant = _bodies[i].get_ref()
			if other == null:
				_bodies.remove_at(i)
				continue
			i += 1
			if other != body and other.solid and not other.world_pos.is_empty() and (other.world_box as AABB).intersects(box):
				out.append(other)
		return out

	func size() -> int:
		near(null, AABB())
		return _bodies.size()

## Zestawy kości. Tułów: [staw, promień m]. Łańcuch: [kości od stawu tułowia, promienie kolejnych cząstek, stożek rad]. Nogi (`legs`): stawy
## tułowia, od których się zaczynają.
## Promienie dla ciała o wysokości `ref` m (skalowane wysokością modelu). Kość obracana przez łańcuch ma w poddrzewie tylko
## dalszą część tego łańcucha, więc ramiona nie ciągną za sobą głowy ani odwrotnie.
const RIGS := {
	"mixamo": {
		"prefix": "mixamorig_", "ref": 1.8, "legs": ["LeftUpLeg", "RightUpLeg"],
		"torso": [["Hips", 0.13], ["Spine1", 0.14], ["Neck", 0.08], ["LeftArm", 0.07], ["RightArm", 0.07], ["LeftUpLeg", 0.09], ["RightUpLeg", 0.09]],
		"chains": [
			[["Neck", "Head"], [0.11], 0.32],
			[["LeftArm", "LeftForeArm", "LeftHand"], [0.055, 0.045], 0.55],
			[["RightArm", "RightForeArm", "RightHand"], [0.055, 0.045], 0.55],
			[["LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase"], [0.065, 0.05, 0.035], 0.42],
			[["RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"], [0.065, 0.05, 0.035], 0.42],
		],
	},
	"trzosek": {
		"prefix": "tripo__", "ref": 1.2, "legs": ["0_Left_Limb_0", "0_Right_Limb_0", "1_Left_Limb_0", "1_Right_Limb_0"],
		"torso": [["Spine_0", 0.15], ["Spine_3", 0.15], ["Spine_4", 0.1], ["Tail_0", 0.08], ["0_Left_Limb_0", 0.07], ["0_Right_Limb_0", 0.07],
				["1_Left_Limb_0", 0.08], ["1_Right_Limb_0", 0.08]],
		"chains": [
			[["Spine_4", "Head_0", "Head_1", "Head_2", "Head_3"], [0.09, 0.1, 0.09, 0.06], 0.22],
			[["Tail_0", "Tail_1", "Tail_2", "Tail_3"], [0.06, 0.05, 0.04], 0.54],
			[["0_Left_Limb_0", "0_Left_Limb_1", "0_Left_Limb_2", "0_Left_Limb_3", "0_Left_Limb_4"], [0.05, 0.045, 0.04, 0.035], 0.38],
			[["0_Right_Limb_0", "0_Right_Limb_1", "0_Right_Limb_2", "0_Right_Limb_3", "0_Right_Limb_4"], [0.05, 0.045, 0.04, 0.035], 0.38],
			[["1_Left_Limb_0", "1_Left_Limb_1", "1_Left_Limb_2", "1_Left_Limb_3", "1_Left_Limb_4"], [0.05, 0.045, 0.04, 0.035], 0.38],
			[["1_Right_Limb_0", "1_Right_Limb_1", "1_Right_Limb_2", "1_Right_Limb_3", "1_Right_Limb_4"], [0.05, 0.045, 0.04, 0.035], 0.38],
		],
	},
	"lupacz": {
		"prefix": "", "ref": 0.98, "legs": ["UpperArm.L", "UpperArm.R", "Thigh.L", "Thigh.R"],
		"torso": [["Hips", 0.16], ["Chest", 0.17], ["Neck", 0.1], ["Tail", 0.08], ["UpperArm.L", 0.08], ["UpperArm.R", 0.08], ["Thigh.L", 0.08], ["Thigh.R", 0.08]],
		"chains": [
			[["Neck", "Head"], [0.12], 0.2],
			[["Tail", "TailMid", "TailEnd"], [0.06, 0.05], 0.45],
			[["UpperArm.L", "Forearm.L", "Forepaw.L"], [0.06, 0.05], 0.34],
			[["UpperArm.R", "Forearm.R", "Forepaw.R"], [0.06, 0.05], 0.34],
			[["Thigh.L", "Shin.L", "Hindpaw.L"], [0.06, 0.05], 0.34],
			[["Thigh.R", "Shin.R", "Hindpaw.R"], [0.06, 0.05], 0.34],
		],
	},
}

## Dwie wirtualne kości siatek bez riggu (Ćma, Gniazdo, Żyła, Pijawka): kotwica i dwa punkty z własnym pędem. Organizmy
## przyrośnięte do miejsca nie zderzają się ze ścianami ani zwłokami.
class Soft:
	var pos := PackedVector3Array()
	var vel := PackedVector3Array()
	var previous := PackedVector3Array()
	var cone: float

	func _init(angle: float) -> void:
		cone = angle

	func advance(goal: PackedVector3Array, dt: float, impulse: Vector3, gravity: Vector3, strength: float) -> void:
		if pos.is_empty():
			pos = goal.duplicate()
			previous = goal.duplicate()
			vel.resize(pos.size())
			for i in range(1, pos.size()):
				vel[i] = impulse * float(i) / (pos.size() - 1)
		if dt <= 0.0:
			return
		var steps := clampi(ceili(dt / SUBSTEP - 0.001), 1, MAX_SUBSTEPS)
		var h := minf(dt / steps, SUBSTEP)
		var reference := previous.duplicate()
		for step in steps:
			var start := pos.duplicate()
			for i in pos.size():
				reference[i] = previous[i].lerp(goal[i], float(step + 1) / steps)
				if i == 0:
					pos[i] = reference[i]
					continue
				pos[i] += vel[i] * h + (gravity + (reference[i] - pos[i]) * strength) * h * h
			for iteration in ITERATIONS:
				for i in range(1, pos.size()):
					var rest := reference[i] - reference[i - 1]
					var link := pos[i] - pos[i - 1]
					var axis := rest.cross(link)
					var angle := minf(cone, rest.angle_to(link))
					var target := rest.rotated(axis.normalized(), angle) if axis.length_squared() > 1e-12 else rest
					var error := link - target
					var share := 0.0 if i == 1 or iteration == ITERATIONS - 1 else LINK_SHARE
					pos[i - 1] += error * share
					pos[i] -= error * (1.0 - share)
			for i in range(1, pos.size()):
				vel[i] = ((pos[i] - start[i]) / h).limit_length(MAX_SPEED) * exp(-DRAG.y * h)
		previous = goal.duplicate()

var kind := ""
var impulse := Vector3.ZERO
var soft_height := 0.0
var space: Space                         ## wspólna przestrzeń widoku (null: bez kolizji ze ścianami i zwłokami — narzędzia)
var world_ok := true                     ## kolizje z kaflami mapy (enemy3d.gd wyłącza je w tunelu Łupacza)
var depth := Vector2(-INF, INF)          ## m, z układu gruntu: krawędź przekroju gruntu i tylna ściana dla szerokiego ciała (enemy3d.gd, SPEC
                                         ## `death.back`); domyślnie bez granic
var solid := true                        ## ciało widoczne: inne zwłoki się o nie opierają
var alone := false                       ## samo nie opiera się o inne zwłoki: puszczony przez zabitego Żercę leży już między jego nogami i wylatywał spod nich 8 px w górę (char3d.gd)
## Cząstki
var bones := PackedInt32Array()          ## kość, w której początku leży cząstka
var parent := PackedInt32Array()         ## −1: tułów (dopasowanie kształtu), inaczej poprzednia cząstka łańcucha
var radius := PackedFloat32Array()       ## m
var _rig_radius := PackedFloat32Array()  ## m, z RIGS: ponowne `fit_skin` (Łupacz bez płyt) liczy od nich, a nie od już dopasowanych
var cone := PackedFloat32Array()         ## rad: odchylenie odcinka od kierunku pozy animowanej (tylko łańcuchy)
var reach := PackedFloat32Array()        ## m: środek kuli końca łańcucha przesunięty wzdłuż odcinka (głowa, dłoń z pazurami, palce stóp)
var rigid := PackedInt32Array()          ## cząstki tułowia
var links := PackedInt32Array()          ## cząstki łańcuchów od tułowia do końca (kolejność obracania kości)
var legs := PackedInt32Array()           ## …w tym nogi (RIGS `legs`)
var chain_of := PackedInt32Array()       ## łańcuch cząstki (−1: tułów)
var chain_root := PackedInt32Array()     ## staw tułowia, od którego zaczyna się łańcuch
## Punkty skóry w fizyce (`fit_skin`), sztywno związane z kością (główna kość próbki otoczki enemy3d.gd). Odcinek kończyny (`tip_seg`:
## cząstka końca odcinka) obraca je razem ze sobą, tułów (−1) — razem z bryłą. Pchnięcie z gruntu albo ściany dzielą końce odcinka wg `tip_t`.
var tip_bone := PackedInt32Array()
var tip_local := PackedVector3Array()    ## w układzie kości `tip_bone`
var tip_seg := PackedInt32Array()
var tip_t := PackedFloat32Array()        ## rzut punktu na odcinek: 0 przy stawie początku, 1 przy końcu i dalej
var tip_pos := PackedVector3Array()      ## m, układ gruntu: położenie symulowane po ostatniej klatce
var tip_loose := PackedByteArray()       ## 1: skóra kości sprężynowej (szata, łachman, uszy) na odcinku najbliższego przodka z cząstką — tylko
                                         ## poziome wypchnięcie ze ścian
                                         ## (od gruntu i pomostu nie odpycha: wisząca szata podrzucałaby ciało)
var pos := PackedVector3Array()          ## m, układ gruntu
var vel := PackedVector3Array()
var touched := PackedByteArray()         ## 1: cząstka dotykała gruntu, ściany albo zwłok w ostatnim podkroku
var _blocked := PackedByteArray()        ## 1: cząstka oparła się o ścianę albo zwłoki w tym podkroku
var _was_blocked := PackedByteArray()    ## to samo z poprzedniego podkroku (szerszy stożek, CONE_GIVE)
var _slid := PackedFloat32Array()        ## m: cofnięcie cząstki w granice głębi w tym podkroku — przesuwa, ale nie daje prędkości
var _overlap := PackedVector3Array()     ## nakładanie na inne zwłoki z początku podkroku (wektor wyjścia): ruch wzdłuż niego nie daje prędkości
var torso := Transform3D.IDENTITY        ## korekta tułowia: poza animowana → symulowana (układ gruntu)
var supported := false                   ## tułów leży na zwłokach albo pomoście ponad gruntem układu (enemy3d: otoczka tylko w górę)
var asleep := false
var awake_frame := 0                     ## klatka silnika ostatniego kroku albo powstania ciała (Space.active)
var world_pos := PackedVector3Array()    ## m, płaszczyzna gry — dla innych zwłok
var world_r := PackedFloat32Array()
var world_box := AABB()
var max_speed := 0.0                     ## m/s: najszybsza cząstka w ostatniej klatce (testy, uśpienie)
var torso_speed := 0.0                   ## m/s: najszybsza cząstka tułowia w ostatniej klatce (enemy3d.gd: wymuszony spoczynek)
var contacts := {"floor": 0, "wall": 0, "body": 0}   ## liczniki styków od śmierci (testy)
## Do obracania kości
var joints := PackedInt32Array()         ## kości obracane przez łańcuchy
var rest_rotations: Array[Quaternion] = []   ## ich obroty z pozy animowanej w tej klatce (testy)
var _soft: Soft
var _rot := Quaternion.IDENTITY          ## obrót tułowia względem pozy animowanej (start ciepły dopasowania)
var _center := Vector3.ZERO              ## środek cząstek tułowia
var _goal_prev := PackedVector3Array()
var _still := 0.0
var _still_pos := PackedVector3Array()   ## położenia cząstek z początku okna spoczynku
var _span := 1.0                         ## m: zasięg ciała od środka tułowia (rozkład pchnięcia)
var _cells := {}                         ## Vector2i → kształt kafla
var _cells_age := INF
var _ignore := {}                        ## kafle zajęte przez ciało w chwili śmierci (wykop, kratka pod stopami) — bez kolizji; wartość: czy był tam tułów
var _side := NO_SIDE      ## kolumny muru z lewej i z prawej, za które ciało nie wychodzi (`_find_walls`)
var warm := 0                            ## tyle dodatkowych kroków bez rozpędu liczy najbliższe `apply`: ciało, które padło w mur samym klipem, wychodzi z niego od razu i nie wylatuje
var own_px := INF                        ## px w poziomie od środka ciała 2D: dalsze kafle nie trafiają do `_ignore` (fizyka, która dołącza po upadku w mur)
var _floor_px := INF                     ## px: wierzch gruntu układu w płaszczyźnie gry (kafle na nim i niżej pomija)
var _to_plane := Transform3D.IDENTITY    ## układ gruntu → płaszczyzna gry (m)
var _from_plane := Transform3D.IDENTITY
var _other_pos := PackedVector3Array()   ## cząstki sąsiednich zwłok w układzie gruntu (ta klatka)
var _other_r := PackedFloat32Array()
var _other_share := PackedFloat32Array() ## część nakładania, którą usuwa to ciało (drugie śpi — całość)
var _props := PackedVector4Array()       ## kule zwłok pod bronią (`prop`): środek, promień
var _tip_goal := PackedVector3Array()    ## punkty skóry w pozie animowanej (ta klatka)
var _tip_prev := PackedVector3Array()
var _seg_rot: Array[Basis] = []          ## obrót odcinka (indeks cząstki końca) z pozy animowanej do symulowanej w bieżącej iteracji
var _held := PackedVector3Array()        ## poza odniesienia zamrożona przy wcześniejszym lądowaniu (apply: hold)
var _held_tips := PackedVector3Array()
var _held_rot := Quaternion.IDENTITY     ## obrót pozy animowanej na zamrożoną (start ciepły)
var _limp_cone := 0.0                    ## rad: CONE_LIMP × (1 − limb) w bieżącej klatce
var edge := false                        ## pod częścią ciała podpora leży niżej niż grunt układu (krawędź pomostu, stopień w dół): grunt
                                         ## z kafli (`ground_y`), nie płaszczyzna y = 0 pod całym ciałem
var limb_k := LIMB_K                     ## 1/s²: napęd kończyn ku pozie animowanej (powalony gracz — mocniejszy: żyje i trzyma pozę)
var limb_zeta := PackedFloat32Array()    ## na cząstkę: tłumienie napędu kończyny względem ruchu jej celu (PD, ułamek tłumienia krytycznego
                                         ## `limb_k`); puste albo 0 — sama sprężyna (zwłoki). Powalony gracz: nogi bez przerzutu ponad klip
var _limb_prev := PackedVector3Array()   ## cel napędu kończyn z poprzedniego podkroku (prędkość celu dla `limb_zeta`)
## Kolana jako zawiasy (gracz — char3d.gd `_rag_start`; u wrogów puste): po cztery cząstki na nogę — biodro, kolano, kostka, palce.
var knee_legs := PackedInt32Array()
var knee_rest := PackedVector3Array()    ## po dwa na nogę, w układzie miednicy spoczynku (`pelvis`): przód kolana i linia biodro–kostka
var knee_pelvis := PackedInt32Array()    ## cząstki układu miednicy: biodra, kręgosłup, lewe udo, prawe udo
var knee_swivel := 0.0                   ## rad: kolano najdalej tyle od przodu z miednicy wokół linii biodro–kostka (obrót uda w biodrze)
var knee_ankle := 0.0                    ## rad: palce najdalej tyle od przodu kolana wokół osi goleni (skręt stopy)
var tether := INF                        ## m: najdalej tyle w poziomie środek tułowia od środka pozy animowanej (powalony gracz leży tam,
                                         ## gdzie jego ciało 2D — tam go podnoszą); INF bez uwięzi (zwłoki)
var tether_drop := INF                   ## m: środek tułowia najniżej tyle pod środkiem pozy animowanej (powalony na wąskim słupie zwisa
                                         ## przez krawędź, ale nie spada na dolny grunt — ciało 2D zostaje na górze)
var over_drop := false                   ## środek tułowia nad uskokiem o co najmniej DROP_EDGE (enemy3d.gd kończy wtedy choreografię upadku)
var _ground := {}                        ## Vector2i(kolumna, wiersz) → px wierzchu pierwszego kafla od tego wiersza w dół (`_top_from`)
var _planks := {}                        ## kolumna → px w pionie (płaszczyzna gry, w dół): spód kładki nad głową ciała z granicami głębi (przepuszcza je w dół, `_plank_push`)
var _steps_near := false                 ## …albo lity kafel, w którym ciało było w chwili śmierci (`_ignore`): dla broni zwłok to dalej stopień
var _walls_near := false                 ## lity kafel w zasięgu skóry (inaczej kule i punkty skóry sprawdzają tylko grunt)

func _init(kind_name: String, sk: Skeleton3D, kick: Vector3, height: float, world: Space = null) -> void:
	kind = kind_name
	impulse = kick
	awake_frame = Engine.get_process_frames()
	if sk == null:
		soft_height = maxf(height, 0.04)
		_soft = Soft.new(0.52 if kind == "leech" else 0.32)
		return
	var rig: Dictionary = RIGS["trzosek"] if kind == "trzosek" else (RIGS["lupacz"] if kind == "lupacz" else RIGS["mixamo"])
	var prefix := String(rig["prefix"])
	var s := maxf(height, 0.2) / float(rig["ref"])
	var index := {}
	for t in rig["torso"]:
		var b := sk.find_bone(prefix + String(t[0]))
		if b < 0:
			continue
		index[String(t[0])] = bones.size()
		rigid.append(bones.size())
		_particle(b, -1, float(t[1]) * s, 0.0)
	for chain in rig["chains"]:
		var names: Array = chain[0]
		if not index.has(String(names[0])):
			continue
		var p: int = index[String(names[0])]
		var chain_id := chain_root.size()
		chain_root.append(p)
		for k in range(1, names.size()):
			var b := sk.find_bone(prefix + String(names[k]))
			if b < 0:
				break
			links.append(bones.size())
			if String(names[0]) in (rig["legs"] as Array):
				legs.append(bones.size())
			joints.append(bones[p])
			_particle(b, p, float((chain[1] as Array)[k - 1]) * s, float(chain[2]))
			chain_of[bones.size() - 1] = chain_id
			p = bones.size() - 1
	space = world
	if space != null and rigid.size() >= 3:
		space.join(self)

func _particle(bone: int, from: int, size: float, angle: float) -> void:
	bones.append(bone)
	parent.append(from)
	radius.append(size)
	cone.append(angle)
	reach.append(0.0)
	chain_of.append(-1)

## Środek kuli kolizji cząstki: staw albo, na końcu łańcucha, punkt dalej wzdłuż ostatniego odcinka.
func _sphere(i: int, p: Vector3) -> Vector3:
	if reach[i] <= 0.0:
		return p
	var link := p - pos[parent[i]]
	return p + link * (reach[i] / maxf(link.length(), 1e-4))

## Pełne ciało (tułów co najmniej z trzech stawów); bez niego enemy3d.gd zostaje przy samej pozie animowanej.
func valid() -> bool:
	return _soft == null and rigid.size() >= 3

## Jedna klatka: cele z pozy animowanej, symulacja, korekta tułowia (`tilt`) i obrót kości łańcuchów.
## frame: układ gruntu w przestrzeni węzła wroga; weight / torso_weight: udział fizyki w kończynach i tułowiu (0 — sama animacja);
## torso_k: napęd tułowia ku pozie animowanej (1/s²); free: 0 — napęd ciągnie też położenie (choreografia upadku), 1 — tylko obrót
## (gdzie ciało leży, decydują ciężar, tarcie i przeszkody); limb: udział napędu kończyn (LIMB_K) — 0 to martwe mięśnie.
## hold: ciało wylądowało wcześniej niż w animacji (na zwłokach, pomoście) — poza odniesienia zostaje ta z chwili lądowania, reszta
## upadku z animacji (kopnięcia, przewrót) nie steruje już stożkami ani napędami.
## tilt = null: korekta tułowia idzie na kości-korzenie szkieletu (postać gracza — model bez węzła przechyłu). poser: obiekt z
## `_point_bone(kość, dziecko, cel)` w przestrzeni szkieletu (domyślnie `actor`, jak w enemy3d.gd; gracz — char3d.gd).
func apply(actor: Node3D, sk: Skeleton3D, tilt: Node3D, frame: Transform3D, dt: float, weight: float, torso_weight: float, airborne: bool, torso_k: float, free := 0.0, limb := 1.0, hold := false, poser: Object = null) -> void:
	var to := frame.affine_inverse() * actor.global_transform.affine_inverse() * sk.global_transform
	var goal := PackedVector3Array()
	goal.resize(bones.size())
	for i in bones.size():
		goal[i] = to * sk.get_bone_global_pose(bones[i]).origin
	_tip_goal.resize(tip_bone.size())
	var poses := {}
	for k in tip_bone.size():
		var b := tip_bone[k]
		if not poses.has(b):
			poses[b] = to * sk.get_bone_global_pose(b)
		_tip_goal[k] = (poses[b] as Transform3D) * tip_local[k]
	var live := Transform3D.IDENTITY         # poza animowana → zamrożona (hold)
	if hold:
		if _held.size() != goal.size():
			_held = goal.duplicate()
			_held_tips = _tip_goal.duplicate()
			_held_rot = Quaternion.IDENTITY
		var cl := _centroid(goal)
		var cf := _centroid(_held)
		_held_rot = _fit_rotation(goal, cl, _held, cf, _held_rot)
		live = Transform3D(Basis(_held_rot), cf - Basis(_held_rot) * cl)
		goal = _held
		_tip_goal = _held_tips.duplicate()
	place((space.plane if space != null else Transform3D.IDENTITY) * actor.global_transform * frame)
	var gravity := frame.basis.inverse() * (actor.global_transform.basis.inverse() * Vector3.DOWN).normalized() * (0.0 if airborne else 9.81)
	step(goal, dt, gravity, torso_k, free, limb)
	while warm > 0:
		warm -= 1
		vel.fill(Vector3.ZERO)
		step(goal, minf(dt, SUBSTEP), gravity, torso_k, free, limb)
	var correction := Transform3D.IDENTITY.interpolate_with(torso * live, torso_weight)
	if tilt != null:
		tilt.transform = (frame * correction * frame.affine_inverse()) * tilt.transform
	else:
		move_roots(sk, to.affine_inverse() * correction * to)
	rest_rotations.clear()
	for id in joints:
		rest_rotations.append(sk.get_bone_pose_rotation(id))
	to = frame.affine_inverse() * actor.global_transform.affine_inverse() * sk.global_transform
	var inv := to.basis.inverse()
	for i in links:
		var p := parent[i]
		var dir := (correction.basis * (goal[i] - goal[p])).lerp(pos[i] - pos[p], weight)
		if dir.length_squared() > 1e-9:
			(actor if poser == null else poser)._point_bone(bones[p], bones[i], sk.get_bone_global_pose(bones[p]).origin + inv * dir)

## Układ miednicy z czterech punktów: x od lewego do prawego uda, y od bioder ku kręgosłupowi (prostopadle do x).
static func pelvis(hips: Vector3, spine: Vector3, l_up: Vector3, r_up: Vector3) -> Basis:
	var x := (r_up - l_up).normalized()
	var y := spine - hips
	y = (y - x * y.dot(x)).normalized()
	return Basis(x, y, x.cross(y))

## Przód kolana bez obrotu uda w biodrze: przód spoczynku `front_p` (układ miednicy) niesiony najkrótszym obrotem linii biodro–kostka
## ze spoczynku (`line_p`, układ miednicy) do bieżącej (`line`).
static func hip_front(pel: Basis, line: Vector3, front_p: Vector3, line_p: Vector3) -> Vector3:
	var now := (pel.inverse() * line).normalized()
	if now.dot(line_p) < -0.999:
		return pel * front_p
	return pel * (Quaternion(line_p, now) * front_p)

## Kolano jako zawias: obraca kolano `k` wokół linii biodro `h` – kostka `a` (długości obu odcinków bez zmian) tak, żeby odchodziło od
## niej najdalej `limit` rad od kierunku `front`. Przeprost (kolano za linią) i wygięcie w bok wracają ku przodowi.
static func swivel_knee(h: Vector3, k: Vector3, a: Vector3, front: Vector3, limit: float) -> Vector3:
	var line := a - h
	if line.length_squared() < 1e-8:
		return k
	line = line.normalized()
	var base := h + line * (k - h).dot(line)
	var p := k - base
	var f := front - line * front.dot(line)
	if p.length_squared() < 1e-12 or f.length_squared() < 1e-8:
		return k
	var e := f.signed_angle_to(p, line)
	var c := clampf(e, -limit, limit)
	return k if absf(c - e) < 1e-5 else base + p.rotated(line, c - e)

## Przód kolana do pomiaru skrętu stopy: kierunek ugięcia (kolano od linii biodro–kostka), przy prawie prostej nodze — `front`.
static func knee_dir(h: Vector3, k: Vector3, a: Vector3, front: Vector3) -> Vector3:
	var line := (a - h).normalized()
	var p := k - h - line * (k - h).dot(line)
	var f := front - line * front.dot(line)
	var s := smoothstep(0.005, 0.03, p.length())                # m: ok. 1°…8° zgięcia
	return p.normalized() * s + f.normalized() * (1.0 - s)

## Palce `t` najdalej `limit` rad od przodu kolana `front` wokół osi goleni `k`→`a` (odległość od kostki bez zmian).
static func clamp_toe(k: Vector3, a: Vector3, t: Vector3, front: Vector3, limit: float) -> Vector3:
	var s := (a - k).normalized()
	var d := t - a
	var dp := d - s * d.dot(s)
	var f := front - s * front.dot(s)
	if dp.length_squared() < 1e-10 or f.length_squared() < 1e-8:
		return t
	var e := f.signed_angle_to(dp, s)
	var c := clampf(e, -limit, limit)
	return t if absf(c - e) < 1e-5 else a + d.rotated(s, c - e)

## Przekształcenie całego szkieletu w jego przestrzeni (`xf`): na każdą kość bez rodzica (biodra i luźne korzenie) — jak przechył
## węzła modelu, ale w pozie kości.
static func move_roots(sk: Skeleton3D, xf: Transform3D) -> void:
	if xf.is_equal_approx(Transform3D.IDENTITY):
		return
	for b in sk.get_bone_count():
		if sk.get_bone_parent(b) >= 0:
			continue
		var g := xf * sk.get_bone_global_pose(b)
		sk.set_bone_pose_position(b, g.origin)
		sk.set_bone_pose_rotation(b, g.basis.get_rotation_quaternion())

## Pchnięcie leżącego ciała (trafienie powalonego): prędkość jak przy śmierci — tułów TORSO_KICK, kończyny całe; budzi uśpione.
func push(kick: Vector3) -> void:
	if pos.is_empty():
		impulse += kick
		return
	for i in pos.size():
		vel[i] += kick * (TORSO_KICK if parent[i] < 0 else 1.0)
	_still_pos = PackedVector3Array()
	_still = 0.0
	asleep = false

## m: o ile niżej od gruntu układu leży podpora w punkcie płaszczyzny gry `x_m` od początku układu (w osi x gry) — 0 na równym, DROP_ROWS
## kafli przy przepaści. Po `place`; bez kafli mapy zawsze 0 (wybór strony upadku powalonego: na podporę, nie z pomostu).
func drop_at(x_m: float) -> float:
	if not world_ok or space == null or not space.cells.is_valid():
		return 0.0
	var top := _top_from(floori((_to_plane.origin.x + x_m) / PX / TILE), _floor_row())
	return maxf(top - _floor_px, 0.0) * PX

## Układ gruntu → płaszczyzna gry (m) w tej klatce; testy ustawiają go bez węzła wroga.
func place(to_plane: Transform3D) -> void:
	_to_plane = to_plane
	_from_plane = to_plane.affine_inverse()
	_floor_px = -(_to_plane * Vector3.ZERO).y / PX

## Symulacja jednej klatki w układzie gruntu (testy wołają ją bezpośrednio, bez szkieletu).
func step(goal: PackedVector3Array, dt: float, gravity: Vector3, torso_k: float, free := 0.0, limb := 1.0) -> void:
	var n := bones.size()
	awake_frame = Engine.get_process_frames()
	if pos.is_empty():
		pos = goal.duplicate()
		_goal_prev = goal.duplicate()
		vel.resize(n)
		touched.resize(n)
		_center = _centroid(goal)
		_span = 0.01
		for i in n:
			_span = maxf(_span, goal[i].distance_to(_center))
		for i in n:
			vel[i] = impulse * (TORSO_KICK if parent[i] < 0 else clampf(goal[i].distance_to(_center) / _span, 0.2, 1.0))
		_floor_px = -(_to_plane * Vector3.ZERO).y / PX
		_find_walls()
		for i in n:
			var w := _to_plane * goal[i]
			var cell := Vector2i(floori(w.x / PX / TILE), floori(-w.y / PX / TILE))
			if own_px == INF or absf((float(cell.x) + 0.5) * TILE - (_to_plane * Vector3.ZERO).x / PX) < own_px + 0.5 * TILE:
				if depth.y < INF and parent[i] >= 0 and cell.y == _floor_row() - 1 and world_ok and space != null and space.cells.is_valid() and _cell(cell.x, cell.y) > 0.0 and _cell(cell.x, cell.y) < 1.0:
					continue
				_ignore[cell] = parent[i] < 0 or bool(_ignore.get(cell, false))
		if depth.y < INF and world_ok and space != null and space.cells.is_valid():      # szeroki Rzeźnik pod kładką: przelatuje przez całą deskę, a nie zawisa barkiem na jej sąsiednim kaflu
			for cell: Vector2i in _ignore.keys():
				if cell.y < _floor_row() - 1 and _cell(cell.x, cell.y) > 0.0 and _cell(cell.x, cell.y) < 1.0:
					_planks[cell.x] = (float(cell.y) + _cell(cell.x, cell.y)) * TILE
					for side in [-1, 1]:
						for i in range(1, DECK_SPAN + 1):
							var next := Vector2i(cell.x + side * i, cell.y)
							if _cell(next.x, next.y) <= 0.0 or _cell(next.x, next.y) >= 1.0:
								break                # koniec deski albo mur, do którego dochodzi: mur dalej zatrzymuje ciało
							_ignore[next] = _ignore.get(next, false)
							_planks[next.x] = (float(next.y) + _cell(next.x, next.y)) * TILE
		if _tip_goal.size() != tip_bone.size():
			_tip_goal.resize(tip_bone.size())
		_tip_prev = _tip_goal.duplicate()
		tip_pos = _tip_goal.duplicate()
		_seg_rot.resize(n)
		_overlap.resize(n)
		_slid.resize(n)
		_blocked.resize(n)
		_publish()
	_floor_px = -(_to_plane * Vector3.ZERO).y / PX
	_cells_age += dt
	if _cells_age > CELLS_TTL:
		_cells.clear()
		_ground.clear()
		_cells_age = 0.0
		_find_walls()
	_gather_bodies()
	var tiles := world_ok and space != null and space.cells.is_valid()
	edge = tiles and _drop_near(world_box.grow(TIP_SPAN))
	_walls_near = tiles and (edge or _solid_near(world_box.grow(TIP_SPAN)))
	_steps_near = depth.y < INF and (_walls_near or tiles and _ignore.keys().any(func(c: Vector2i) -> bool: return c.y < _floor_row() and _cell(c.x, c.y) > 0.0))
	if dt <= 0.0:
		return
	var steps := clampi(ceili(dt / SUBSTEP - 0.001), 1, MAX_SUBSTEPS)
	var h := minf(dt / steps, SUBSTEP)
	var ref := _goal_prev.duplicate()
	var ref_last := PackedVector3Array()
	var start := PackedVector3Array()
	start.resize(n)
	var rtip := PackedVector3Array()
	rtip.resize(tip_bone.size())
	var muscle := PackedVector3Array()
	muscle.resize(n)
	_limp_cone = CONE_LIMP * (1.0 - limb)
	supported = false
	max_speed = 0.0
	torso_speed = 0.0
	for s in steps:
		var f := float(s + 1) / steps
		ref_last = ref.duplicate()
		for i in n:
			ref[i] = _goal_prev[i].lerp(goal[i], f)
			start[i] = pos[i]
		for k in rtip.size():
			rtip[k] = _tip_prev[k].lerp(_tip_goal[k], f)
		_slid.fill(0.0)
		_was_blocked = _blocked.duplicate()
		_blocked.fill(0)
		touched.fill(0)
		_measure_overlap()
		var c0 := _centroid(ref)
		var drift := (_center - c0) * free
		var blocked := false
		for i in rigid:
			blocked = blocked or _was_blocked[i] == 1
		var damp := 2.0 * sqrt(torso_k) * DRIVE_ZETA * (1.0 - free)
		for i in rigid:
			var drive := (ref[i] + drift - pos[i]) * torso_k + ((ref[i] - ref_last[i]) / h - vel[i]) * damp
			if blocked:
				drive = drive.limit_length(DRIVE_MAX)
			pos[i] += vel[i] * h + (gravity + drive) * h * h
		_match(ref, c0)
		var r := Basis(_rot)
		muscle.fill(Vector3.ZERO)
		var zeta := limb_zeta.size() == n
		if zeta and _limb_prev.size() != n:
			_limb_prev.resize(n)
			for i in links:
				_limb_prev[i] = r * (ref_last[i] - c0) + _center
		for i in links:
			var target := r * (ref[i] - c0) + _center
			muscle[i] = (target - pos[i]) * (limb_k * limb * h * h)
			if zeta and limb_zeta[i] > 0.0:
				# PD: prędkość cząstki dąży do prędkości celu (ruch tułowia + klip), więc kopnięcie nogi z klipu nie przelatuje celu
				# i nie szarpie tułowia; c·h < 1 przy limb_k do ok. 900 1/s²
				var c := 2.0 * limb_zeta[i] * sqrt(limb_k * limb)
				muscle[i] += ((target - _limb_prev[i]) / h - vel[i]) * (c * h * h)
				_limb_prev[i] = target
			pos[i] += vel[i] * h + gravity * h * h
		if free > 0.0 and limb > 0.0:
			# po lądowaniu mięśnie zmieniają tylko pozę: bez przesunięcia i obrotu całego ciała (kopnięcie nogi z animacji nie wyrzuca zwłok)
			var part := _rigid_part(muscle)
			for i in n:
				muscle[i] -= ((part[0] as Vector3) + (part[1] as Vector3).cross(pos[i] - part[2])) * free
		for i in n:
			pos[i] += muscle[i]
		if tether < INF or tether_drop < INF:
			_tether(c0)
		_solve_knees()                       # przed kolizjami: ściana i zwłoki wygrywają z zawiasem kolana
		for iteration in ITERATIONS:
			_solve_links(ref)
			_match(ref, c0)
			for i in n:
				var push := _contact(i, pos[i], start[i], ref[i], iteration == ITERATIONS - 1)
				pos[i] += push
			_solve_tips(ref, rtip, c0, iteration == ITERATIONS - 1)
		_match(ref, c0)
		_settle_torso(start, ref)
		_solve_links(ref, false)
		# ciało nad uskokiem: cząstki w powietrzu mają mały opór, a oparte o górną półkę (nogi na pomoście, tułów zwisa) nie trzymają
		# całego ciężaru tarciem lepkim — zostaje tylko tarcie Coulomba styku (MU), więc ciało zsuwa się z krawędzi jak w świecie
		var ledge := ground_y(_center) + DROP_EDGE if over_drop else INF
		if depth.y < INF:                        # tułów to bryła: jego cząstki dostają największe cofnięcie
			var most := 0.0
			for i in rigid:
				most = _slid[i] if absf(_slid[i]) > absf(most) else most
			for i in rigid:
				_slid[i] = most
		for i in n:
			var moved := pos[i] - start[i]
			var o := _overlap[i]
			if o != Vector3.ZERO:
				var on := o.normalized()
				moved -= on * clampf(moved.dot(on), 0.0, o.length())
			if _slid[i] != 0.0:
				moved.z -= signf(_slid[i]) * clampf(moved.z * signf(_slid[i]), 0.0, absf(_slid[i]))
			var v := (moved / h).limit_length(MAX_SPEED)
			var air := AIR_DRAG if over_drop and touched[i] == 0 else 1.0
			v *= exp(-(DRAG.x if parent[i] < 0 else DRAG.y) * air * h)
			if touched[i] == 1 and (ledge == INF or ground_y(pos[i]) <= ledge):
				v *= exp(-FRICTION * h)
			vel[i] = v
		_damp_limp(exp(-LIMP_DRAG * free * h))
		for i in n:
			max_speed = maxf(max_speed, vel[i].length())
			if parent[i] < 0:
				torso_speed = maxf(torso_speed, vel[i].length())
	_goal_prev = goal.duplicate()
	_tip_prev = _tip_goal.duplicate()
	var c1 := _centroid(goal)
	torso = Transform3D(Basis(_rot), _center - Basis(_rot) * c1)
	over_drop = edge and ground_y(_center) < -DROP_EDGE
	if not tip_bone.is_empty():
		_segments(goal)
		for k in tip_bone.size():
			tip_pos[k] = _tip_at(k, _tip_goal[k], goal, c1)
	var moved := 0.0
	if _still_pos.size() == n:
		for i in n:
			moved = maxf(moved, pos[i].distance_squared_to(_still_pos[i]))
	if _still_pos.size() != n or moved > SLEEP_MOVE * SLEEP_MOVE:
		_still_pos = pos.duplicate()
		_still = 0.0
	else:
		_still += dt
	asleep = _still >= SLEEP_TIME
	_publish()

## Ciało oparło się o stopień albo ścianę i leży na równym gruncie (bez uskoku): klip upadku o tym nie wie, więc układają je dopiero styki.
func propped() -> bool:
	return int(contacts["wall"]) > 0 and not edge

## Noga jeszcze opada: jej cząstka jest bez styku, z wolnym miejscem pod spodem i wciąż w ruchu w dół. Trzymana stawem albo oparta już się nie rusza.
func leg_falling() -> bool:
	for i in legs:
		if touched[i] == 0 and vel[i].y < -FALL_SPEED and pos[i].y - radius[i] - ground_y(pos[i]) > FALL_GAP:
			return true
	return false

## Uwięź (`tether`): środek tułowia w poziomie (x, z układu gruntu) najdalej `tether` od środka pozy animowanej `c0`, a w pionie najniżej
## `tether_drop` pod nim; nadmiar cofa całe ciało, a prędkość z tego cofnięcia (przed kolizjami — ściana wygrywa) gasi ruch na zewnątrz
## jak styk.
func _tether(c0: Vector3) -> void:
	var off := _centroid(pos) - c0
	var back := Vector3(0.0, maxf(-tether_drop - off.y, 0.0), 0.0)
	off.y = 0.0
	var excess := off.length() - tether
	if excess > 0.0:
		back -= off.normalized() * excess
	if back == Vector3.ZERO:
		return
	for i in pos.size():
		pos[i] += back

## Tłumienie odkształcenia (Müller i in. 2007, PBD §3.5): prędkość każdej cząstki zbliża się do ruchu sztywnego całego ciała
## (środek masy + obrót), więc gasną drgania kończyn względem tułowia, a ciało dalej spada, zsuwa się i przetacza bez zwolnionego tempa.
func _damp_limp(keep: float) -> void:
	if keep >= 1.0:
		return
	var part := _rigid_part(vel)
	for i in pos.size():
		var rigid_v: Vector3 = part[0] + (part[1] as Vector3).cross(pos[i] - part[2])
		vel[i] = rigid_v + (vel[i] - rigid_v) * keep

## Część sztywna pola wektorów na cząstkach (równe masy): [średnia, obrót ω, środek] — ruch całego ciała, który pole niesie.
func _rigid_part(field: PackedVector3Array) -> Array:
	var n := pos.size()
	var c := Vector3.ZERO
	var v := Vector3.ZERO
	for i in n:
		c += pos[i] / n
		v += field[i] / n
	var momentum := Vector3.ZERO
	var inertia := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	for i in n:
		var r := pos[i] - c
		momentum += r.cross(field[i] - v)
		var r2 := r.length_squared()
		inertia.x += Vector3(r2 - r.x * r.x, -r.x * r.y, -r.x * r.z)
		inertia.y += Vector3(-r.y * r.x, r2 - r.y * r.y, -r.y * r.z)
		inertia.z += Vector3(-r.z * r.x, -r.z * r.y, r2 - r.z * r.z)
	var spin := Vector3.ZERO
	if absf(inertia.determinant()) > 1e-9:
		spin = inertia.inverse() * momentum
	return [v, spin, c]

func _centroid(points: PackedVector3Array) -> Vector3:
	var c := Vector3.ZERO
	for i in rigid:
		c += points[i]
	return c / rigid.size()

## Najlepszy obrót tułowia z `from` (środek `cf`) na `to` (środek `ct`) — iteracje Müllera od `start`.
func _fit_rotation(from: PackedVector3Array, cf: Vector3, to: PackedVector3Array, ct: Vector3, start: Quaternion) -> Quaternion:
	var a := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	for i in rigid:
		var p := to[i] - ct
		var q := from[i] - cf
		a.x += p * q.x
		a.y += p * q.y
		a.z += p * q.z
	var rot := start
	for iteration in MATCH_ITERATIONS * 3:
		var r := Basis(rot)
		var omega := (r.x.cross(a.x) + r.y.cross(a.y) + r.z.cross(a.z)) / (absf(r.x.dot(a.x) + r.y.dot(a.y) + r.z.dot(a.z)) + 1e-9)
		var w := omega.length()
		if w < 1e-9:
			break
		rot = (Quaternion(omega / w, w) * rot).normalized()
	return rot

## Dopasowanie kształtu: najlepszy obrót i przesunięcie pozy animowanej tułowia do bieżących cząstek, cząstki wracają na bryłę.
func _match(ref: PackedVector3Array, c0: Vector3) -> void:
	_center = _centroid(pos)
	var a := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	for i in rigid:
		var p := pos[i] - _center
		var q := ref[i] - c0
		a.x += p * q.x
		a.y += p * q.y
		a.z += p * q.z
	for iteration in MATCH_ITERATIONS:
		var r := Basis(_rot)
		var omega := (r.x.cross(a.x) + r.y.cross(a.y) + r.z.cross(a.z)) / (absf(r.x.dot(a.x) + r.y.dot(a.y) + r.z.dot(a.z)) + 1e-9)
		var w := omega.length()
		if w < 1e-9:
			break
		_rot = (Quaternion(omega / w, w) * _rot).normalized()
	var r := Basis(_rot)
	for i in rigid:
		pos[i] = r * (ref[i] - c0) + _center

## Odcinki łańcuchów: długość z pozy animowanej i stożek wokół jej kierunku obróconego z tułowiem. cones = false: sama długość
## (przebieg końcowy po kolizjach — ściana i grunt wygrywają z napędem pozy, a staw nie rozciąga się). Korekta zawsze trafia do obu
## końców w stałych proporcjach (ROOT_SHARE, LINK_SHARE): przebieg „za przewodnikiem” (sam koniec) nie zachowuje pędu i leżące
## ciało pełzło nim po gruncie.
func _solve_links(ref: PackedVector3Array, cones := true) -> void:
	var r := Basis(_rot)
	for i in links:
		var p := parent[i]
		var rest := r * (ref[i] - ref[p])
		var link := pos[i] - pos[p]
		var target := rest
		if not cones:
			target = link * (rest.length() / link.length()) if link.length_squared() > 1e-12 else rest
		else:
			var axis := rest.cross(link)
			var angle := minf(cone[i] + _limp_cone + (CONE_GIVE if _was_blocked[i] == 1 else 0.0), rest.angle_to(link))
			target = rest.rotated(axis.normalized(), angle) if axis.length_squared() > 1e-12 else rest
		var error := link - target
		var share := ROOT_SHARE if parent[p] < 0 else LINK_SHARE
		pos[p] += error * share
		pos[i] -= error * (1.0 - share)

## Kolana jako zawiasy (`knee_legs`): kolano obraca się wokół linii biodro–kostka najwyżej `knee_swivel` od przodu z miednicy — bez
## przeprostu i wygięcia w bok, które zostawiały stożki odcinków — a palce wokół osi goleni najwyżej `knee_ankle` od przodu kolana.
## Długości odcinków bez zmian.
func _solve_knees() -> void:
	if knee_legs.is_empty():
		return
	var pel := pelvis(pos[knee_pelvis[0]], pos[knee_pelvis[1]], pos[knee_pelvis[2]], pos[knee_pelvis[3]])
	for j in knee_legs.size() / 4:
		var h := pos[knee_legs[4 * j]]
		var ki := knee_legs[4 * j + 1]
		var a := pos[knee_legs[4 * j + 2]]
		var ti := knee_legs[4 * j + 3]
		var front := hip_front(pel, a - h, knee_rest[2 * j], knee_rest[2 * j + 1])
		pos[ki] = swivel_knee(h, pos[ki], a, front, knee_swivel)
		pos[ti] = clamp_toe(pos[ki], a, pos[ti], knee_dir(h, pos[ki], a, front), knee_ankle)

## Obrót każdego odcinka kończyny z pozy animowanej do symulowanej, po kolei od tułowia — jak `_point_bone` w enemy3d.gd: kość
## odcinka najpierw niesie obrót rodzica (tułowia albo poprzedniego odcinka), potem najkrótszy obrót na kierunek cząstek.
func _segments(ref: PackedVector3Array) -> void:
	var r := Basis(_rot)
	for i in links:
		var p := parent[i]
		var base: Basis = r if parent[p] < 0 else _seg_rot[p]
		var rest := (base * (ref[i] - ref[p])).normalized()
		var now := (pos[i] - pos[p]).normalized()
		_seg_rot[i] = (Basis(Quaternion(rest, now)) if rest.dot(now) < 0.99999 else Basis.IDENTITY) * base

## Punkt skóry w stanie symulowanym (układ gruntu); `_segments` liczy obroty odcinków.
func _tip_at(k: int, ref_tip: Vector3, ref: PackedVector3Array, c0: Vector3) -> Vector3:
	var s := tip_seg[k]
	if s < 0:
		return Basis(_rot) * (ref_tip - c0) + _center
	var a := parent[s]
	return pos[a] + _seg_rot[s] * (ref_tip - ref[a])

## Punkty skóry kontra grunt (y ≥ 0, za krawędzią podpora z kafli — `ground_y`) i kafle mapy, z tarciem: pchnięcie skóry tułowia przesuwa bryłę, skóry kończyny — końce odcinka
## wg `tip_t`.
func _solve_tips(ref: PackedVector3Array, rtip: PackedVector3Array, c0: Vector3, count: bool) -> void:
	if rtip.is_empty():
		return
	_segments(ref)
	for k in rtip.size():
		var loose := tip_loose[k] == 1
		if not _walls_near and (loose or tip_pos[k].y > TIP_LOW):
			continue
		var at := _tip_at(k, rtip[k], ref, c0)
		var push := Vector3.ZERO
		var g := ground_y(at)
		if at.y < g and not loose:
			push.y = g - at.y
			if count: contacts["floor"] += 1
		var slide := 0.0 if loose else _depth_push(at, TIP_R)
		push.z += slide
		var s := tip_seg[k]
		if _walls_near:
			var wall := _world_push(TIP_R, at + push, tip_pos[k], s < 0 and not loose)
			if loose:
				wall.y = 0.0
			if s >= 0 and depth.y < INF:             # długie ręce Rzeźnika: pazur głęboko w murze wychodzi w kilku klatkach, a nie wyrzuca łokcia o pół metra
				wall = wall.limit_length(WALL_PUSH)
			if wall != Vector3.ZERO:
				push += wall
				if s >= 0:
					_blocked[s] = 1
				if count: contacts["wall"] += 1
		if push == Vector3.ZERO:
			continue
		push += _friction(push, at + push - tip_pos[k])        # skóra na gruncie trzyma (inaczej ciało sunie jak po lodzie)
		if s < 0:
			# skóra tułowia: pchnięcie w miejscu styku — najbliższy staw bierze całe, dalsze coraz mniej (dopasowanie kształtu robi z tego
			# obrót bryły), więc ciało oparte jednym końcem (głową o grunt, biodrem o krawędź) przewraca się, a nie stoi na nim jak na cokole
			var near := INF
			for i in rigid:
				near = minf(near, pos[i].distance_to(at))
			var mean := 0.0
			for i in rigid:
				var wgt := 1.0 / (1.0 + pow((pos[i].distance_to(at) - near) / TIP_SPREAD, 2.0))
				pos[i] += push * wgt
				_slid[i] += slide * wgt
				mean += wgt / rigid.size()
				if wgt > 0.5:
					touched[i] = 1
			_center += push * mean
			continue
		var a := parent[s]
		var t := tip_t[k]
		var w := (1.0 - t) * (1.0 - t) + t * t
		pos[a] += push * ((1.0 - t) / w)
		pos[s] += push * (t / w)
		_slid[a] += slide * ((1.0 - t) / w)
		_slid[s] += slide * (t / w)
		touched[s] = 1

## Lity kafel ponad gruntem układu w pudle płaszczyzny gry (m) — poza kaflami z chwili śmierci.
func _solid_near(box: AABB) -> bool:
	for c in range(floori(box.position.x / PX / TILE), floori(box.end.x / PX / TILE) + 1):
		for row in range(floori(-box.end.y / PX / TILE), floori(-box.position.y / PX / TILE) + 1):
			if float(row) * TILE >= _floor_px - 1.0 or _ignore.has(Vector2i(c, row)):
				continue
			if _cell(c, row) > 0.0:
				return true
	return false

## Korekta wyjścia cząstki z gruntu, kafli mapy i innych zwłok (układ gruntu). count: licz styki (ostatnia iteracja).
func _contact(i: int, p: Vector3, before: Vector3, reference: Vector3, count: bool) -> Vector3:
	var push := Vector3.ZERO
	var centre := _sphere(i, p)
	var floor_y := minf(ground_y(centre) + radius[i], reference.y + centre.y - p.y)
	if centre.y < floor_y:
		push.y = floor_y - centre.y
		touched[i] = 1
		if count: contacts["floor"] += 1
	var slide := _depth_push(centre, radius[i])
	push.z += slide
	_slid[i] += slide
	if not _planks.is_empty():
		push.y -= _plank_push(centre + push, radius[i])
	if _walls_near:
		var wall := _world_push(radius[i], centre + push, _sphere(i, before), parent[i] < 0)
		if parent[i] >= 0 and depth.y < INF:
			wall = wall.limit_length(WALL_PUSH)
		if wall != Vector3.ZERO:
			push += wall
			touched[i] = 1
			_blocked[i] = 1
			if count: contacts["wall"] += 1
	for j in _other_pos.size():
		var d := centre + push - _other_pos[j]
		var reach := radius[i] + _other_r[j]
		var l2 := d.length_squared()
		if l2 >= reach * reach:
			continue
		var l := sqrt(l2)
		var normal := d / l if l > 1e-5 else Vector3.UP
		push += normal * minf(reach - l, BODY_PUSH) * _other_share[j]
		touched[i] = 1
		_blocked[i] = 1
		if normal.y > 0.5 and parent[i] < 0:
			supported = true
		if count: contacts["body"] += 1
	return push + _friction(push, p + push - before)

## m w dół: kula o promieniu `size`, która w chwili śmierci była w kładce nad głową albo nad nią, schodzi pod jej spód, a nie zawisa na desce.
func _plank_push(p: Vector3, size: float) -> float:
	var w := _to_plane * p
	return clampf(w.y + size + float(_planks.get(floori(w.x / PX / TILE), -INF)) * PX, 0.0, PLANK_PUSH)

## m w osi z: powrót kuli o promieniu `size` w granice głębi (`depth`) — ciało, które przy murze osuwa się bokiem do kamery, nie kładzie
## nogi ani dłoni przed krawędzią gruntu.
func _depth_push(p: Vector3, size: float) -> float:
	if depth.y == INF:
		return 0.0
	var past := clampf(p.z, depth.x + size, depth.y - size) - p.z
	if past == 0.0:
		return 0.0
	var low := p.y
	if _walls_near and low >= DEPTH_LOW:       # ręka oparta o wierzch stopnia: wysokość liczy się od niego
		low -= step_top(p)
	if low >= DEPTH_LOW:
		return 0.0
	var most := DEPTH_PUSH * minf((DEPTH_LOW - low) / DEPTH_FADE, 1.0)
	return clampf(past, -most, most)

## m, układ gruntu: wierzch pierwszego kafla pod `p` ponad gruntem układu; 0 — sam grunt.
func step_top(p: Vector3) -> float:
	var w := _to_plane * p
	var col := floori(w.x / PX / TILE)
	var y := -w.y / PX
	var row := floori(y / TILE)
	var full := _cell(col, row)
	if full > 0.0 and full < 1.0 and y > (float(row) + full) * TILE:      # pod cienką płytą: jej wierzch jest nad punktem
		row += 1
	for r in range(row, _floor_row()):
		if _cell(col, r) > 0.0:
			return (_floor_px - float(r) * TILE) * PX
	return 0.0

## Nakładanie kul na inne zwłoki przed podkrokiem (ciało zginęło w trupie): jego usuwanie przesuwa bez prędkości, więc ciało wychodzi
## z trupa w kilku klatkach (BODY_PUSH) bez kopnięcia. Tułów to bryła — wszystkie jego cząstki dostają największe nakładanie stawu tułowia.
func _measure_overlap() -> void:
	_overlap.fill(Vector3.ZERO)
	if _other_pos.is_empty():
		return
	var torso_out := Vector3.ZERO
	for i in pos.size():
		var centre := _sphere(i, pos[i])
		var out := Vector3.ZERO
		for j in _other_pos.size():
			var d := centre - _other_pos[j]
			var reach := radius[i] + _other_r[j]
			var l2 := d.length_squared()
			if l2 < reach * reach:
				var l := sqrt(l2)
				out += (d / l if l > 1e-5 else Vector3.UP) * (reach - l) * _other_share[j]
		_overlap[i] = out
		if parent[i] < 0 and out.length_squared() > torso_out.length_squared():
			torso_out = out
	for i in rigid:
		_overlap[i] = torso_out

## Tarcie styku (PBD, Coulomb): ruch styczny w tym podkroku do MU × głębokości wypchnięcia znika całkiem, większy maleje o tyle.
func _friction(push: Vector3, moved: Vector3) -> Vector3:
	var depth := push.length()
	if depth < 1e-6:
		return Vector3.ZERO
	var n := push / depth
	var slide := moved - n * moved.dot(n)
	var length := slide.length()
	if length < 1e-7:
		return Vector3.ZERO
	return -slide * minf(1.0, MU * depth / length)

## Wyjście kuli o promieniu `size` m z litych kafli (koło w płaszczyźnie gry) i z pomostów od góry. Kafle gruntu układu i niższe
## pomija tam, gdzie pod kulą leży grunt układu (płaszczyzna y = 0). torso: styk od góry podpiera tułów (`supported`).
func _world_push(size: float, p: Vector3, before: Vector3, torso: bool) -> Vector3:
	var w := _to_plane * p
	var x := w.x / PX
	var y := -w.y / PX
	var r := size / PX
	var was := -(_to_plane * before).y / PX
	var moved := false
	# kafle gruntu układu i niższe pomijamy tam, gdzie ciało leży na płaszczyźnie gruntu; za krawędzią (`edge`) biorą udział w kolizji —
	# róg pomostu albo stopnia podpiera i obraca ciało, a niższy grunt i pomosty je łapią
	var plane_here := not edge or _support_px(x, y) <= _floor_px + DROP_MIN
	for c in range(floori((x - r) / TILE), floori((x + r) / TILE) + 1):
		for row in range(floori((y - r) / TILE), floori((y + r) / TILE) + 1):
			var top := float(row) * TILE
			if (plane_here and top >= _floor_px - 1.0) or _ignore.has(Vector2i(c, row)):
				continue
			var shape := _cell(c, row)
			if shape <= 0.0:
				continue
			# pomost to płyta grubości `shape` kafla od wierzchu, twarda z każdej strony jak deska: ciało za jej końcem opiera się o róg
			# i czoło, a zwisające pod nią nie przechodzi przez nią w górę (w symulacji 2D pomost przepuszcza od dołu tylko postacie)
			var bottom := top + TILE * minf(shape, 1.0)
			var bx := clampf(x, float(c) * TILE, float(c + 1) * TILE)
			var by := clampf(y, top, bottom)
			var d := Vector2(x - bx, y - by)
			var dist := d.length()
			if dist >= r:
				continue
			var out := d / dist * (r - dist) if dist > 1e-4 else _exit(c, row, x, y, r)
			if dist <= 1e-4 and shape < 1.0:
				out = Vector2(0.0, top - r - y) if was <= (top + bottom) * 0.5 else Vector2(0.0, bottom + r - y)
			x += out.x
			y += out.y
			moved = true
			if out.y < -0.01 and torso:
				supported = true
	if not moved:
		return Vector3.ZERO
	return _from_plane.basis * Vector3((x - w.x / PX) * PX, -(y + w.y / PX) * PX, 0.0)

## Środek cząstki w litym kaflu: wyjście najbliższą odsłoniętą ścianą (bez sąsiada litego), a bez takiej — w górę.
func _exit(c: int, row: int, x: float, y: float, r: float) -> Vector2:
	if c >= _side.y and row < _floor_row():     # w swoim murze (`_find_walls`): na stronę ciała, choćby z drugiego końca
		return Vector2(float(_side.y) * TILE - r - x, 0.0)
	if c <= _side.x and row < _floor_row():
		return Vector2(float(_side.x + 1) * TILE + r - x, 0.0)
	var best := Vector2(0.0, float(row) * TILE - r - y)
	var best_d := INF
	var faces := [[Vector2i(-1, 0), Vector2(float(c) * TILE - r - x, 0.0)], [Vector2i(1, 0), Vector2(float(c + 1) * TILE + r - x, 0.0)],
			[Vector2i(0, -1), Vector2(0.0, float(row) * TILE - r - y)], [Vector2i(0, 1), Vector2(0.0, float(row + 1) * TILE + r - y)]]
	for face in faces:
		var side: Vector2i = face[0]
		if _cell(c + side.x, row + side.y) >= 1.0:
			continue
		var out: Vector2 = face[1]
		if out.length() < best_d:
			best_d = out.length()
			best = out
	return best

## px: wierzch podpory pod punktem (`x_px`, `y_px`; płaszczyzna gry, y w dół) — pierwszy kafel (bryła albo pomost) pod punktem, nie wyżej
## niż wiersz pod stopami (kafle wyżej to ściany `_world_push`): na gruncie układu jego wierzch, za krawędzią i pod pomostem grunt niżej.
## Punkt w bryle albo w płycie pomostu głębiej niż UNDER_DECK: wierzch tego kafla, gdy jest odsłonięty i bliżej niż odsłonięty bok (skóra
## wbita w dolny grunt albo w deskę), inaczej INF — punkt wszedł w stopień z boku, wypycha go `_world_push` ścianą kafla, nie płaszczyzna
## na wierzch.
func _support_px(x_px: float, y_px: float) -> float:
	var c := floori(x_px / TILE)
	var fr := _floor_row()
	var k := maxi(fr, ceili((y_px - UNDER_DECK) / TILE))
	if k > fr:
		var row := k - 1
		var top := float(row) * TILE
		var shape := _cell(c, row)
		if shape > 0.0 and y_px < top + TILE * minf(shape, 1.0):
			var depth := y_px - top
			if _cell(c, row - 1) >= 1.0 or (_cell(c - 1, row) < shape and x_px - float(c) * TILE < depth) \
					or (_cell(c + 1, row) < shape and float(c + 1) * TILE - x_px < depth):
				return INF
			return top
	return _top_from(c, k)

## px: wierzch pierwszego kafla (bryła albo pomost) od wiersza `k` w dół w kolumnie `c`; wiersz pod stopami z kaflem — grunt układu;
## bez kafla — DROP_ROWS niżej.
func _top_from(c: int, k: int) -> float:
	var key := Vector2i(c, k)
	if _ground.has(key):
		return float(_ground[key])
	var fr := _floor_row()
	var top := float(fr + DROP_ROWS) * TILE
	for j in range(k, fr + DROP_ROWS):
		if _cell(c, j) > 0.0:
			top = _floor_px if j == fr else float(j) * TILE
			break
	_ground[key] = top
	return top

## Wiersz kafli tuż pod stopami (grunt układu).
func _floor_row() -> int:
	return floori((_floor_px + 1.0) / TILE)

## Uskok w pudle płaszczyzny gry (m): kolumna bez kafla pod stopami, w której podpora leży niżej o co najmniej DROP_MIN.
func _drop_near(box: AABB) -> bool:
	var row := _floor_row()
	for c in range(floori(box.position.x / PX / TILE), floori(box.end.x / PX / TILE) + 1):
		if _top_from(c, row) > _floor_px + DROP_MIN:
			return true
	return false

## Wysokość podpory pod punktem `p` (układ gruntu, m): 0 — grunt układu (bez uskoku w pobliżu zawsze), za krawędzią i pod pomostem ujemna,
## w boku bryły −1e9 (bez podpory, `_support_px`).
func ground_y(p: Vector3) -> float:
	if not edge:
		return 0.0
	var w := _to_plane * p
	var top := _support_px(w.x / PX, -w.y / PX)
	if top <= _floor_px + DROP_MIN:
		return 0.0
	if top == INF:
		return -1.0e9
	return (_from_plane * Vector3(w.x, -top * PX, w.z)).y

## Inne zwłoki przy broni tego ciała (kula o promieniu `span` wokół dłoni `at`, układ gruntu) — podpora `support_y` w tej klatce. Kule ze
## środkiem nie wyżej niż `over` (dłoń): ciało, które spadło na wierzch, i zwłoki na półce nad dłonią broni nie podnoszą.
func prop(at: Vector3, span: float, over: float) -> void:
	_props.clear()
	for j in _other_pos.size():
		var c := _other_pos[j]
		if c.y <= over and c.distance_to(at) < span + _other_r[j]:
			_props.append(Vector4(c.x, c.y, c.z, _other_r[j]))

## Wysokość podpory broni zwłok pod `p` (układ gruntu, m): `ground_y`, a wyżej — brzeg kałuży (wróg brodzący stoi niżej niż wierzch kafli
## tego samego wiersza; bez kafli z chwili śmierci, `_ignore`; dalsze kafle tej samej kałuży też podpierają, jak ciało) i zwłoki z `prop`.
## `over`: wysokość dłoni — podpora liczy się od niej w dół, więc ostrze nie schodzi przez deski pomostu na grunt pod nim, a na stopniu
## niższym niż dłoń się kładzie (wyższy jest dla niego murem, `room_ahead`), także na kaflu, w którym tkwi tułów (`_ignore`).
func support_y(p: Vector3, over := -INF) -> float:
	var y := ground_y(Vector3(p.x, maxf(p.y, over), p.z))
	var row := _floor_row()
	var top := float(row) * TILE
	if _walls_near and _floor_px - top > 1.0:
		var col := floori((_to_plane * p).x / PX / TILE)
		if _cell(col, row) > 0.0 and not _ignore.has(Vector2i(col, row)):
			y = maxf(y, (_floor_px - top) * PX)
	if _steps_near and is_finite(over):
		var high := _to_plane * Vector3(p.x, over, p.z)
		var col := floori(high.x / PX / TILE)
		var r := floori(-high.y / PX / TILE)
		var full := _cell(col, r)
		if full < 1.0:                           # pełny na wysokości dłoni to mur, nie stopień: tu odsuwa `room_ahead`
			if -high.y / PX > (float(r) + full) * TILE:      # dłoń pod płytą pomostu; na jej wysokości i wyżej podpiera wierzch płyty
				r += 1
			while r < row and _cell(col, r) <= 0.0:
				r += 1
			if r < row:
				y = maxf(y, (_floor_px - float(r) * TILE) * PX)
	for s in _props:
		var d2 := (p.x - s.x) * (p.x - s.x) + (p.z - s.z) * (p.z - s.z)
		if d2 < s.w * s.w:
			y = maxf(y, s.y + sqrt(s.w * s.w - d2))
	return y

## m w poziomie od `p` (układ gruntu) do najbliższego litego kafla w stronę +x układu, najwyżej `span` (broń zwłok kładzie się przed murem).
func room_ahead(p: Vector3, span: float) -> float:
	if not world_ok or space == null or not space.cells.is_valid():
		return span
	var w := _to_plane * p
	var dir := 1 if _to_plane.basis.x.x >= 0.0 else -1
	var x := w.x / PX
	var row := floori(-w.y / PX / TILE)
	var col := floori(x / TILE)
	for i in ceili(span / PX / TILE) + 1:
		# kafel, w którym w chwili śmierci była sama ręka albo stopa, dla broni dalej jest murem; pomijamy go, gdy tkwi w nim dłoń albo tułów,
		# a nad nim jest pusto (stopień: broń kładzie się na nim)
		var cell := Vector2i(col, row)
		if _cell(col, row) >= 1.0 and (_cell(col, row - 1) > 0.0 or not (_ignore.has(cell) and (i == 0 or bool(_ignore[cell])))):
			return clampf((float(col if dir > 0 else col + 1) * TILE - x) * dir * PX, -span if i == 0 else 0.0, span)      # dłoń w murze: lico za nią
		col += dir
	return span

## m, układ gruntu: wierzch stopnia, na którym leży bark `from`, gdy dłoń `p` zwisa przed nim; −INF — nie ma takiego.
func hung_top(p: Vector3, from: Vector3) -> float:
	if not _walls_near or floori((_to_plane * p).x / PX / TILE) == floori((_to_plane * from).x / PX / TILE):
		return -INF
	var top := step_top(from)
	return top if top > 0.0 and from.y > top else -INF

## m w przód od dłoni `p` do końca kafla, w którym tkwi ona albo rękojeść za nią (ujemne: lico za dłonią); −INF — nie ma takiego albo dalej
## w przód też jest mur, albo sam jest murem (nad nim też kafel). Tak broń wychodzi z pojedynczego kafla, przez który ciało przeleciało (`_ignore`).
func way_out(p: Vector3) -> float:
	if _steps_near:
		var w := _to_plane * p
		var dir := 1 if _to_plane.basis.x.x >= 0.0 else -1
		var x := w.x / PX
		var row := floori(-w.y / PX / TILE)
		var col := floori(x / TILE)
		if row < _floor_row() and _cell(col, row) >= 1.0 and _cell(col, row - 1) <= 0.0:
			return -INF if _cell(col + dir, row) >= 1.0 else (float(col + maxi(dir, 0)) * TILE - x) * dir * PX
		if row < _floor_row() and _cell(col, row) < 1.0 and _cell(col - dir, row) >= 1.0 and _cell(col - dir, row - 1) <= 0.0:
			return (float(col - dir + maxi(dir, 0)) * TILE - x) * dir * PX
	return -INF

## m, układ gruntu: wierzch stopnia (nad nim pusty kafel), przez który ciało opada, bo było w nim w chwili śmierci (`_ignore`): tkwi w nim dłoń `p`
## albo tkwił tułów, najwyżej `span` w poziomie od dłoni; −INF — nie ma takiego. Broń leży wtedy na stopniu, a nie w środku kafla.
func sunk_top(p: Vector3, span: float) -> float:
	var top := -INF
	if _steps_near:
		var w := _to_plane * p
		var x := w.x / PX
		var own := Vector2i(floori(x / TILE), floori(-w.y / PX / TILE))
		for cell: Vector2i in _ignore:
			if (cell == own or bool(_ignore[cell])) and cell.y < _floor_row() and absf((cell.x + 0.5) * TILE - x) * PX < span + 0.5 * TILE * PX \
					and _cell(cell.x, cell.y) >= 1.0 and _cell(cell.x, cell.y - 1) <= 0.0:
				top = maxf(top, (_floor_px - cell.y * TILE) * PX)
	return top

## m w pionie od `p` (układ gruntu) do spodu najbliższego kafla nad nim, najwyżej `span` (broń zwłok pod niskim stropem).
func room_above(p: Vector3, span: float) -> float:
	if not world_ok or space == null or not space.cells.is_valid():
		return span
	var w := _to_plane * p
	var y := -w.y / PX
	var col := floori(w.x / PX / TILE)
	var row := floori(y / TILE)
	for i in ceili(span / PX / TILE) + 1:
		var full := _cell(col, row - i)
		if i == 0 and full >= 1.0:              # punkt w bryle (ciało wpadło w mur): nie ma nad czym mierzyć
			break
		if full > 0.0 and y >= (float(row - i) + full) * TILE:      # w wierszu dłoni: cienka kładka tuż nad nią
			return clampf((y - (float(row - i) + full) * TILE) * PX, 0.0, span)
	return span

func _cell(c: int, row: int) -> float:
	var key := Vector2i(c, row)
	if not _cells.has(key):
		_cells[key] = 1.0 if (c <= _side.x or c >= _side.y) and row < _floor_row() else float(space.cells.call(c, row))
	return float(_cells[key])

## Mur co najmniej 2 kafli po obu stronach ciała 2D liczy się jak gruby i wysoki bez końca: ciało, które przed startem fizyki padło w cienką
## ścianę samym klipem (`own_px`, tylko Rzeźnik), wraca na swoją stronę, a nie na drugą ani na jej wierzch.
func _find_walls() -> void:
	_side = NO_SIDE
	if own_px == INF or not world_ok or space == null or not space.cells.is_valid():
		return
	var own := floori((_to_plane * Vector3.ZERO).x / PX / TILE)
	var low := _floor_row() - 1
	for dir in [-1, 1]:
		for i in range(1, WALL_SPAN + 1):
			var c: int = own + dir * i
			if float(space.cells.call(c, low)) >= 1.0 and float(space.cells.call(c, low - 1)) >= 1.0:
				if dir > 0:
					_side.y = c
				else:
					_side.x = c
				break

## Resztę nakładania tułowia po dopasowaniu usuwa przesunięcie całej bryły (najgłębszy styk, dwa przebiegi).
func _settle_torso(start: PackedVector3Array, ref: PackedVector3Array) -> void:
	for attempt in 2:
		var worst := Vector3.ZERO
		for i in rigid:
			var push := _contact(i, pos[i], start[i], ref[i], false)
			if push.length_squared() > worst.length_squared():
				worst = push
		if worst.length_squared() < 1e-10:
			return
		for i in rigid:
			pos[i] += worst
		_center += worst

## Cząstki sąsiednich zwłok w układzie gruntu tego ciała (raz na klatkę).
func _gather_bodies() -> void:
	_other_pos.clear()
	_other_r.clear()
	_other_share.clear()
	if space == null or world_pos.is_empty() or alone:
		return
	for other in space.near(self, world_box.grow(NEAR_PAD)):
		var share := 1.0 if other.asleep else 0.5
		var points: PackedVector3Array = other.world_pos
		var sizes: PackedFloat32Array = other.world_r
		for j in points.size():
			_other_pos.append(_from_plane * points[j])
			_other_r.append(sizes[j])
			_other_share.append(share)

func _publish() -> void:
	world_pos.resize(pos.size())
	world_r = radius
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for i in pos.size():
		var w := _to_plane * _sphere(i, pos[i])
		world_pos[i] = w
		lo = lo.min(w - Vector3.ONE * radius[i])
		hi = hi.max(w + Vector3.ONE * radius[i])
	world_box = AABB(lo, hi - lo)

## Promienie ze skóry modelu (otoczka enemy3d.gd w chwili śmierci; `to`: szkielet → układ gruntu). Punkt skóry należy do najbliższego
## przodka z cząstką. Skóra stawu tułowia (bez ramienia, uda i szyi — to pierwszy odcinek kończyny) trafia do najbliższego stawu tułowia:
## brzuch, garb, szata i skorupa grubieją. Skóra odcinka kończyny daje jego grubość (odległość od odcinka), a końca łańcucha —
## odległość od stawu (dłoń z pazurami, stopa, głowa). Promień: FIT_PERCENTILE odległości, w granicach FIT_RANGE promienia z RIGS;
## cząstki bez skóry dostają skalę tułowia (LIMB_SCALE). skip: kości sprężyn (szata, fartuch, łachman, uszy mają własne sprężyny
## i podłogę) — bez wpływu na promienie, a ich punkty skóry tylko trzymają się z dala od ścian (`tip_loose`: rąbek szaty pod gruntem
## w upadku wypychałby cały tułów w górę). Punkty skóry w fizyce: TIPS na odcinek i tułów, rozłożone najdalszym punktem
## (pierwszy najdalej od stawu początku odcinka albo środka tułowia, każdy następny najdalej od już wybranych) — obejmują cały kształt.
## light: próbki (1) sztywnej broni w dłoni — jak skóra kości ze `skip`: nie grubieje od nich dłoń i nie podpierają ręki na gruncie.
func fit_skin(sk: Skeleton3D, to: Transform3D, points: PackedVector3Array, mains: PackedInt32Array, skip := PackedByteArray(), light := PackedByteArray()) -> void:
	if not valid():
		return
	if _rig_radius.is_empty():
		_rig_radius = radius.duplicate()
	radius = _rig_radius.duplicate()
	var of_bone := {}
	for i in bones.size():
		of_bone[bones[i]] = i
	var child := {}                           ## cząstka → pierwsza cząstka łańcucha za nią
	for i in links:
		if not child.has(parent[i]):
			child[parent[i]] = i
	var at := PackedVector3Array()
	for i in bones.size():
		at.append(to * sk.get_bone_global_pose(bones[i]).origin)
	var spread := []
	var tips := []                            ## punkty skóry końców łańcuchów
	var groups := {}                          ## odcinek (cząstka końca, −1: tułów) → indeksy próbek
	for i in bones.size():
		spread.append([])
		tips.append([])
	var torso_mid := _centroid(at)
	for k in points.size():
		var bone := mains[k]
		var loose := bone < skip.size() and skip[bone] == 1 or k < light.size() and light[k] == 1
		while bone >= 0 and not of_bone.has(bone):
			bone = sk.get_bone_parent(bone)
		var owner: int = of_bone[bone] if bone >= 0 else -1
		var limb := owner >= 0 and (parent[owner] >= 0 or (child.has(owner) and bone == mains[k]))
		var group: int = (child[owner] if child.has(owner) else owner) if limb else -1
		var key := Vector2i(group, 1 if loose else 0)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(k)
		if loose:
			continue
		if not limb:
			var best := rigid[0]
			for i in rigid:
				if points[k].distance_squared_to(at[i]) < points[k].distance_squared_to(at[best]):
					best = i
			spread[best].append(points[k].distance_to(at[best]))
		elif child.has(owner):
			var c: int = child[owner]
			var seg := Geometry3D.get_closest_point_to_segment(points[k], at[owner], at[c])
			spread[c if parent[owner] < 0 else owner].append(points[k].distance_to(seg))
		else:
			tips[owner].append(points[k])
	# koniec łańcucha: środek skóry wzdłuż ostatniego odcinka, promień od niego
	for i in links:
		if child.has(i) or (tips[i] as Array).size() < 3:
			continue
		var u := (at[i] - at[parent[i]]).normalized()
		var along := []
		for point: Vector3 in tips[i]:
			along.append((point - at[i]).dot(u))
		along.sort()
		reach[i] = clampf(float(along[along.size() / 2]), 0.0, at[i].distance_to(at[parent[i]]))
		var centre := at[i] + u * reach[i]
		var d := []
		for point: Vector3 in tips[i]:
			d.append(point.distance_to(centre))
		spread[i] = d
	tip_bone.clear()
	tip_local.clear()
	tip_seg.clear()
	tip_t.clear()
	tip_loose.clear()
	var inv := to.affine_inverse()
	for key: Vector2i in groups:
		var seg := key.x
		var a := torso_mid if seg < 0 else at[parent[seg]]
		for k: int in _spread(points, groups[key], a, TIPS.y if seg < 0 else TIPS.x):
			tip_bone.append(mains[k])
			tip_local.append(sk.get_bone_global_pose(mains[k]).affine_inverse() * (inv * points[k]))
			tip_seg.append(seg)
			tip_loose.append(key.y)
			var ab := at[seg] - a if seg >= 0 else Vector3.ZERO
			tip_t.append(clampf((points[k] - a).dot(ab) / ab.length_squared(), 0.0, 1.0) if seg >= 0 else 0.0)
	var scales := PackedFloat32Array()
	var fitted := PackedByteArray()
	fitted.resize(bones.size())
	for i in bones.size():
		var d: Array = spread[i]
		if d.size() < 3:
			continue
		d.sort()
		var r := clampf(float(d[mini(int(d.size() * FIT_PERCENTILE), d.size() - 1)]), radius[i] * FIT_RANGE.x, radius[i] * FIT_RANGE.y)
		if parent[i] < 0:
			scales.append(r / radius[i])
		radius[i] = r
		fitted[i] = 1
	if not scales.is_empty():
		scales.sort()
		var limb := clampf(scales[scales.size() / 2], LIMB_SCALE.x, LIMB_SCALE.y)
		for i in links:
			if fitted[i] == 0:
				radius[i] *= limb
	world_r = radius

## Do `n` próbek z listy rozłożonych najdalszym punktem: pierwsza najdalej od `anchor`, każda następna najdalej od wybranych i od niego.
static func _spread(points: PackedVector3Array, list: Array, anchor: Vector3, n: int) -> Array:
	var out := []
	var d := PackedFloat32Array()
	for k: int in list:
		d.append(points[k].distance_squared_to(anchor))
	for pick in mini(n, list.size()):
		var top := 0
		for j in d.size():
			if d[j] > d[top]:
				top = j
		if d[top] < 1e-6:
			break
		var chosen: int = list[top]
		out.append(chosen)
		for j in d.size():
			d[j] = minf(d[j], points[list[j]].distance_squared_to(points[chosen]))
	return out

## Dwie wirtualne kości dla siatek bez riggu. Zwróć odchylenia w jednostkach modelu.
func soft(dt: float, transform: Transform3D, scale_factor: float) -> PackedVector3Array:
	var goal := PackedVector3Array()
	for i in 3:
		goal.append(transform * (Vector3.UP * soft_height * i * 0.5))
	_soft.advance(goal, dt, impulse, Vector3.DOWN * 9.81, 52.0)
	var inv := transform.basis.inverse()
	return PackedVector3Array([inv * (_soft.pos[1] - goal[1]) / scale_factor, inv * (_soft.pos[2] - goal[2]) / scale_factor])

## Cząstki wirtualnych kości siatki bez riggu (testy).
func soft_chain() -> Soft:
	return _soft

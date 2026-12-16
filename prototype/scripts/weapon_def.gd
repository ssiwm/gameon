extends RefCounted
## Definicja broni (dane, nie logika) — jedno źródło prawdy dla kontrolera,
## pocisków, HUD-u, audio i testów. Instancje buduje weapons.gd z tabel.
##
## Jednostki: czas w sekundach, odległość w pikselach (1 m = 16 px, lights.gd),
## prędkość w px/s, kąty w stopniach, obrażenia w HP wroga (Trzosek 30, Wołek 140).

enum Kind {
	BULLET,     ## pocisk (jeden lub śrut) — lot z przeciąganiem promienia, przebicie, spadek obrażeń
	BEAM,       ## ciągły promień (hitscan, tyknięcia)
	RAIL,       ## ładowany strzał natychmiastowy, przebija wszystko
	FLAME,      ## ciągły stożek ognia (tyknięcia + podpalenie)
	LAUNCHER,   ## pocisk po łuku z wybuchem obszarowym
	MELEE,      ## cios w łuku
}

enum Slot { PRIMARY, SIDEARM, MELEE, TOOL }    ## TOOL: kilof — narzędzie, które ma każdy (BARRIER_FIX_PLAN.md B1), poza wyborem broni białej

# --- tożsamość
var id := 0
var key := ""                 ## klucz techniczny (audio, sprite, logi)
var name := ""
var slot := Slot.PRIMARY
var kind := Kind.BULLET
var caliber := ""             ## kaliber (ammo.gd): bronie tego samego kalibru dzielą zapas naboi i typy amunicji; "" = zapas tylko tej broni
var ammo := 0                 ## typ naboju naniesiony na tę definicję (Ammo.apply; 0 = zwykły)
var fit := 0                  ## kod zamontowanych części (Parts.apply; 0 = fabryczna)
var build := 0                ## typ naboju i części razem (Weapons.build_of) — płynie przez sieć ze strzałem; Weapons.def_build

# --- rytm ognia
var auto := false             ## przytrzymanie = ogień ciągły
var cooldown := 0.12          ## s między strzałami / tyknięciami
var draw_time := 0.3          ## s dobycia (po zmianie broni)
var mass := 0.0               ## kg gotowej do strzału broni z częściami (WORKSHOP_PLAN.md W5, od 1.7.356): suma ekwipunku zmienia hałas i tempo biegu
var charge_time := 0.0        ## s ładowania (RAIL); puszczenie przed końcem anuluje
# --- tryb serii (klawisz B; tylko broń z burst_size > 0): jedno naciśnięcie = seria, cichsza i celniejsza niż ogień ciągły
var burst_size := 0           ## strzałów w serii (0 = broń bez trybu serii)
var burst_gap := 0.07         ## s między strzałami serii
var burst_rest := 0.28        ## s przerwy po serii
var burst_quiet := 0.8        ## mnożnik hałasu strzału w serii
var burst_heat := 0.6         ## mnożnik rozgrzewania lufy w serii
var burst_bloom := 0.5        ## mnożnik narastania rozrzutu w serii

# --- obrażenia
var damage := 8.0             ## na pocisk / tyknięcie
var pellets := 1
var crit_mult := 1.0          ## mnożnik za trafienie w głowę (górna część sylwetki)
var knock := 0.0              ## odrzut wroga (px/s) na trafienie, mnożony przez knock_mult wroga
var stun := 0.0               ## ogłuszenie wroga (s)
var ignite := 0.0             ## podpalenie (s); wróg płonie i panikuje
var patch_life := 4.0         ## FLAME: ile sekund pali się ogień zostawiany na podłodze (fire_patch.gd FIRE_LIFE) — dysza żelowa wydłuża (od 1.7.351)
var patch_every := 0.5        ## FLAME: co tyle sekund ciągłego płomienia zostaje nowy ogień na podłodze
var pierce := 0               ## ile DODATKOWYCH wrogów przebija
var armor_pen := 0.0          ## ułamek pancerza wroga, który pocisk ignoruje (amunicja BZ, breneka)
var wall_pierce := 0.0        ## ile px ściany przebija (RAIL, ulepszenie)
var pull := 0.0               ## ulepszenie (SINEW-6): linka — trafiony wróg jest szarpany ku strzelcowi z taką prędkością (px/s, × knock_mult wroga)
var breaks_walls := false     ## MELEE (kilof): rozbija zamurowane przejścia (breakable.gd, rodzaj trafienia „pick”)
var cluster := 0              ## LAUNCHER (ulepszenie): ile bomb kasetowych rozsypuje się po wybuchu
var payload := ""             ## ładunek naboju 40 mm zamiast wybuchu (ammo.gd): "illum" — flara na spadochronie w szczycie toru, "smoke" — chmura dymu przy trafieniu
var execute_frac := 0.0       ## MELEE (ulepszenie): cios dobija wroga poniżej tego ułamka maks. HP
var struct_damage := 0.0      ## MELEE: obrażenia elementom otoczenia (deski, drzwi, skrzynie); 0 = `damage`. Maczeta 30 — E2 M1 osłabia ją na wrogów, nie na drzwi

# --- celność
var spread_deg := 0.0         ## rozstaw śrutu (±, rozłożony równo)
var jitter_deg := 1.0         ## losowy rozrzut bazowy (±)
var bloom_per_shot := 0.0     ## o tyle stopni rośnie rozrzut na strzał…
var bloom_max := 0.0          ## …do tego maksimum…
var bloom_decay := 8.0        ## …i wraca z taką prędkością (°/s)
var crouch_accuracy := 0.6    ## mnożnik rozrzutu przy kucaniu
var air_spread := 1.5         ## ° rozrzutu dokładane w locie (skok, spadanie); od 1.7.316 — strzał w powietrzu nie jest celny jak z ziemi

# --- pocisk
var speed := 320.0             ## px/s; przy `accel_time` > 0 — prędkość po rozpędzeniu
var speed_start := 0.0        ## px/s przy wylocie dla pocisku z silnikiem (FALCON-6 = Gyrojet): rakieta przyspiesza od niej do `speed`…
var accel_time := 0.0         ## …w tym czasie (s); 0 = pocisk leci od razu z `speed`. Obrażenia rosną z prędkością (`boost_damage`)
var boost_min_dmg := 0.3      ## ułamek obrażeń rakiety trafiającej z prędkością `speed_start` (Gyrojet z bliska jest słaby)
var range_px := 224.0         ## maks. zasięg lotu
var falloff_start := 0.0      ## px, od których spada obrażenie…
var falloff_min := 1.0        ## …do tego mnożnika na końcu zasięgu
var gravity := 0.0            ## px/s² (granat)
var homing := 0.0             ## rad/s skrętu w stronę celu (0 = bez naprowadzania)
var homing_cone := 55.0       ## ° od celowania, w których szukamy celu
var homing_range := 200.0
var blast_radius := 0.0       ## px; >0 = wybuch przy trafieniu / po zapalniku
var blast_damage := 0.0       ## obrażenia w środku (spadek do 50% na brzegu)
var fuse := 0.0               ## s do samodetonacji (0 = tylko kontakt)
var arm_dist := 0.0           ## px lotu do uzbrojenia zapalnika (granat 40 mm); trafienie bliżej = tępe uderzenie bez wybuchu
var sticks := false           ## wbija się (bełt) i zostawia się do podniesienia
var reach := 0.0              ## MELEE: zasięg w px
var arc_deg := 0.0            ## MELEE: połowa łuku

# --- hałas (GDD §8.1): lerp(n_min, n_max, heat); heat rośnie o heat_gain na strzał
var n_min := 0.6
var n_max := 1.5
var heat_gain := 0.1
var heat_decay := 1.2         ## /s
var n_extra := 0.0            ## hałas stały zdarzenia (np. detonacja granatu)
var hit_noise := 0.0          ## MELEE: hałas trafienia w ciało (głośny cios, nie zamach); cichy cios w plecy śpiącego go nie robi (GATE0_PLAN.md E2 M2)
var suppressor := 0.0         ## > 0: tłumik na lufie (ulepszenie) — nabój poddźwiękowy jest wtedy naprawdę cichy (Ammo.SUBSONIC_SUPPRESSED)

# --- przebijalność (GUNSMITH_PLAN.md §5.7, od 1.7.327): energia przebicia kuli; każda przeszkoda zabiera część (Projectile.PEN_COST),
## obrażenia za przeszkodą maleją z resztą energii. 0 = dawne `pierce` (liczba ciał: promień, szyna, bełt)
var pen := 0.0

# --- stan techniczny (GUNSMITH_PLAN.md §6, od 1.7.328): zużycie na strzał × wear (AKM i P-83 najwolniej, broń eksperymentalna najszybciej)
var wear := 1.0
var fault := ""                ## awaria broni eksperymentalnej przy zużyciu: "overheat" (LR-7: ogniwo, 1 s przerwy) | "arc" (SPECTER-1: kondensator, ładowanie od nowa)

## Czy broń się zacina (niewypał, zacięcie łuski, podwójne podanie): broń palna na naboje 7,62, 9×18 i 12/70.
func can_jam() -> bool:
	return String(caliber) in ["762", "918", "12g"]

# --- przeładowanie (GUNSMITH_PLAN.md §5.3, od 1.7.326)
var mag_drop := false         ## wymienny magazynek: szybkie przeładowanie ([R] krótko) upuszcza go z resztkami, przytrzymane [R] — taktyczne

# --- gorąca lufa (GUNSMITH_PLAN.md §5.5, od 1.7.325): temperatura lufy 0..1 rośnie o barrel_heat na strzał i stygnie powoli
## (Controller.BARREL_COOL) — w przeciwieństwie do `heat` hałasu, który mierzy ciągłość ognia i opada w kilka sekund
var barrel_heat := 0.0        ## ile lufy grzeje jeden strzał; 0 = broń bez lufy, która się grzeje (wiązka, płomień, szyna, łuk, rakiety, granatnik)

# --- amunicja
var mag := 30                 ## pojemność magazynka
var reserve_start := 120      ## zapas drużyny na starcie misji
var reserve_max := 240
var ammo_per_shot := 1
var pickup_rounds := 24       ## ile daje skrzynka / znaleziona broń
var infinite := false         ## bez zapasu (sidearm) — magazynek się przeładowuje, zapas nie spada
var reload_time := 1.5
var reload_empty_extra := 0.4 ## pusty magazynek przeładowuje się dłużej (nie ma „nabitej” komory)
var reload_per_round := false ## ładowanie nabój po naboju (strzelba) — można przerwać strzałem
var chamber := false          ## zamek zamknięty: przeładowanie z nabojem w komorze mieści mag + 1 (AKM 30+1, P-83 8+1); pusta broń — tylko mag

# --- czucie (feel)
var shake := 0.7              ## drżenie kamery
var cam_kick := 0.0           ## szarpnięcie kamery przeciwnie do lufy (px)
var kick := 0.0               ## odrzut postaci (px/s); od 1.7.313 żadna broń palna nie przesuwa strzelca (zostaje szarpnięcie kamery i poza)
var recoil := 3.0             ## cofnięcie sprite'a broni (px)
var flash_size := 4.0         ## promień rozbłysku (px)
var flash_light := 1.4        ## energia światła rozbłysku
var flash_color := Color(1.0, 0.82, 0.45)
var tracer_color := Color(1.0, 0.85, 0.35)
var tracer_len := 10.0        ## długość smugi (px)
var casing := 1               ## 0 brak, 1 mała, 2 duża (łuska)
var eject_frac := 0.2         ## okno wyrzutowe łuski: ułamek drogi od chwytu do wylotu (karabin i strzelba tuż przed chwytem, pistolet nad nim)
var gun_len := 12.0           ## px od dłoni do wylotu lufy
var gun_row := 0              ## wiersz w art/sprites/guns.png

# --- audio (klucze rodzin z audio_manifest.gd)
var sfx := ""
var sfx_count := 1
var sfx_vol := -7.0
var sfx_pitch := 1.0
var sfx_loop := ""            ## BEAM/FLAME: pętla (klucz) gra, dopóki trwa ogień
var reload_sfx := "reload"
var reload_sfx_count := 3
var sfx_cycle := ""           ## dźwięk po strzale (przeładowanie zamka, pompka)
var sfx_cycle_count := 0
var sfx_sup := ""            ## strzał z tłumikiem (część z `suppressor` > 0): rodzina wersji stłumionej (bake_weapons.py SUP_FAMILIES), "" = brak
var sfx_sup_count := 0


## Buduje definicję ze słownika; literówka w kluczu = natychmiastowy błąd,
## nie cicho ignorowane pole (tabele mają ~40 kluczy).
static func make(wid: int, data: Dictionary) -> RefCounted:
	var d: RefCounted = (load("res://scripts/weapon_def.gd") as GDScript).new()
	d.id = wid
	for k in data:
		assert(k in d, "WeaponDef: nieznane pole '%s' (broń %s)" % [k, data.get("key", "?")])
		d.set(k, data[k])
	return d

# --- wielkości pochodne (HUD, balans, testy)

## Dźwięk strzału: z tłumikiem — wersja stłumiona (`sfx_sup`: mniej huku, bez dalekiej wersji `_far`), inaczej zwykła.
## Do 1.7.877 tłumik i nabój poddźwiękowy zmieniały tylko hałas dla wrogów i błysk — gracz słyszał ten sam pełny strzał.
func shot_sfx() -> String:
	return sfx_sup if suppressor > 0.0 and sfx_sup != "" else sfx

func shot_sfx_count() -> int:
	return sfx_sup_count if suppressor > 0.0 and sfx_sup != "" else sfx_count

func is_continuous() -> bool:
	return kind == Kind.BEAM or kind == Kind.FLAME

## Obrażenia ciosu w element otoczenia (breakable.gd i pokrewne) — `struct_damage` albo zwykłe `damage`.
func world_damage() -> float:
	return struct_damage if struct_damage > 0.0 else damage

func is_melee() -> bool:
	return kind == Kind.MELEE

func uses_ammo() -> bool:
	return kind != Kind.MELEE

func rpm() -> float:
	return 60.0 / cooldown

## Obrażenia na sekundę przy pełnym trafieniu (bez krytyków, bez spadku).
func dps() -> float:
	if kind == Kind.MELEE:
		return damage / cooldown
	var per_hit := damage * float(pellets)
	if kind == Kind.LAUNCHER:
		per_hit = maxf(per_hit, blast_damage)
	return per_hit / cooldown

func range_m() -> float:
	return (reach if kind == Kind.MELEE else range_px) / 16.0

## Ile naboi mieści broń po przeładowaniu: z nabojem w komorze (`chambered`) o jeden więcej niż magazynek, jeśli broń ma zamek zamknięty.
func capacity(chambered: bool) -> int:
	return mag + (1 if chamber and chambered else 0)

## Prędkość rakiety z silnikiem po `t` s lotu (bez silnika: stała `speed`).
func speed_at(t: float) -> float:
	if accel_time <= 0.0:
		return speed
	return lerpf(speed_start, speed, clampf(t / accel_time, 0.0, 1.0))

## Mnożnik obrażeń pocisku z silnikiem lecącego z prędkością `v`: od `boost_min_dmg` przy wylocie do 1 po rozpędzeniu.
func boost_damage(v: float) -> float:
	if accel_time <= 0.0 or speed <= speed_start:
		return 1.0
	return lerpf(boost_min_dmg, 1.0, clampf((v - speed_start) / (speed - speed_start), 0.0, 1.0))

## Czas jednego pełnego przeładowania pustej broni.
func full_reload_time() -> float:
	if reload_per_round:
		return reload_time * float(mag)
	return reload_time + reload_empty_extra

## Połowa kąta stożka, w który lecą pociski tego strzału (°): rozrzut losowy + dokładany przez strzelca (`extra_deg`: bloom, bieg,
## kucanie), a dla śrutu jeszcze rozstaw śrucin — jak w `Weapons.pellet_dirs`. Wiązka, szyna, płomień i cios lecą dokładnie w cel (0).
func cone_half_deg(extra_deg: float) -> float:
	if kind != Kind.BULLET and kind != Kind.LAUNCHER:
		return 0.0
	return jitter_deg + maxf(extra_deg, 0.0) + (spread_deg if pellets > 1 else 0.0)

## Promień tego stożka (px) w odległości `dist` px od wylotu; dalej niż zasięg lotu pocisk nie leci, więc odległość jest przycięta do zasięgu.
func cone_radius(extra_deg: float, dist: float) -> float:
	return clampf(dist, 0.0, range_px) * tan(deg_to_rad(minf(cone_half_deg(extra_deg), 80.0)))

## Mnożnik obrażeń po przebyciu `dist` px (spadek liniowy od falloff_start do zasięgu).
func falloff(dist: float) -> float:
	if falloff_min >= 1.0 or dist <= falloff_start:
		return 1.0
	var t := clampf((dist - falloff_start) / maxf(range_px - falloff_start, 1.0), 0.0, 1.0)
	return lerpf(1.0, falloff_min, t)

## Hałas jednego strzału dla danego rozgrzania (0–1).
func noise(heat: float) -> float:
	return lerpf(n_min, n_max, clampf(heat, 0.0, 1.0)) + n_extra

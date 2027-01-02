extends RefCounted
## Dane rodzajów zwykłych wrogów w jednym miejscu (ENEMY_PLAN.md F2): statystyki i zmysły, szansa na dropy, XP, złom, głos.
## Dotąd rozsiane po `enemy.gd` (KINDS, SUPPLY_DROP, AMMO_DROP, HEALTH_DROP, VOICES), `profile.gd` (KILL_XP) i `scrap.gd` (DROP) — nowy rodzaj
## dopisuje się tu, a nie w pięciu plikach. Model 3D rodzaju opisuje `enemy3d.gd: SPEC` (osobno: to dane prezentacji).
##
## Pola poza statystykami (opcjonalne, brak = 0):
##   xp      XP za zabójstwo (profile.gd: server_award_kill)
##   scrap   złom z trupa (scrap.gd), z szansą Scrap.DROP_CHANCE
##   supply  szansa na skrzynkę zaopatrzenia (throwables.gd)
##   ammo    szansa na skrzynkę z amunicją do broni, którą ktoś nosi
##   health  szansa na apteczkę (1.5) — tylko mocniejsi wrogowie
##   battery szansa na baterię 4,5 V do latarki (BATTERY_PLAN.md B1); Ćma nie ma — rozbite gniazdo daje baterię na pewno (enemy_moth.gd)
##   sweep   amplituda [px] przeszukiwania okolicy śladu po dojściu na miejsce hałasu (Ślepiec); search — czas szukania [s], domyślnie SEARCH_TIME
##   behavior  zachowanie rodzaju (enemy_behavior.gd i podklasy: listener, bruiser, moth, mimic, ambusher, pack, blind); brak = zwykły wróg bez własnych haków.
##             Nowy rodzaj z własną mechaniką = nowa podklasa + wpis w `enemy_behavior.gd: BEHAVIORS` i tu, bez `if kind ==` w enemy.gd
##   stun_resist / throws / breaks_barricades  Rzeźnik (F4c): brak chwiania od trafień i ogłuszeń / (false) bez rzutów skrzynią i głazem / szarża rozbija każdą przegrodę,
##             która przyjmuje szarżę (zamurowanie, deski — nie kratkę)
##   charge_breaks  materiały przegród (`breakable.gd`), które łamie szarża rodzaju bez `breaks_barricades` (Wołek: deski i drzwi drewniane)
##   frontal / front_only  cios trafia tylko przed sobą; `frontal` (Łupacz) zamraża też zwrot na początku zamachu, `front_only` (Trzosek, Ślepiec) śledzi cel
##             do ostatniej chwili (enemy_pack.gd AIM_LOCK)
##   claw_barricade  obrażenia ciosu w barykadę (DESTRUCTION_PLAN.md D2): wróg, którego cel albo ślad jest za deskami, podchodzi i bije w nie (`enemy.gd: _barricade_tick`)
##   charge    parametry szarży bruisera {min, max, windup, time, mult, cd, crash_stun, damage}; brak = stałe Wołka (enemy_bruiser.gd);
##             `run` — co najmniej tyle px przebiega na każdym poziomie trudności (Rzeźnik: od cokołu do cokołu w pompowni 1.2 i kafel zapasu)
##   elite     true = elita (GDD §7.2): pasek HP nad głową od początku spotkania, Dyrektor wypuszcza najwyżej jedną naraz (F4)
##   tall    model wyższy niż prześwit pod niską kładką (CLEARANCE_PLAN.md): „avoid” omija niższe miejsca, „squeeze” schyla się w nich
##           (strefa trafień = prześwit, szarża w nie ogłusza); potrzebna wysokość = `hurt_h` (`tall_need`)
##   death_fx  efekty śmierci {shake, hitstop, gibs, sound, pollen, voice, douse}; domyślnie ciężki wróg (3,0 / 0,09 / 11, „impact_flesh”, 0); `douse` gasi ogień na ciele. Głos `voice.death` gra każdy, kto go ma;
##             `voice`: false = woła go samo zachowanie (Podsłuchacz, enemy_listener.gd: present).
##             sound = [rodzina, warianty, dB, wysokość]; pollen = ile łusek (Vfx.moth_break) zamiast szczątków
##   hit_mat  „dust” = trafienie bez krwi, z pyłkiem (Arsenal.Mat.DUST; nie liczy się do wprawy w broni); brak = ciało (FLESH)
##   hit_r   promień celu [px] dla stożka ciosu i płomienia (Combat.in_cone); domyślnie 0,45 × większy bok ciała. Ćma: rój kłębi się tuż przy
##           szkle latarki (5–9 px od początku ciosu), więc ostrze musi zgarniać ją także na skraju łuku
##   nest_scrap  złom za rozbite gniazdo (Ćma: ostatnia ćma gniazda zabita ciosem zostawia go na pewno — enemy_moth.gd: on_death)
##   melee_only  true = rani go tylko cios wręcz (maczeta, kilof): ciało poza warstwą celów (pociski, promienie i wybuchy przelatują),
##               `take_hit` odrzuca inne typy (ogień, flara, granat), `take_bullet` nic nie robi — Ćma od 1.7.444
##   lunge   szarża na głośny dźwięk (Ślepiec): {noise, range, wind, mult, time, cd, crash, overrun} — patrz enemy_blind.gd: maybe_lunge; brak = bez szarży;
##           crash = s ogłuszenia po uderzeniu w ścianę (0 = tylko staje), overrun = px za źródłem, w których ściana jeszcze go łapie
##   hear_error  błąd lokalizacji hałasu [px] na granicy zasięgu słyszenia (F3.2; domyślnie enemy.gd HEAR_ERROR = 64): ślepiec słyszy dokładniej, wołek gorzej
##   alert   s reakcji „zauważył cię" (F3.1b): wróg staje, odwraca się i rozżarza oczy, zanim ruszy do ataku; 0 / brak = bez reakcji
##   voice   zdarzenie → [rodzina, liczba wariantów, głośność dB, wysokość]; „attack" gra przy zapowiedzi ciosu, „alert" przy reakcji „zauważył", „death" przy śmierci;
##           rodzaj bez wpisu milczy (Ćma). Zdemaskowany Mimik mówi głosem Ślepca (wyżej). Skoczek (raport Skoczek-AAA S1, od 1.7.927) ma własną rodzinę:
##           „hiss" — syk i klekot w poruszeniu pod stropem, „shriek" — wrzask w locie zasadzki (zapowiedź spadku), „attack" — klekot żuwaczek
##           przed ciosem i doskokiem (do 1.7.926 głos Trzoska o 0,8 niżej); chrzęst lądowania i stukot pazurów gra widok (enemy3d.gd SPEC `steps`).
##           „sleep" = odgłos snu (IDLE_PLAN.md I3): co kilka s, tylko z bliska (enemy.gd SLEEP_SOUND_R); Mimik (przebranie), Skoczek i Żerca śpią cicho.

const Mole := preload("res://scripts/enemy_mole.gd")

const DEFS := {
	"lupacz": {
		"death_fx": {"douse": true},  # płomienie gasną ze śmiercią, więc ich światło też (benzyna z lampy)
		"join_bits": true,            # dołączający dostaje stan płyt razem z wrogiem (director.gd `send_roamers_to`)
		"behavior": "mole", "sheet": "trzosek", "frontal": true,
		# L1 (LUPACZ_PLAN.md): 30 px/s (zryw 70 po wyjściu z kieszeni — Mole.BURST_SPEED); powietrze słyszy tylko do 40 px, resztę czuje
		# gruntem (drgania, Mole.TREMOR_RANGE); kucającego bez ruchu nie widzi poza Mole.STILL_SEE
		# `reach` 16,5 (do 1.7.852: 13) to odległość styku ciał (15 px + Mole.CLASH_GAP) dla pościgu i barykad; czy cios dosięga, liczy łapa (Mole.strike)
		"hp": 72.0, "speed": 30.0, "damage": 2, "windup": Mole.CONTACT, "reach": 16.5,
		"cooldown": 1.55, "leap": false, "hear": 40.0, "wake_near": 35.0, "sight": 62.0, "hear_error": 32.0,
		"color": Color(0.42, 0.39, 0.34), "size": Vector2(13, 10), "hurt_w": 17.0, "hurt_h": 12.0,
		"knock": 40.0, "knock_mult": 0.65, "head": 0.0,
		"xp": 4, "scrap": 4,          # bez nabojów i baterii z trupa (1.7.682): łupem jest urobek z płyt skorupy (enemy_mole.gd PLATE_ORE)
		"charge_breaks": ["planks"],  # pancerna kula (L4) rozbija deski jak szarża Wołka
		"hit_once": true,             # klient bierze krew i błysk ze zdarzenia trafienia, a nie z każdego spadku zdrowia (enemy.gd `_sync`)
		# raport Lupacz-AAA etap 3: własny zamach, węszenie i ból; sen i śmierć zostają przy głosie Wołka (odsłuch autora 2026-12-26)
		# (`voice_breath`: kwik kończy się z ciosem, więc bez losowego tempa; „burst” — wypada z rozkopanej kieszeni, dig_zone.gd)
		"voice_breath": true,
		"voice": {"attack": ["lupacz_swing", 3, -3.0, 1.0], "burst": ["lupacz_squeal", 2, -2.0, 1.0], "sniff": ["lupacz_sniff", 3, -4.0, 1.0], "hurt": ["lupacz_hurt", 3, -5.0, 1.0],
			"sleep": ["wolek_sleep", 3, -7.0, 0.84], "death": ["wolek_death", 2, -5.0, 0.92]},
		"warm": [["lupacz_sniff", 3], ["lupacz_hurt", 3], ["lupacz_step", 5]],
	},
	"trzosek": {
		"hp": 30.0, "speed": 88.0, "damage": 1, "windup": 0.28, "reach": 13.0,
		"cooldown": 0.9, "leap": true, "hear": 200.0, "wake_near": 90.0, "sight": 260.0,
		"behavior": "pack", "front_only": true, "death_fx": {"shake": 1.8, "hitstop": 0.05, "gibs": 6}, "fears": true, "phototaxis": true, "fire_shy": true, "claw_barricade": 4.0,
		"color": Color(0.62, 0.2, 0.22), "size": Vector2(10, 14), "knock": 70.0, "knock_mult": 1.0, "head": 0.0,
		"xp": 2, "scrap": 2, "ammo": 0.22, "battery": 0.04, "alert": 0.4, "voice": {"attack": ["trzosek_attack", 3, -6.0, 1.0], "alert": ["trzosek_growl", 3, -7.0, 1.0], "guard": ["trzosek_growl", 3, -10.0, 1.0], "bite": ["trzosek_bite", 3, -5.0, 1.0], "snap": ["trzosek_snap", 3, -6.0, 1.0], "yap": ["trzosek_yap", 3, -6.0, 1.0], "yelp": ["trzosek_yelp", 2, -4.0, 1.0], "death": ["trzosek_death", 2, -4.0, 1.0], "sleep": ["trzosek_sleep", 3, -6.0, 1.0], "eat": ["trzosek_eat", 3, -6.0, 1.0]},
	},
	# Ćma (1.7.5, rój od 1.7.442): światłolubna — wisi w gnieździe pod sufitem (`swarm` ćm na znacznik), budzi ją widoczne światło i leci na nie.
	# Nie gryzie: obsiada latarkę (krótszy, ciemniejszy snop, bateria, trzepot = hałas). Flara i ogień ściągają cały rój i trzymają go przy sobie — enemy_moth.gd.
	# Od 1.7.443 naturalnej wielkości (ok. 14 cm rozpiętości — enemy3d.gd SPEC) i szybsza: ciało i strefa trafień to 2–3 px.
	# Od 1.7.444 zabija ją tylko cios wręcz (`melee_only`): kula, śrut, wybuch i ogień przez nią przelatują, flara tylko wabi; 1 HP — cios
	# maczetą albo kilofem zdejmuje każdą ćmę w łuku. Od 1.7.445 gniazdo to 12 ćm; złom nie z każdej ćmy, tylko `nest_scrap` za rozbite gniazdo.
	"cma": {
		"hp": 1.0, "speed": 86.0, "damage": 0, "windup": 0.35, "reach": 10.0, "swarm": 12,
		"cooldown": 1.2, "leap": false, "hear": 0.0, "wake_near": 0.0, "sight": 0.0,
		"fly": true, "moth": true, "phototaxis": true, "behavior": "moth", "melee_only": true,
		"color": Color(0.74, 0.7, 0.55), "size": Vector2(2, 2), "hurt_h": 3.0, "hurt_w": 3.0, "hit_r": 4.0, "knock": 40.0, "knock_mult": 1.0, "head": 0.0,
		"xp": 1, "scrap": 0, "nest_scrap": 4, "hit_mat": "dust",
		# śmierć (1.7.446): bez mięsa, krwi, wstrząsu i pauzy trafienia (cios zdejmuje kilkanaście ćm naraz) — suchy trzask skrzydełek i pyłek
		"death_fx": {"shake": 0.0, "hitstop": 0.0, "gibs": 0, "sound": ["moth_crack", 3, -6.0, 1.0], "pollen": 12},
	},
	# Skoczek (GDD §7.1): wisi pod sufitem nad przejściem i spada na tego, kto pod nim przejdzie (2 obrażenia).
	"skoczek": {
		"hp": 40.0, "speed": 84.0, "damage": 1, "windup": 0.3, "reach": 13.0,
		"cooldown": 1.0, "leap": true, "hear": 230.0, "wake_near": 60.0, "sight": 280.0,
		"hang": true, "fire_shy": true, "behavior": "ambusher",
		"color": Color(0.62, 0.6, 0.5), "size": Vector2(12, 14), "hurt_h": 17.0, "knock": 60.0, "knock_mult": 0.9, "head": 0.0,
		"xp": 5, "scrap": 5, "supply": 0.08, "battery": 0.08, "ammo": 0.25, "voice": {"attack": ["skoczek_attack", 3, -5.0, 1.0], "shriek": ["skoczek_shriek", 2, -4.0, 1.0], "hiss": ["skoczek_hiss", 3, -10.0, 1.0],
			"death": ["skoczek_death", 2, -4.0, 1.0]},
	},
	# Mimik (GDD §7.1): udaje kolegę z drużyny — stoi jak człowiek i wzywa pomocy głosem gracza.
	# Zdradzają go: brak serduszek nad głową, brak kroków i oddechu, oczy świecące w ciemności,
	# dziwny numer w etykiecie. Latarka, strzał albo podejście (46 px) go demaskują.
	"mimik": {
		"hp": 70.0, "speed": 95.0, "damage": 2, "windup": 0.4, "reach": 14.0,
		"cooldown": 1.2, "leap": true, "hear": 0.0, "wake_near": 46.0, "sight": 220.0,
		"stop_gap": 10.0,                                     # staje przed graczem, nie w nim (raport Mimik-AAA, zgoda autora 2026-12-26)
		"behavior": "mimic",
		"color": Color(0.6, 0.72, 0.6), "size": Vector2(10, 16), "hurt_h": 22.0, "knock": 50.0, "knock_mult": 0.8, "head": 0.28,
		"xp": 10, "scrap": 10, "supply": 0.4, "battery": 0.15, "ammo": 0.3,
		# głosy (raport Mimik-AAA etap 5, wybór autora 2026-12-26), dopiero od demaskacji i w odmianie `_f`, gdy udawał kobietę (enemy_mimic.gd `voice_fam`):
		# `scream` przemiana, `charge` zryw, `grab` chwyt, `attack` zamach, `claw` cios, `hurt` ból. Przebrany woła i odpowiada głosem gracza
		"voice": {"scream": ["mimik_reveal", 2, -2.0, 1.0], "charge": ["mimik_lope", 2, -5.0, 1.0], "grab": ["mimik_grab", 2, -4.0, 1.0],
			"attack": ["mimik_swing", 3, -4.0, 1.0], "claw": ["mimik_claw", 3, -4.0, 1.0], "hurt": ["mimik_hurt", 3, -5.0, 1.0], "death": ["mimik_death", 2, -3.0, 1.0]},
		"warm": [["mimik_reveal", 2], ["mimik_reveal_f", 2], ["mimik_lope_f", 2], ["mimik_grab", 2], ["mimik_grab_f", 2], ["mimik_swing_f", 3], ["mimik_claw", 3],
			["mimik_hurt", 3], ["mimik_hurt_f", 3], ["mimik_death_f", 2]],
		"death_fx": {"gibs": 3},                  # widać, jak pada: jedenaście kawałków zasłaniało całe ciało
	},
	# Ślepiec (GDD §7.1): nie widzi, tylko słyszy — idzie do źródła hałasu; kucanie i cisza go mijają.
	"slepiec": {
		"hp": 100.0, "speed": 70.0, "damage": 2, "windup": 0.35, "reach": 14.0,
		"cooldown": 1.1, "leap": true, "hear": 300.0, "wake_near": 36.0, "sight": 26.0,
		"behavior": "blind", "front_only": true, "keen": true, "min_noise": 0.25, "blind": true, "fire_shy": true,
		"color": Color(0.8, 0.78, 0.76), "size": Vector2(12, 17), "hurt_h": 27.0, "knock": 40.0, "knock_mult": 0.6, "head": 0.28,
		"xp": 6, "scrap": 5, "supply": 0.1, "battery": 0.2, "ammo": 0.3, "hear_error": 36.0, "sweep": 70.0, "search": 6.0,
		"lunge": {"noise": 1.0, "range": 300.0, "wind": 0.45, "mult": 2.4, "time": 1.4, "cd": 6.0, "crash": 0.9, "overrun": 22.0},
		# głosy (raport Slepiec-AAA S1–S4, wybór autora 2026-12-24): zamach charczy i nie myli się z klekotem zapowiedzi szarży (`alert`, bez zmian);
		# `click` nasłuch, `charge` start biegu, `claw` cios, `hurt` ból (enemy_blind.gd `present`). `slepiec_attack` zostaje dla `alert`
		"voice": {"attack": ["slepiec_swing", 3, -4.0, 1.0], "claw": ["slepiec_claw", 3, -4.0, 1.0], "alert": ["slepiec_attack", 2, -9.0, 1.25],
			"charge": ["slepiec_rush", 2, -5.0, 1.0], "click": ["slepiec_click", 4, -6.0, 1.0], "hurt": ["slepiec_hurt", 3, -5.0, 1.0],
			"death": ["slepiec_death", 2, -3.0, 1.0], "sleep": ["slepiec_sleep", 3, -4.0, 1.0]},
		"warm": [["slepiec_claw", 3], ["slepiec_click", 4], ["slepiec_hurt", 3], ["slepiec_step", 5]],
	},
	# Podsłuchacz (GDD §7.1): stoi nieruchomo i nasłuchuje; zobaczy albo usłyszy — krzyczy i ściąga hordę.
	"podsluchacz": {
		"tall": "squeeze",
		"behavior": "listener",
		"hp": 35.0, "speed": 0.0, "damage": 0, "windup": 0.9, "reach": 0.0,
		"cooldown": 6.0, "leap": false, "hear": 170.0, "wake_near": 0.0, "sight": 240.0,
		"color": Color(0.58, 0.5, 0.57), "size": Vector2(12, 24), "hurt_h": 34.0, "knock": 30.0, "knock_mult": 0.5, "head": 0.28,
		# krzyk: `radius` alarmu, `repeat` mnożnik zasięgu kolejnych krzyków, `max` krzyków do uspokojenia (`calm` s), `blind` mnożnik zapowiedzi, gdy tylko usłyszał, `wave` px/s fali
		# przywołania; pole ochronne: `time` s od krzyku, `reduce` ułamek obrażeń pochłonięty (0,9 = 90%).
		"scream": {"radius": 420.0, "repeat": 0.6, "max": 3, "calm": 12.0, "blind": 1.3, "wave": 900.0},
		"shield": {"time": 1.4, "reduce": 0.9},
		# maczeta w plecy zabija po cichu także czuwającego (decyzja autora 2026-12-23); `nap` — część tych z mapy, która zaczyna misję we śnie (`nappers`)
		"backstab_kill": true, "nap": 0.33,
		"xp": 4, "scrap": 4, "supply": 0.15, "battery": 0.1, "ammo": 0.15,
		# własne głosy (raport Podsluchacz-AAA, etap 5; gra je `enemy_listener.gd: present`): `listen` oddech czuwania, `catch` usłyszał, `inhale` wdech tuż
		# przed krzykiem, `scream` krzyk, `field` trafienie w pole ochronne, `hurt` trafienie w ciało
		"voice": {"listen": ["podsluchacz_listen", 2, -6.0, 1.0], "catch": ["podsluchacz_catch", 2, 0.0, 1.0], "inhale": ["podsluchacz_inhale", 2, 0.0, 1.0],
			"scream": ["podsluchacz_alarm", 2, -3.0, 1.0], "field": ["podsluchacz_field", 2, -3.0, 1.0], "hurt": ["podsluchacz_hurt", 2, -4.0, 1.0],
			"death": ["podsluchacz_death", 2, -4.0, 1.0], "sleep": ["slepiec_sleep", 3, -6.0, 1.25]},
		"death_fx": {"voice": false},
	},
	"wolek": {
		"tall": "squeeze",
		"hp": 140.0, "speed": 36.0, "damage": 2, "windup": 0.6, "reach": 20.0,
		"cooldown": 1.6, "leap": false, "hear": 150.0, "wake_near": 70.0, "sight": 200.0,
		# `climbs_out` (od 1.7.833): z dołu, z którego pieszo nie wróci na swoje miejsce (szyb do drezyny 1.2), wyskakuje jak Rzeźnik
		"behavior": "bruiser", "armor": 3.0, "charge_breaks": ["planks", "door_wood"], "claw_barricade": 20.0, "climbs_out": true,
		# szarża (WOLEK_AAA, etap 2): `accel` s rozpędu od CHARGE_START prędkości, `skid` s hamowania po szarży i po trafieniu gracza (stan 5),
		# `knock` px/s odrzutu gracza trafionego szarżą, `recover` s otrząsania się na końcu ogłuszenia (gest `shake`). Rzeźnik ma własny zestaw pól niżej.
		# `clip` (etap 3, A2): zapowiedź na kostkach z grzebaniem nogą (`charge_paw`), po kontakcie galop (enemy3d.gd SPEC `gallop`).
		"charge": {"mult": 3.4, "accel": 0.22, "skid": 0.45, "knock": 220.0, "recover": 0.4, "clip": "charge_paw"},
		# równowaga (L1): kule poniżej WINDUP_INTERRUPT_STUN nie chwieją go pojedynczo, tylko napełniają kubełek `max` (obrażenia po pancerzu),
		# który wycieka `leak`/s; pełny = zachwianie na `daze` s (przerywa zapowiedź rzutu i szarży, nie samą szarżę), potem `immune` s spokoju
		"poise": {"max": 30.0, "leak": 18.0, "daze": 0.8, "immune": 3.0},
		# rzut skrzynią z ziemi (etap 4, raport Wolek-AAA L5; enemy_bruiser.gd `_grab_*`): podchodzi (stan 6) tak, żeby skrzynia stała `dx` px
		# przed nim (od środka do środka; bliżej nie wejdzie — kolizja ciała 20 px i skrzyni 14 px), z tolerancją `tol`; najdłużej `time` s, potem
		# rezygnuje z tej skrzyni na `skip` s. Skrzynia tylko na jego poziomie (`dy` px — obraz chwyta ją dłońmi z gruntu). Od `turn` zapowiedzi
		# (skrzynia nad głową) zwraca się ku celowi. `crate` / `rock`: punkt wyrzutu względem stóp w kierunku zwrotu (px, y w dół) — spód skrzyni
		# pod środkiem dłoni w klatce kontaktu klipu `throw` i głaz w prawej dłoni w ostatniej klatce zapowiedzi `throw_boulder` (pomiar modelu;
		# pilnuje `test_enemy_motion.gd`). Klatka chwytu klipu `throw` (−0.74) kładzie dłonie na środku skrzyni stojącej `dx` px przed nim.
		"grab": {"dx": 18.0, "tol": 3.0, "time": 1.6, "skip": 8.0, "dy": 18.0, "turn": 0.5, "crate": Vector2(22.6, -19.3), "rock": Vector2(24.7, -28.9)},
		# „zauważył cię” (L4): staje na `alert` s z rykiem (gest `alert_gesture`, głos `alert`); jego trafienie nie przerywa (`poise`)
		"alert": 0.7, "alert_gesture": "roar",
		# głaz (F3.9): zawsze dostępny, gdy w pobliżu brak skrzyni; `dmg` HP (0,5 = ukryte „stłuczenie", dwa trafienia = serce), `cd` s przerwy wg trudności
		# [EASY, NORMAL, HARD], `windup` s zapowiedzi (× `enemy_windup`), `range` px poziomo, `noise` hałas rzutu
		"boulder": {"dmg": 0.5, "cd": [8.0, 5.0, 3.2], "windup": 0.6, "range": 220.0, "noise": 2.0},
		"color": Color(0.36, 0.27, 0.34), "size": Vector2(20, 26), "hurt_h": 32.0, "knock": 14.0, "knock_mult": 0.2, "head": 0.28,
		"xp": 12, "scrap": 6, "supply": 0.35, "battery": 0.12, "ammo": 0.6, "health": 0.75, "hear_error": 96.0, "voice": {"attack": ["wolek_attack", 2, -3.0, 1.0], "death": ["wolek_death", 2, -2.0, 1.0], "sleep": ["wolek_sleep", 3, -3.0, 1.0],
			"alert": ["wolek_attack", 2, 1.0, 0.8], "recover": ["wolek_snort", 2, -8.0, 1.12], "daze": ["wolek_hurt", 2, -4.0, 1.0],
			# osobne głosy zapowiedzi (raport Wolek-AAA A3/S2, enemy_bruiser.gd `windup_voice`): szarża — prychnięcie, rzut — stęk wysiłku; cios — ryk `attack`
			"charge": ["wolek_snort", 2, -2.0, 1.0], "throw": ["wolek_strain", 2, -3.0, 1.0]},
	},
	# Kapłan (GDD §7.2, F4b, ELITE_PLACEMENT_PLAN.md K2): dowódca watahy. Idzie ku graczowi i stoi (z gotowym krzykiem podchodzi w pole zapowiedzi), leczy Trzoski, z bliska krzyczy falą ogłuszającą, a gdy krzyk jest w przerwie, bije.
	# `priest`: radius px fali, trigger px (gracz bliżej niż to → zapowiedź), stun s, tele s zapowiedzi, scream_cd s przerwy krzyku, heal_r px zasięgu leczenia, heal_pct maks. HP na tik,
	# heal_every s, hold px (tak blisko podchodzi i staje, gdy krzyk jest w przerwie), close px (tak blisko podchodzi, gdy krzyk jest gotowy — w pole `trigger`),
	# slack px zapasu: stojący rusza dopiero, gdy cel odejdzie dalej niż próg + slack (bez kroku i postoju na zmianę co tik), noise hałas krzyku; po śmierci Trzoski w pobliżu tracą morale jak po śmierci kolegi (pack). `ring_r` skala pierścienia 3D.
	# Przegląd ruchu 2026-12-18: `hold` 145 px + `slack` 12 (do 1.7.890: 190 + 24) — przy kamerze NORMAL widać 160 px w bok, a Kapłan stał 190–214 px od
	# gracza, poza kadrem, więc gestów leczenia i wezwania nie było widać (E6). `accel` px/s² ruszania i stawania na progu (E7, droga hamowania ok. 3 px),
	# `minion_death` [s najbliższego, s najdalszego (300 px)] — wezwani padają po kolei, nie w jednej klatce. `wake_alert` s: po przebudzeniu stoi tyle
	# (zamiast `alert`), ile trwa wstawanie z klęczek w widoku 3D (E3: oczy, głowa, przyklęk, odepchnięcie).
	# `sheet`: zegar animacji Ślepca, bo ma `walk` — arkusz Podsłuchacza (stoi w miejscu) nie ma chodu, więc `Sprites.play` dawał „idle” i model 3D sunął w pozie spoczynku.
	# `tall` (CLEARANCE_PLAN.md): model wyższy niż prześwit pod kładką 2 kafle nad podłogą (29 px) — `tall_need` = `hurt_h` = wysokość modelu. Kapłan „avoid”:
	# ciało ma 32 px, więc nawigacja wpuszczała go pod kładki i deski szły modelowi 3,6 m przez pierś — niższa kolumna działa na niego jak ściana
	# (enemy.gd `_headroom_guard`), Dyrektor nie stawia go tam (director.gd `room_ok`). Pozostali wysocy „squeeze” — schylają się (enemy3d.gd `_squeeze_pose`).
	"kaplan": {
		"tall": "avoid",
		"hp": 350.0, "speed": 42.0, "damage": 1, "windup": 0.5, "reach": 16.0,
		"cooldown": 1.8, "leap": false, "hear": 220.0, "wake_near": 80.0, "sight": 260.0,
		"behavior": "priest", "elite": true, "armor": 2.0, "stun_resist": true, "sheet": "slepiec", "ring_r": 102.0, "alert": 0.5, "wake_alert": 1.0,
		"priest": {"radius": 110.0, "trigger": 110.0, "stun": 0.8, "tele": 0.7, "scream_cd": 8.0, "heal_r": 112.0, "heal_pct": 0.10, "heal_every": 1.0, "bless_every": 3.0, "hold": 145.0, "close": 80.0, "slack": 12.0, "noise": 8.0,
			"accel": 300.0, "minion_death": [0.1, 0.5],
			# wzywanie (K3): first s od przebudzenia, every s × `enemy_cd`, channel s gestu × `enemy_windup`, break obrażeń przerywa gest, break_cd s po przerwaniu, cap żywych wezwanych × `boss_adds`,
			# count Trzosków na wezwanie, late od wezwania numer late_from + 1, retry s, gdy nie ma miejsca albo celu, noise hałas
			"summon": {"first": 6.0, "every": 14.0, "channel": 1.2, "break": 60.0, "break_cd": 6.0, "cap": 4, "count": 2, "late": 3, "late_from": 2, "retry": 3.0, "noise": 6.0}},
		"color": Color(0.55, 0.5, 0.42), "size": Vector2(12, 32), "hurt_h": 44.0, "knock": 20.0, "knock_mult": 0.05, "head": 0.22,
		"xp": 40, "scrap": 15, "supply": 0.5, "battery": 0.3, "ammo": 0.5, "health": 1.0, "hear_error": 64.0, 
		# etap 4 raportu Kaplan-AAA: każdy gest ma własny głos (enemy_priest.gd `present`, `windup_voice`, `contact_voice`); `voice_breath` — zapowiedź w tempie
		# trudności, bez losowej wysokości
		"voice_breath": true, "warm": [["kaplan_inhale", 2], ["kaplan_scream", 2], ["kaplan_chant", 2], ["kaplan_call", 2], ["kaplan_break", 2], ["kaplan_heal", 3], ["kaplan_claw", 3], ["kaplan_hurt", 3], ["kaplan_alert", 2], ["kaplan_step", 5]],
		"voice": {"attack": ["kaplan_swing", 3, -4.0, 1.0], "claw": ["kaplan_claw", 3, -4.0, 1.0], "inhale": ["kaplan_inhale", 2, -2.0, 1.0], "scream": ["kaplan_scream", 2, -3.0, 1.0],
			"chant": ["kaplan_chant", 2, -2.0, 1.0], "call": ["kaplan_call", 2, -2.0, 1.0], "break": ["kaplan_break", 2, -1.0, 1.0], "heal": ["kaplan_heal", 3, -3.0, 1.0],
			"hurt": ["kaplan_hurt", 3, -5.0, 1.0], "wake": ["kaplan_alert", 2, -5.0, 1.0], "death": ["kaplan_death", 2, -3.0, 1.0], "sleep": ["kaplan_sleep", 3, -4.0, 1.0]},
	},
	# Rzeźnik (GDD §7.2, F4c; raport Rzeznik-AAA 2026-12-21): miniboss — ten sam kod co Wołek (zachowanie bruiser) z innymi danymi:
	# ciężka szarża z rozpędem, poślizgiem, odrzutem i otrząśnięciem (`charge`), przebija zamurowania i deski (`breaks_barricades`; kratka go zatrzymuje),
	# nie rzuca (`throws: false`), odporny na pojedyncze ogłuszenia (`stun_resist`), ale skumulowany ogień wybija mu równowagę (`poise`).
	# Etap 1: cios tylko przed siebie (`frontal`, `front_gap: 0.0`), styk ciał (`stop_gap: 16.0`, `reach: 22.0`), zwrot (`charge_face`), beczki/skrzynie (`shove_props`).
	# Etap 2: rozpęd/poślizg/odrzut/otrząśnięcie szarży (`charge_butcher`), równowaga (`poise`), ryk przy wykryciu (`alert`, `butcher_roar`).
	"rzeznik": {
		"tall": "squeeze",
		"hp": 400.0, "speed": 60.0, "damage": 2, "windup": 0.8, "reach": 22.0,
		"frontal": true, "stop_gap": 16.0, "front_gap": 0.0, "charge_face": true, "shove_props": true,
		"cooldown": 1.8, "leap": false, "hear": 180.0, "wake_near": 70.0, "sight": 240.0, "alert": 0.75, "alert_gesture": "butcher_roar",
		"behavior": "bruiser", "elite": true, "armor": 4.0, "stun_resist": true, "throws": false, "breaks_barricades": true, "claw_barricade": 30.0, "climbs_out": true, "sheet": "wolek",
		"charge": {"min": 100.0, "max": 320.0, "windup": 1.0, "time": 1.4, "run": 288.0, "mult": 3.2, "cd": 9.0, "crash_stun": 1.6, "damage": 2,
			"accel": 0.28, "skid": 0.55, "knock": 260.0, "recover": 0.45, "hit_r": 18.0, "clip": "charge_butcher"},
		"poise": {"max": 70.0, "leak": 16.0, "daze": 0.9, "immune": 5.0},
		"color": Color(0.5, 0.35, 0.33), "size": Vector2(26, 36), "hurt_h": 44.0, "knock": 8.0, "knock_mult": 0.05, "head": 0.2,
		"xp": 40, "scrap": 25, "supply": 0.6, "battery": 0.3, "ammo": 0.7, "health": 1.0, "hear_error": 96.0,
		# własny głos każdej akcji (raport Rzeznik-AAA S1–S3, etap 5): `voice_breath` — zapowiedź dopasowana do czasu zamachu i urwana razem z nim;
		# `warm` — rodziny tasaka i upadku (enemy_fx.gd, view3d.gd), wczytane przed walką
		"voice_breath": true, "warm": [["rzeznik_swing", 3], ["rzeznik_chop", 3], ["rzeznik_clang", 3], ["rzeznik_fall", 2]],
		"voice": {"attack": ["rzeznik_heave", 2, -0.5, 1.0], "charge": ["rzeznik_charge", 2, -1.5, 1.0], "alert": ["rzeznik_alert", 2, -0.5, 1.0], "daze": ["rzeznik_hurt", 3, -4.0, 1.0],
			"crash": ["rzeznik_hurt", 3, -5.0, 0.92], "recover": ["rzeznik_recover", 2, -2.5, 1.0], "cut": ["rzeznik_cut", 2, -5.0, 1.0], "skid": ["rzeznik_skid", 2, -6.5, 1.0], "climb": ["rzeznik_leap", 2, -3.0, 1.0],
			"death": ["rzeznik_death", 2, -2.5, 1.0], "sleep": ["rzeznik_sleep", 3, -3.0, 0.92]},
	},
	# Żerca (GDD §7.2, F4d): elita-porywacz, ZAMASKOWANY do porwania (niewidoczny i nietrafialny). Wyczuwa krew — leżących graczy (nie ludzi na nogach) w `devour.sense` px po trasie; skrada się, **porywa** (ujawnia się) i ciąga ze spowolnieniem
	# (`carry_speed`) do swojego domu. Po `devour.time` s od porwania „zjada": gracz wraca na start misji z wyposażeniem początkowym (nie ginie na stałe, GDD §4).
	# Zabity w tym czasie puszcza ofiarę (min. 6 s do wykrwawienia, można ją podnieść normalnie). Przy żywych graczach bije jak Skoczek.
	# Ukryty, który `devour.leave` s nie czuje leżącego, odchodzi z mapy (tylko przysłany przez Dyrektora).
	"zerca": {
		"tall": "squeeze",
		"hp": 300.0, "speed": 95.0, "damage": 1, "windup": 0.4, "reach": 13.0,
		"cooldown": 1.1, "leap": true, "hear": 240.0, "wake_near": 60.0, "sight": 280.0,
		"behavior": "devourer", "elite": true, "fire_shy": true, "stun_resist": true, "sheet": "skoczek", "ring_r": 60.0,
		"devour": {"time": 20.0, "sense": 520.0, "carry_speed": 0.6, "grab_r": 14.0, "noise": 6.0, "leave": 90.0},
		"color": Color(0.5, 0.52, 0.42), "size": Vector2(14, 22), "hurt_h": 30.0, "knock": 40.0, "knock_mult": 0.05, "head": 0.2,
		"xp": 30, "scrap": 20, "supply": 0.3, "battery": 0.3, "ammo": 0.3, "health": 0.5, "hear_error": 64.0, 
		# raport Zerca-AAA etap 5, enemy_devourer.gd `present`: osobny głos każdego zdarzenia, w ukryciu tylko `warn`
		"voice": {"attack": ["trzosek_attack", 3, -4.0, 0.7], "swing": ["zerca_swing", 3, -3.0, 1.0], "scream": ["zerca_take", 2, -2.0, 1.0], "warn": ["zerca_warn", 1, -4.0, 1.0],
			"hurt": ["zerca_hurt", 3, -3.0, 1.0], "skull": ["zerca_skull", 2, -2.0, 1.0], "sniff": ["zerca_sniff", 3, -3.0, 1.0], "feast": ["zerca_eat", 2, -2.0, 1.0],
			"free": ["zerca_free", 2, -2.0, 1.0], "death": ["zerca_death", 2, -2.0, 1.0]},
	},
}

## Wysoki wróg (CLEARANCE_PLAN.md): „avoid” — niższe miejsce działa na niego jak ściana (Kapłan), „squeeze” — schyla się w nim i obniża
## strefę trafień do prześwitu, „” — mieści się wszędzie. Stalker (stalker.gd) jest poza tym: przenika przeszkody, a schyla się tylko pod litą skałą (enemy3d.gd `phase`, `duck`).
static func tall_mode(kind: String) -> String:
	return String((DEFS.get(kind, {}) as Dictionary).get("tall", ""))

## Ile miejsca nad stopami (px) potrzebuje wysoki wróg: wysokość modelu, czyli `hurt_h` (pilnuje tego test_proportions.gd); 0 — nie jest wysoki.
static func tall_need(kind: String) -> float:
	return value(kind, "hurt_h") if tall_mode(kind) != "" else 0.0

## Zawartość dla rodzaju nieznanego (np. gniazdo, boss) — puste zamiast błędu.
static func has(kind: String) -> bool:
	return DEFS.has(kind)

## Szansa 0..1 (lub liczba) z pola `key` rodzaju; 0, gdy rodzaj albo pole nie istnieje.
static func value(kind: String, key: String) -> float:
	return float((DEFS.get(kind, {}) as Dictionary).get(key, 0.0))

## Elita (pole `elite: true`, GDD §7.2): mocny rodzaj z paskiem HP od początku spotkania; Dyrektor wypuszcza najwyżej `Director.MAX_ELITES` naraz.
static func is_elite(kind: String) -> bool:
	return bool((DEFS.get(kind, {}) as Dictionary).get("elite", false))

## Wszystkie rodzaje elit z danych.
static func elite_kinds() -> Array:
	var out: Array = []
	for k in DEFS:
		if is_elite(String(k)):
			out.append(String(k))
	return out

## XP za zabójstwo rodzaju (0 = brak wpisu: nie daje XP).
static func xp(kind: String) -> int:
	return int(value(kind, "xp"))

## Którzy z `count` wrogów rodzaju na mapie śpią od początku misji (pole `nap`): zawsze tyle samo (1.2: 3 z 8, 1.3: 1 z 3), a ziarno mapy wybiera miejsca.
## Bez globalnego losowania — host i klient z tego samego ziarna mają tych samych śpiących.
static func nappers(kind: String, count: int, map_seed: int) -> Array:
	var left: Array = range(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s nap %d" % [kind, map_seed])
	var out: Array = []
	for n in roundi(count * value(kind, "nap")):
		out.append(left.pop_at(rng.randi_range(0, left.size() - 1)))
	return out

## Zwrot stojącego na stanowisku nr `i` (−1 w lewo, 1 w prawo) z ziarna mapy, u hosta i klienta ten sam.
static func post_side(kind: String, i: int, map_seed: int) -> float:
	return -1.0 if hash("%s post %d %d" % [kind, i, map_seed]) & 1 else 1.0

## Głos rodzaju dla zdarzenia: [rodzina, liczba wariantów, głośność dB, wysokość] albo [] (milczy).
static func voice(kind: String, event: String) -> Array:
	var v: Dictionary = (DEFS.get(kind, {}) as Dictionary).get("voice", {})
	return v.get(event, [])

extends SceneTree
## Przegląd Stalkera z kamery gry (STALKER_PLAN.md ST0.4): plansze „przed” i „po” etapów ST1–ST6. Zwykli wrogowie usunięci, Reżyser
## wyłączony, gracz po lewej stronie najdłuższego płaskiego pasa mapy, Stalker po prawej. Przypadki `--case=`:
##   hunt    — budzi go hałas przy graczu z 280 px: podejście z ciemności, zapowiedź, wypad, cios, cofnięcie, drugi cios (gracz stoi)
##   dodge   — jak hunt, ale z początkiem zapowiedzi gracz ucieka biegiem 0,7 s: pudło, ucieczka o włos, nasłuch
##   fire    — z 240 px gracz strzela do niego (naciśnięcia co 10 klatek): spowolnienie, od połowy kubełka równowagi pełne naparcie i syk
##   cower   — PELLET-8 w swoim tempie od 170 px: trzeci strzał rzuca go na kolana (ST3.5), potem wstaje i idzie dalej, odporny
##   menace  — gracz odskakuje przed dwoma ciosami (bieg 0,7 s od startu zapowiedzi): druga groźba jest pełna i odchodzi mimo hałasu 90 (ST3.1)
##   search  — hałas 110 px od nieruchomego gracza: dochodzi, 4 s nasłuchuje, obchodzi 2–3 miejsca, w każdym węszy, i odchodzi (ST3.3)
##   sniff   — czatuje (Uwaga 40) i idzie na hałas za plecami przykucniętego gracza: obwąchuje go z 24 px i idzie dalej (ST3.4)
##   lurk    — Uwaga 40, hałas 60 px przed graczem: podchodzi z 440 px czatując i nasłuchuje w źródle
##   light   — czatuje (Uwaga 40) 115 px od gracza: same oczy; po 1,5 s gracz zapala latarkę — odsłonięcie, Stalker idzie na światło
##   wake    — śpi 45 px od gracza: hałas przy graczu go budzi, ale wychodzi dopiero spoza kadru (ST2.3) i przychodzi; po 10 s Uwaga spada do 10
##             i odchodzi w ciemność (ST2.4)
##   emerge  — śpi w litej ścianie, hałas budzi go na oczach gracza stojącego 124 px od niej, z latarką na murze od pierwszych trzasków:
##             zapowiedź, pazury, głowa, krok na podłogę (ST2.3)
##   withdraw — poluje między ścianą a graczem, Uwaga spada do 10: staje, idzie do ściany i w nią wnika (ST2.4)
##   climb   — hałas na pomoście 20–90 px nad podłogą blisko gracza: wspinaczka, skoki i zeskoki po krawędziach nawigacji
##   bait    — jak hunt, w połowie pierwszej zapowiedzi Q (wabik) na drugim końcu pasa: przerwany cios, zwrot ku wabikowi
##   smash   — mapa z wejściem do zabicia deskami (1.2: brama wyważona na starcie; t_mine: pusty otwór `:`): komplet desek na drodze do gracza
##             — dojście, ciosy, przejście
##   ram     — mapa z zamkniętymi drzwiami metalowymi (1.2, 1.3): taranuje je barkiem (ST2.6). Gracz stoi za drzwiami, więc słyszy i widzi
##             tylko pył; z `--key` stoi po stronie Stalkera, żeby było widać pozę
##   edges   — po kolei wszystkie ruchy po krawędziach nawigacji, które są na mapie (ST2.5, stalker_climb.gd `Move`), gracz stoi z boku;
##             nie na 1.1, gdzie Stalker jest przechodzący i hałas budzi go tylko poza kadrem
##   lowceil — lita skała 44–54 px nad stopami (ST4.1): Stalker idzie pod nią do gracza stojącego 2 kafle za niskim miejscem
##   grate   — pomost albo krata niżej niż 54 px nad stopami: przenikanie (enemy3d.gd `phase`) w drodze do gracza
## Poza `wake`, `emerge`, `withdraw`, `menace` i `search` budzi się i zasypia w miejscu (`lair_on = false`; nie ma wtedy też groźby ani
## szukania), żeby plansze kolejnych etapów miały te same ujęcia.
## `--key` dokłada lampę przeglądową przy modelu (kształt i materiał w ciemności), `--every=N` zapisuje JPG okna co N klatek (domyślnie 3).
## Dziennik `log.txt`: wiersz na każdą klatkę — stan `st`, liczniki kontraktu widoku, prześwit nad głową, prostokąty modelu i gracza
## na ekranie (`img=1`: jest kadr `f_NNNN.jpg`). Stykówki: `python tools/stalker_sheet.py`.
## Z dźwiękiem (ST6.4): `--write-movie KATALOG/film.avi` przed `--path` i `--every=100000` zamiast kadrów; klatka t dziennika to klatka
## `f0` + t − 1 filmu. Ślepy test sytuacji składa z takich nagrań `python tools/stalker_quiz.py`.
## Okno pisze do profilu gracza — uruchamiaj tylko z `override.cfg` QA (skill gameon-qa), np.:
##   godot --fixed-fps 60 --resolution 1920x1080 --path prototype --script tools/shot_stalker.gd -- --host --nobot --nohud --mission=z1_m3 --out=C:/tmp/st --case=hunt [--key]

const Level3D := preload("res://scripts/level3d.gd")
const Climb := preload("res://scripts/stalker_climb.gd")
const Lair := preload("res://scripts/stalker_lair.gd")
const Nav := preload("res://scripts/nav.gd")
const Guns := preload("res://scripts/weapons.gd")
const DUR := {"hunt": 660, "dodge": 600, "fire": 480, "light": 600, "wake": 960, "emerge": 330, "withdraw": 330, "climb": 420, "bait": 540, "smash": 720, "ram": 900, "edges": 2100,
	"lowceil": 600, "grate": 600, "cower": 480, "menace": 900, "search": 1260, "sniff": 420, "lurk": 570}
const DIST := {"hunt": 280.0, "dodge": 280.0, "fire": 240.0, "light": 115.0, "wake": 45.0, "climb": 150.0, "bait": 280.0, "cower": 240.0, "menace": 280.0,
	"search": 260.0, "sniff": 110.0, "lurk": 440.0}
const SHOT_FROM := 92.0                 ## px: `cower` — z tej odległości gracz zaczyna strzelać (dalej śrut PELLET-8 słabnie)…
const SHOT_EVERY := 48                  ## …co tyle klatek (tempo PELLET-8, 0,8 s), aż Stalker padnie na kolana, najwyżej SHOT_MAX razy
const SHOT_MAX := 6
const RUN_AWAY := 42                    ## klatek ucieczki w `dodge` i `menace`
const SETUP_FROM := 300                 ## klatki na wczytanie misji
const SETUP_UNTIL := 900                ## bez gracza, poziomu albo Stalkera do tej klatki — błąd

var _m: Node
var _f := 0
var _out := "C:/tmp/stalker"
var _case := "hunt"
var _every := 3
var _key := false
var _key_light: OmniLight3D
var _lvl: Node2D
var _p: CharacterBody2D
var _s: CharacterBody2D
var _nm: Node
var _start := -1
var _log: PackedStringArray = []
var _a := Vector2.ZERO
var _b := Vector2.ZERO
var _p0 := Vector2.ZERO
var _s0 := Vector2.ZERO
var _high := Vector2.INF
var _noise := -1.0
var _ev: PackedStringArray = []
var _why := ""
var _dodge_t := -1
var _dodge_key := ""
var _shots := 0
var _knelt := false
var _baited := false
var _was_wind := false
var _was_awake := false
var _was_st := -1
var _seqs := Vector4i.ZERO
var _edges: Array = []                  ## `edges`: [Plan, skąd podchodzi, gdzie stoi gracz]
var _edge_i := -1
var _edge_t := 0
var _wall := 0                          ## `emerge`, `withdraw`: po której stronie `_s0` stoi ściana
var _hp_seen := -1                     ## zdrowie gracza w tej klatce przed odnowieniem (dziennik `hp`, zdarzenie `hurt`)
var _hp_last := -1
var _done := false                      ## Audio.quit_game opróżnia miks przez kilka klatek — w tym czasie nic już nie rób

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--case="):
			_case = a.substr(7)
		elif a.begins_with("--every="):
			_every = maxi(1, int(a.substr(8)))
		elif a == "--key":
			_key = true
	if not DUR.has(_case):
		push_error("shot_stalker: nieznany przypadek %s (%s)" % [_case, ", ".join(PackedStringArray(DUR.keys()))])
	DirAccess.make_dir_recursive_absolute(_out)
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_m)
	current_scene = _m

# ---------------------------------------------------------------- miejsce na mapie

## Kafel płaskiego pasa: lity grunt z powierzchnią ziemi albo betonu, 4 wolne kafle nad nim.
func _walkable(c: int, r: int) -> bool:
	if not _lvl._is_solid(c, r) or not _lvl.KINDS.has(_lvl._ch(c, r)) or int(_lvl.KINDS[_lvl._ch(c, r)][2]) != 0:
		return false
	var surf := String(_lvl.KINDS[_lvl._ch(c, r)][1])
	if not ["dirt", "concrete"].has(surf if surf != "" else "dirt"):
		return false
	for up in range(1, 5):
		if _lvl._is_solid(c, r - up):
			return false
	return true

## Najdłuższy płaski pas mapy: `_a` (lewy koniec) i `_b` (prawy), stopy na wierzchu kafla.
func _longest_run() -> int:
	var rows: Array = _lvl._map
	var best := 0
	for r in range(3, rows.size()):
		var c := 0
		var width := (rows[r] as String).length()
		while c < width:
			if not _walkable(c, r):
				c += 1
				continue
			var s := c
			while c < width and _walkable(c, r):
				c += 1
			if c - s > best:
				best = c - s
				var t := float(_lvl.TILE)
				_a = _lvl.to_global(Vector2(s * t + t * 0.5, r * t))
				_b = _lvl.to_global(Vector2((c - 1) * t + t * 0.5, r * t))
	return best

## Podłoga pod niskim stropem: lity kafel, dwa wolne nad nim (ciało ruchu), bez pomostu tuż nad stopami.
func _floor_ok(c: int, r: int) -> bool:
	return _lvl._is_solid(c, r) and not _lvl._is_solid(c, r - 1) and not _lvl._is_solid(c, r - 2) and not _lvl._is_platform_cell(c, r - 1)

## [prześwit nad stopami (px, najwyżej 64), kształt pierwszej przeszkody nad głową: 1 — lita skała, 0…1 — pomost lub krata, 0 — nic].
func _over(c: int, r: int) -> Array:
	var t := float(_lvl.TILE)
	var room := float(_lvl.headroom((float(c) + 0.5) * t, float(r) * t, 64.0))
	for rr in range(r - 1, maxi(r - 6, -1), -1):
		var shape := float(_lvl.cell_shape(c, rr))
		if shape > 0.0:
			return [room, shape]
	return [room, 0.0]

func _low(c: int, r: int, want: String) -> bool:
	var o := _over(c, r)
	var room := float(o[0])
	if room >= 54.0:
		return false
	return (room >= 44.0 and float(o[1]) >= 1.0) if want == "lowceil" else (float(o[1]) > 0.0 and float(o[1]) < 1.0)

## Niskie miejsce dla `lowceil` / `grate`: pierwszy niski kafel danego rodzaju od strony podejścia; Stalker startuje 6–10 kafli przed nim
## (podłoga, w której mieści się jego ciało, 30 px), gracz stoi 2 kafle za niskim odcinkiem (≥ 40 px nad stopami). Wygrywa długie
## podejście, otwarte kafle przed niskim miejscem (kontrast) i długi niski odcinek (najwyżej 4 kafle).
func _find_low(want: String) -> bool:
	var t := float(_lvl.TILE)
	var rows: int = (_lvl._map as Array).size()
	var cols: int = (_lvl._map[0] as String).length()
	var best := -1
	var seen := 0
	for r in range(3, rows):
		for c in range(12, cols - 16):
			if not _floor_ok(c, r) or not _low(c, r, want):
				continue
			seen += 1
			for dir: int in [-1, 1]:
				if _low(c - dir, r, want):
					continue                                    # liczy się pierwszy niski kafel od strony podejścia
				var k := 0
				var open := 0
				while k < 10 and _fits(c - dir * (k + 1), r, 30.0):
					k += 1
					if float(_over(c - dir * k, r)[0]) >= 54.0:
						open += 1
				var seg := 0
				while seg < 6 and _floor_ok(c + dir * seg, r) and _low(c + dir * seg, r, want):
					seg += 1
				var pc := c + dir * (seg + 2)
				var ok := k >= 6 and seg >= 1 and _fits(pc, r, 40.0)
				for j in range(seg, seg + 2):
					ok = ok and _fits(c + dir * j, r, 30.0)
				if not ok:
					continue
				var score := k + open + 3 * mini(seg, 4)
				if score > best:
					best = score
					_s0 = _lvl.to_global(Vector2((float(c - dir * k) + 0.5) * t, float(r) * t))
					_p0 = _lvl.to_global(Vector2((float(pc) + 0.5) * t, float(r) * t))
					_why = "niski kafel (%d, %d): prześwit %.0f px, kształt %.2f, podejście %d (otwarte %d), niski odcinek %d" % [c, r,
						float(_over(c, r)[0]), float(_over(c, r)[1]), k, open, seg]
	if best < 0:
		_why = "brak miejsca %s na tej mapie (niskich kafli %d)" % [want, seen]
	return best >= 0

## `emerge`, `withdraw`: ściana (stalker_lair.gd) przy długiej podłodze z ziemi albo betonu, gracz 124 px od niej, obaj w zasięgu legowiska.
## `_wall` — strona ściany, `_s0` — węzeł przed nią.
func _find_wall() -> bool:
	var nav: Nav = _lvl.nav
	var sc := Lair.scene(_lvl, [], _s._home)
	var ids: Array = Lair.flood(nav, [nav.nearest_id(_s._home)], INF).keys()
	ids.sort()
	var best := -1
	for id: int in ids:
		var at := nav.get_point_position(id)
		var side := Lair.wall_side(sc, at)
		if side == 0 or not Lair.wall_room(sc, id, side):
			continue
		var t := float(_lvl.TILE)
		var c := floori(at.x / t)
		var r := roundi(at.y / t)
		var n := 0
		while n < 16 and _walkable(c - side * n, r):
			n += 1
		if n > 10 and n > best:
			best = n
			_wall = side
			_s0 = at
			_p0 = at - Vector2(float(side) * (Lair.WALL_R + 4.0), 0.0)
	_why = "ściana %+d przy %s, podłogi %d kafli" % [_wall, _s0, best] if best > 0 else "brak ściany z podłogą dłuższą niż 10 kafli na tej mapie (z1_m3 ją ma)"
	return best > 0

## Podłoga z prześwitem co najmniej `need` px nad stopami.
func _fits(c: int, r: int, need: float) -> bool:
	return _floor_ok(c, r) and float(_over(c, r)[0]) >= need

func _setup() -> bool:
	for p in get_nodes_in_group("players"):
		if not bool(p.get("is_bot")):
			_p = p
	_lvl = get_first_node_in_group("level") as Node2D
	_nm = root.get_node("NoiseMgr")
	_s = get_first_node_in_group("stalker") as CharacterBody2D
	if _p == null or _lvl == null or _s == null:
		_why = "gracz %s, poziom %s, Stalker %s" % [_p != null, _lvl != null, _s != null]
		return false
	for e in get_nodes_in_group("enemies"):
		if e != _s:
			e.queue_free()
	root.get_node("Director").set_process(false)
	var n := _longest_run()
	match _case:
		"smash":
			var open: Array = (_lvl._wall_defs as Array).filter(func(d: Dictionary) -> bool: return bool(d.get("start_open", false)))
			if open.is_empty():
				_why = "brak wejścia do zabicia deskami na tej mapie (smash: z1_m2, t_mine)"
				return false
			var gate := String(open[0]["name"])
			var feet: Vector2 = open[0]["pos"]
			_lvl.plank_stock = int(_lvl.board_total(gate))
			for k in int(_lvl.board_total(gate)):
				_lvl.nail_board(gate)
			_s0 = feet + Vector2(-160, 0)
			_p0 = feet + Vector2(80, 0)
			_why = "%s %s, deski %d" % [gate, feet, int(_lvl.boards_of(gate))]
		"ram":
			var door: Node2D = null
			for b in get_nodes_in_group("breakables"):
				if String((b as Node).get("mat_id")) == "door_metal" and float((b as Node).get("hp")) > 0.0:
					door = b
					break
			if door == null:
				_why = "brak zamkniętych drzwi metalowych na tej mapie"
				return false
			_s0 = door.global_position + Vector2(-70, 0)
			_p0 = door.global_position + Vector2(-125 if _key else 50, 0)
			_s.set_meta("ram", door)
			_why = "%s w %s" % [door.name, door.global_position]
		"edges":
			_find_edges()
			if _edges.is_empty():
				_why = "brak krawędzi na tej mapie"
				return false
			_p0 = _edges[0][2]
			_s0 = _edges[0][1]
			_why = ", ".join(PackedStringArray(_edges.map(func(e: Array) -> String: return "%s %s" % [Climb.MOVE_NAMES[(e[0] as Climb.Plan).move], (e[0] as Climb.Plan).from])))
		"lowceil", "grate":
			if not _find_low(_case):
				return false
		"emerge", "withdraw":
			if not _find_wall():
				return false
			if _case == "withdraw":
				_s0 -= Vector2(float(_wall) * 80.0, 0.0)
		"menace":
			_p0 = _a + Vector2(minf(200.0, (_b.x - _a.x) * 0.45), 0)          # ucieka w lewo, potem dalej w lewo: ma dokąd
			_s0 = Vector2(minf(_p0.x + float(DIST[_case]), _b.x - 8.0), _a.y)
		_:
			_p0 = _a + Vector2(24, 0)
			_s0 = Vector2(minf(_p0.x + float(DIST.get(_case, 200.0)), _b.x - 8.0), _a.y)
	_p.global_position = _p0
	_p.velocity = Vector2.ZERO
	_s.lair_on = _case in ["wake", "emerge"]
	_place_stalker(_s0)
	_nm.level = 0.0
	_s.awake = false
	if _case == "emerge":
		_s._in_wall = _wall
	if _case == "climb":
		var nav: AStar2D = _lvl.nav
		var best := INF
		for id in nav.get_point_ids():
			var q := nav.get_point_position(id)
			var dy := _a.y - q.y
			if dy < 20.0 or dy > 90.0 or absf(q.x - _p0.x) > 170.0:
				continue
			if (nav.call("find_path", _s0, q) as Array).is_empty():
				continue
			var sc := absf(q.x - (_p0.x + 60.0)) + absf(dy - 40.0)
			if sc < best:
				best = sc
				_high = q
		_why = "pomost %s" % _high
	_log.append("setup case=%s f0=%d run=%d a=%s b=%s player=%s stalker=%s%s" % [_case, _f, n, _a, _b, _p0, _s0, (" | " + _why) if _why != "" else ""])
	return true

func _place_stalker(pos: Vector2) -> void:
	_s.global_position = pos
	_s._remote_pos = pos
	_s._attack_timer = 0.0
	_s._hesitate = 0.0
	_s._slow = 0.0
	_s._forget_arc()
	_s._retreat_timer = 0.0
	_s._listen = 0.0
	_s._windup = 0.0
	_s._windup_target = null
	_s.winding = false
	_s._arrived = false
	_s._drop_path()

## Najczęstsza krawędź każdego ruchu (`Climb.Move`) z miejscem podejścia (węzeł marszu za plecami) i punktem dla gracza z boku: węzeł
## 30–75 px od środka krawędzi, poza jej torem — stamtąd ciało jest odsłonięte, a kamera stoi w miejscu.
func _find_edges() -> void:
	var nav: AStar2D = _lvl.nav
	var groups := {}
	for id in nav.get_point_ids():
		var from := nav.get_point_position(id)
		for nb in nav.get_point_connections(id):
			var kind: int = nav.call("edge_kind", id, nb)
			if kind == Nav.Edge.WALK:
				continue
			var to := nav.get_point_position(nb)
			var bits := Climb.scan(kind, from, to, Callable(_lvl, "cell_shape"))
			var key := Vector3i(Climb.move_of(kind, from, to, bits), roundi(absf(to.x - from.x)), roundi(from.y - to.y))
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append([kind, from, to, bits, id])
	var keys := groups.keys()
	keys.sort_custom(func(x: Vector3i, y: Vector3i) -> bool: return (groups[x] as Array).size() > (groups[y] as Array).size())
	var found := {}
	for key: Vector3i in keys:
		if found.has(key.x):
			continue
		for e: Array in groups[key]:
			var plan := Climb.plan(e[0], e[1], e[2], e[3])
			var start := Vector2.INF
			for nb in nav.get_point_connections(int(e[4])):
				var q := nav.get_point_position(nb)
				if int(nav.call("edge_kind", int(e[4]), nb)) == Nav.Edge.WALK and (q.x - (e[1] as Vector2).x) * plan.dir < -1.0:
					start = q
			var mid := ((e[1] as Vector2) + (e[2] as Vector2)) * 0.5
			var stand := Vector2.INF
			for pid in nav.get_point_ids():
				var q := nav.get_point_position(pid)
				var d := q.distance_to(mid)
				if d < 30.0 or d > 75.0 or absf(q.x - (e[1] as Vector2).x) < 14.0 or absf(q.x - (e[2] as Vector2).x) < 14.0:
					continue
				if stand == Vector2.INF or d < stand.distance_to(mid):
					stand = q
			var path: Array = nav.call("find_path", e[1], e[2])
			if start == Vector2.INF or stand == Vector2.INF or path.size() != 2:
				continue
			found[key.x] = [plan, start, stand]
			break
	for mv in Climb.EDGE_MOVES:
		if found.has(mv):
			_edges.append(found[mv])

# ---------------------------------------------------------------- scenariusz

func _wake(at: Vector2, pin: float) -> void:
	_nm.level = 20.0
	_nm.add_noise(75.0, at)
	_noise = pin

## Broń z pełnym magazynkiem w dłoni gracza (jak weapon_test.gd `equip`).
func _take_gun(key: String) -> void:
	var w: int = Guns.index_of(key)
	var wc: Node = _p.get("weapons")
	wc.loadout[0] = w
	wc.slot = 0
	wc.mags[w] = Guns.def(w).mag
	wc.loaded.erase(w)
	wc.cd = 0.0
	wc.firing = false

func _step(t: int) -> void:
	match _case:
		"hunt", "lowceil", "grate", "smash":
			if t == 10:
				_wake(_p0, 90.0)
				_ev.append("wake")
		"ram":
			if t == 10:
				_wake((_s.get_meta("ram") as Node2D).global_position + Vector2(50, 0), 90.0)
				_ev.append("wake")
			if t == 12:
				_s._smash = _s.get_meta("ram")                  # także gdy obok jest inna droga: pokaz samego taranowania
				_s._smash_side = -1.0
				_s._smash_for = _s.target_pos
				_s._smash_cd = float(_s.SMASH_FIRST)
				_s.smash_move = int(_s.Smash.RAM)
		"edges":
			_step_edges()
		"dodge", "menace":
			if t == 10:
				_wake(_p0, 90.0)
				_ev.append("wake")
			if t == 14 and _case == "menace":
				_s.lair_on = true
			if _s.winding and not _was_wind and (_dodge_t < 0 or _case == "menace"):
				_dodge_t = t
				_dodge_key = "move_left" if _s.global_position.x >= _p.global_position.x else "move_right"
				Input.action_press(_dodge_key)
				_ev.append("dodge")
			if _dodge_t >= 0 and t == _dodge_t + RUN_AWAY:
				Input.action_release(_dodge_key)
				_ev.append("stop")
		"cower":
			if t == 10:
				_take_gun("srut8")
				_p.set("flashlight", true)                         # kto strzela, ten się nie chowa — klęk widać w snopie
				_wake(_p0, 90.0)
				_ev.append("wake")
			if _shots == 0 and t > 20 and _s.global_position.distance_to(_p.global_position) <= SHOT_FROM:
				_dodge_t = t
			_knelt = _knelt or int(_s.st) == int(_s.St.COWER)
			if _dodge_t >= 0 and not _knelt and _shots < SHOT_MAX and (t - _dodge_t) % SHOT_EVERY == 0:
				_shots += 1
				Input.action_press("fire")
				_ev.append("shot%d" % _shots)
			elif _dodge_t >= 0 and (t - _dodge_t) % SHOT_EVERY == 2:
				Input.action_release("fire")
		"search":
			if t == 10:
				_wake(_p0 + Vector2(110, 0), 90.0)
				_ev.append("wake")
			if t == 14:
				_s.lair_on = true
				_noise = 50.0
		"sniff":
			if t == 2:
				Input.action_press("crouch")
			if t == 10:
				_wake(_p0 + Vector2(-60, 0), 90.0)                  # dalej niż gracz: mija go po drodze
				_ev.append("wake_lurk")
			if t == 16:
				_noise = 40.0
		"lurk":
			if t == 10:
				_wake(_p0 + Vector2(60, 0), 90.0)
				_ev.append("wake_lurk")
			if t == 16:
				_noise = 40.0
		"bait":
			if t == 10:
				_wake(_p0, 90.0)
				_ev.append("wake")
			if not _baited and _s.winding and float(_s._windup) <= float(_s._windup_duration) * 0.5:
				_baited = true
				_nm.overcharge_charges = maxi(int(_nm.overcharge_charges), 1)
				_ev.append("Q" if bool(_nm.use_overcharge(_b, _p)) else "Q-odrzucone")
		"fire":
			if t == 10:
				_wake(_p0, 90.0)
				_ev.append("wake")
			if t >= 40 and t % 10 == 0:
				Input.action_press("fire")
			elif t >= 40 and t % 10 == 2:
				Input.action_release("fire")
		"light":
			if t == 10:
				_wake(_s0, 90.0)                                 # obudzony przy sobie, potem czatuje (Uwaga 40 < 45) i nasłuchuje
				_ev.append("wake_lurk")
			if t == 16:
				_noise = 40.0
			if t == 100:
				_p.set("flashlight", true)
				_ev.append("flashlight")
		"climb":
			if t == 10 and _high != Vector2.INF:
				_wake(_high, 90.0)
				_ev.append("noise_high")
		"wake":
			if t == 60:
				_wake(_p0, 90.0)
				_ev.append("wake")
			if t == 600:
				_noise = 10.0
				_ev.append("quiet")
		"emerge":
			if t == 40:
				_wake(_p0, 90.0)
				_ev.append("wake")
			if t == 60:
				_p.set("flashlight", true)
		"withdraw":
			if t == 10:
				_wake(_s0 - Vector2(float(_wall) * 24.0, 0.0), 90.0)
				_ev.append("wake")
			if t == 14:
				_s.lair_on = true
				_p.set("flashlight", true)
			if t == 40:
				_noise = 10.0
				_ev.append("quiet")
	if _s.winding and not _was_wind:
		_ev.append("windup")
	if not _s.winding and _was_wind:
		_ev.append("strike")
	if _s.awake != _was_awake:
		_ev.append("awake" if _s.awake else "asleep")
	var st := int(_s.st)
	if st != _was_st and st in [int(_s.St.COWER), int(_s.St.EMERGE), int(_s.St.WITHDRAW), int(_s.St.LISTEN), int(_s.St.SEARCH), int(_s.St.SNIFF)]:
		_ev.append(_s.ST_NAMES[st])
	var seqs := Vector4i(int(_s.hit_seq), int(_s.lit_seq), int(_s.bait_seq), int(_s.smash_seq))
	for i in 4:
		if seqs[i] != _seqs[i] and t > 0:
			_ev.append(["hit", "lit", "baited", "smash"][i])
	_seqs = seqs
	_was_st = st
	_was_wind = _s.winding
	_was_awake = _s.awake

## `edges`: gracz i uśpiony Stalker na miejscach, 24 klatki na kamerę, hałas na końcu krawędzi; 30 klatek po niej następna.
func _step_edges() -> void:
	_s._attack_timer = 5.0                                          # sam ruch, bez ciosów w gracza
	_edge_t += 1
	var over := _edge_i < 0 or _edge_t > 330 or (_edge_t > 40 and _s._edge == null and _s.global_position.distance_to((_edges[_edge_i][0] as Climb.Plan).to) < 6.0)
	if over and _edge_i + 1 < _edges.size():
		if _edge_i >= 0 and _edge_t < 330 and not _s.has_meta("rest"):
			_s.set_meta("rest", _edge_t + 30)
			return
		if _s.has_meta("rest") and _edge_t < int(_s.get_meta("rest")):
			return
		_s.remove_meta("rest")
		_edge_i += 1
		_edge_t = 0
		_nm.level = 0.0
		_noise = -1.0
		_s.awake = false
		_place_stalker(_edges[_edge_i][1])
		_p.global_position = _edges[_edge_i][2]
		_p.velocity = Vector2.ZERO
	if _edge_t == 24:
		_wake((_edges[_edge_i][0] as Climb.Plan).to, 90.0)
		_ev.append("edge_" + String(Climb.MOVE_NAMES[(_edges[_edge_i][0] as Climb.Plan).move]))

func _process(_d: float) -> bool:
	if _done:
		return false
	_f += 1
	if _start < 0:
		if _f < SETUP_FROM:
			return false
		if not _setup():
			if _f >= SETUP_UNTIL or not _why.begins_with("gracz"):
				print("SHOT stalker %s: FAIL — %s" % [_case, _why])
				_quit(1)
			return false
		_start = _f
		return false
	var t := _f - _start
	_step(t)
	if _noise >= 0.0:
		_nm.level = _noise
	if is_instance_valid(_p):
		_hp_seen = int(_p.get("hp"))
		if _hp_last >= 0 and _hp_seen < _hp_last:
			_ev.append("hurt")
		if bool(_p.get("dead")):
			_ev.append("down")
			_p.call("_do_revive")
		_p.set("hp", maxi(int(_p.get("hp")), 6))                      # gracz żyje do końca nagrania
		_hp_last = int(_p.get("hp"))
	_key_step()
	var img := t >= 4 and t % _every == 0
	if img:
		root.get_texture().get_image().save_jpg("%s/f_%04d.jpg" % [_out, t], 0.9)
	_log.append(_row(t, img))
	_ev.clear()
	if t > int(DUR.get(_case, 600)):
		var fa := FileAccess.open(_out + "/log.txt", FileAccess.WRITE)
		fa.store_string("\n".join(_log) + "\n")
		fa.close()
		print("SHOT stalker %s: %d klatek -> %s" % [_case, _log.size() - 1, _out])
		_quit(0)
	return false

func _quit(code: int) -> void:
	_done = true
	for a: String in ["fire", "move_left", "move_right", "crouch"]:
		Input.action_release(a)
	root.get_node("Audio").quit_game(code)

## Wiersz dziennika: pola `klucz=wartość` bez spacji w wartościach (zdarzenia łączy „+”); czyta je `tools/stalker_sheet.py`.
func _row(t: int, img: bool) -> String:
	var body: AnimatedSprite2D = _s._spr[0] if not (_s._spr as Array).is_empty() else null
	var e := _model()
	var lk: Vector3 = _s.look
	var room := float(_lvl.headroom(_s.global_position.x, _s.global_position.y, 64.0))
	return ("t=%d ev=%s d=%.0f st=%s st_t=%.2f awake=%d wind=%d climb=%d anim=%s reveal=%.2f eye=%.2f vis=%d hp=%d y=%.0f air=%s room=%.0f "
		+ "menace=%.2f poise=%.0f look=%.0f,%.0f,%.0f seq=%d/%d/%d/%d img=%d box=%s pbox=%s") % [t, "+".join(_ev) if not _ev.is_empty() else "-",
		_s.global_position.distance_to(_p.global_position), _s.ST_NAMES[int(_s.st)], float(_s.st_t), int(_s.awake), int(_s.winding), int(_s.climb),
		body.animation if body != null else "-", body.modulate.a if body != null else -1.0, float(e.get("_eye_a")) if e != null else -1.0,
		int(e.visible) if e != null else 0, _hp_seen, _s.global_position.y, str(e.get("_airborne")) if e != null else "-", room,
		float(_s.menace), float(_s._poise), lk.x, lk.y, lk.z, _seqs.x, _seqs.y, _seqs.z, _seqs.w, int(img), _screen_box(), _player_box()]

func _model() -> Node3D:
	var v := _m.get_node_or_null("View3D")
	if v == null or not is_instance_valid(_s):
		return null
	var ens: Dictionary = v.get("_enemies")
	var it: Variant = ens.get(_s.get_instance_id())
	if it is Array and not (it as Array).is_empty():
		for x in it:
			if x is Node3D:
				return x
	elif it is Node3D:
		return it
	return null

## Lampa przeglądowa (`--key`): ciepłe światło z cieniem z góry i z przodu modelu — bryła i materiał w ciemności mapy.
func _key_step() -> void:
	if not _key:
		return
	var e := _model()
	if e == null:
		return
	if _key_light == null:
		_key_light = OmniLight3D.new()
		_key_light.light_color = Color(1.0, 0.93, 0.84)
		_key_light.light_energy = 2.2
		_key_light.omni_range = 7.0
		_key_light.shadow_enabled = not _case in ["smash", "ram"]        # przy drzwiach i w korytarzu mur zasłoniłby mu lampę
		e.get_parent().add_child(_key_light)
	var at := Vector3(-1.6, 2.2, 2.4)
	if _wall != 0:
		at = Vector3(-2.6 * float(_wall), 2.6, 2.2)                          # przed licem ściany, z której wychodzi
	_key_light.global_position = e.global_position + at

func _cam() -> Camera3D:
	var v := _m.get_node_or_null("View3D")
	return v.get("_cam_a") if v != null else null

## Prostokąt modelu Stalkera na ekranie (x0,y0,x1,y1; 4,4 m wysokości od stóp) albo „-”.
func _screen_box() -> String:
	var e := _model()
	var cam := _cam()
	if e == null or cam == null:
		return "-"
	var a := cam.unproject_position(e.global_position)
	var b := cam.unproject_position(e.global_position + Vector3(0.0, 4.4, 0.0))
	return "%.0f,%.0f,%.0f,%.0f" % [a.x - (a.y - b.y) * 0.35, b.y, a.x + (a.y - b.y) * 0.35, a.y]

## Prostokąt gracza na ekranie (z pozycji symulacji, 30 px wzrostu).
func _player_box() -> String:
	var cam := _cam()
	if cam == null or not is_instance_valid(_p):
		return "-"
	var a := cam.unproject_position(Level3D.px_to_m(_p.global_position))
	var b := cam.unproject_position(Level3D.px_to_m(_p.global_position + Vector2(0, -30)))
	return "%.0f,%.0f,%.0f,%.0f" % [a.x - (a.y - b.y) * 0.4, b.y, a.x + (a.y - b.y) * 0.4, a.y]

extends RefCounted
## Warstwa obrażeń — jedyne miejsce, w którym broń „robi krzywdę".
##
## Pocisk, promień, płomień, cios i wybuch budują `info` (słownik) i wołają
## Combat.apply(cel, info). Cel implementuje take_hit(info) -> Dictionary
## {hit, dealt, killed, mat}; cele bez take_hit dostają dawne take_bullet*,
## więc nic starego się nie psuje. Wszystko rozstrzyga SERWER.
##
## info:
##   w        id broni (Weapons)          amount   obrażenia po spadku z dystansu
##   pos      punkt trafienia              dir      kierunek lotu (jednostkowy)
##   shooter  id peera strzelca            type     "bullet"|"beam"|"rail"|"fire"|"melee"|"blast"
##   knock    odrzut (px/s)                stun     ogłuszenie (s)      ignite  podpalenie (s)
##   crit_mult mnożnik za głowę            backstab cios w plecy/śpiącego (melee)
##   heavy    ciężki efekt (strzelba, wybuch)  silent  nie budzi i nie hałasuje
##   pull     linka (ulepszenie SINEW-6): px/s, z jaką trafiony wróg leci ku strzelcowi
##   execute  ułamek HP, poniżej którego cios białą bronią zabija na miejscu (ulepszenie maczety)
##   seen     chwila (zegar LagComp), w której strzelec-klient widział cel; tylko trafienie z kompensacją opóźnienia, na żywo klucza nie ma
##   shot     numer strzału do celności w dzienniku (SessionLog.note_shot); brak albo 0 — to nie strzał (cios, mina, ogień)

const Layers := preload("res://scripts/layers.gd")
const EnemyDefs := preload("res://scripts/enemy_defs.gd")
const Weapons := preload("res://scripts/weapons.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const HitDir := preload("res://scripts/hit_dir.gd")

const Hurtbox := preload("res://scripts/hurtbox.gd")
const Sight := preload("res://scripts/sight.gd")

## Obrażenia wybuchu rosną do środka: na brzegu zostaje ta część.
const BLAST_EDGE := 0.5
const SUPPORT_BLAST_R := 16.0      ## px (~1 m): granat łamie stempel tylko tak blisko belki — rzucony na wroga obok nie wywołuje zawału (BARRIER_FIX_PLAN.md B0); ładunek burzący pełnym promieniem

## `build` = części strzelca i typ naboju (Weapons.build_of): niosą podpalenie, ogłuszenie, odrzut, krytyk i przebicie pancerza (`ap`).
static func make_info(w: int, amount: float, pos: Vector2, dir: Vector2, shooter: int, type: String, build := 0) -> Dictionary:
	var d: RefCounted = Weapons.def_build(w, build)
	return {
		"w": w, "amount": amount, "pos": pos, "dir": dir, "shooter": shooter, "type": type,
		"knock": d.knock, "stun": d.stun, "ignite": d.ignite, "crit_mult": d.crit_mult,
		"backstab": false, "heavy": d.pellets >= 5 or d.kind == Weapons.Kind.RAIL,
		"silent": false, "crit": false, "execute": d.execute_frac, "pull": d.pull, "ap": d.armor_pen, "build": build,
		"pellets": maxi(1, int(d.pellets)),
	}

## Zadaje obrażenia celowi (serwer). Zwraca {hit, dealt, killed, mat, crit}.
static func apply(target: Node, info: Dictionary) -> Dictionary:
	var res := {"hit": false, "dealt": 0.0, "killed": false, "mat": 0, "crit": false}
	if not NoiseMgr.is_server() or target == null or not is_instance_valid(target):
		return res
	# trafienie w głowę: punkt trafienia w górnej części sylwetki (tylko pociski i cięcia)
	var cm: float = info.get("crit_mult", 1.0)
	var t: String = info.get("type", "bullet")
	var nr := int(info.get("shot", 0))
	var aimed := t == "bullet" or t == "rail" or (t == "beam" and nr > 0)
	var head := aimed and (cm > 1.0 or nr > 0) and _in_head(target, info["pos"])        # dziennik liczy głowy także broniom bez mnożnika
	if head and cm > 1.0 and t != "beam":
		info["amount"] = float(info["amount"]) * cm
		info["crit"] = true
	if target.has_method("take_hit"):
		var r: Variant = target.call("take_hit", info)
		if r is Dictionary:
			res.merge(r, true)
	elif target.has_method("take_bullet_dir"):
		target.call("take_bullet_dir", info["pos"], info["amount"], info["dir"])
		res["hit"] = true
		res["dealt"] = info["amount"]
	elif target.has_method("take_bullet"):
		target.call("take_bullet", info["pos"], info["amount"])
		res["hit"] = true
		res["dealt"] = info["amount"]
	res["crit"] = bool(info.get("crit", false)) and bool(res["hit"])
	if float(info.get("pull", 0.0)) > 0.0 and bool(res["hit"]):
		_tether_fx(target, info)
	if bool(res["killed"]):
		# historia broni (GUNSMITH_PLAN §7.4): boss = 2, elita = 1 — nacięcie na kolbie broni strzelca
		res["rank"] = 2 if target.is_in_group("boss") else (1 if EnemyDefs.is_elite(String(target.get("kind")) if target.get("kind") != null else "") else 0)
	if bool(res["hit"]):
		var shooter := int(info.get("shooter", -1))
		var key := source_key(info)
		SessionLog.note_damage(shooter, key, float(res["dealt"]), bool(res["killed"]))
		if nr > 0 and target.is_in_group("enemies") and not target.is_in_group("props"):        # skrzynie i beczki też są w „enemies”
			SessionLog.note_shot_hit(nr, shooter, key, head or (aimed and bool(info.get("soft", false))), float(res["dealt"]), bool(res["killed"]))
	return res

static func _in_head(target: Node, at: Vector2) -> bool:
	return target.has_method("head_y") and at.y <= float(target.call("head_y")) \
		and (not target.has_method("head_at") or bool(target.call("head_at", at)))

## Klucz źródła obrażeń do dziennika sesji i statystyk elit: `src` (granat ręczny „frag”), inaczej klucz broni, inaczej „other”.
static func source_key(info: Dictionary) -> String:
	var src := String(info.get("src", ""))
	if src != "":
		return src
	var w := int(info.get("w", -1))
	return String(Weapons.base_def(w).key) if Weapons.is_valid(w) else "other"

## Linka SINEW-6: kreska od trafionego wroga do strzelca (u wszystkich peerów) przez chwilę.
static func _tether_fx(target: Node, info: Dictionary) -> void:
	var tree := target.get_tree()
	for p in tree.get_nodes_in_group("players"):
		if int(p.player_id) == int(info.get("shooter", -1)):
			Arsenal.broadcast_tether((p.global_position + Vector2(0, -9)), info["pos"])
			return

## Efekt trafienia u wszystkich peerów + hitmarker dla strzelca.
static func report(info: Dictionary, res: Dictionary) -> void:
	if not bool(res.get("hit", false)):
		return
	Arsenal.broadcast_hit(info["pos"], info["dir"], int(res.get("mat", 0)), bool(res.get("crit", false)), bool(info.get("heavy", false)))
	var kind := Arsenal.Confirm.HIT
	if bool(res.get("killed", false)):
		kind = Arsenal.Confirm.KILL
	elif bool(res.get("crit", false)):
		kind = Arsenal.Confirm.CRIT
	elif int(res.get("mat", 0)) in [Arsenal.Mat.ARMOR, Arsenal.Mat.SLATE]:
		kind = Arsenal.Confirm.ARMOR
	var live := int(res.get("mat", 0)) in [Arsenal.Mat.FLESH, Arsenal.Mat.ARMOR, Arsenal.Mat.SLATE, Arsenal.Mat.GOO, Arsenal.Mat.SOFT]        # wprawa tylko za żywe cele, nie za skrzynie i beczki
	Arsenal.confirm(int(info.get("shooter", 0)), kind, info["pos"], int(info.get("w", -1)) if live else -1, int(res.get("rank", 0)))

static func apply_and_report(target: Node, info: Dictionary) -> Dictionary:
	var res := apply(target, info)
	report(info, res)
	return res

# ---------------------------------------------------------------- promień (hitscan)

## Ślad promienia z przebiciem. Zwraca:
##   end    gdzie promień się kończy (ściana, limit przebić albo zasięg)
##   hits   [{collider, pos, normal, dist}] — cele w kolejności od lufy; z kompensacją opóźnienia także `seen` (jak w `info`)
##   wall   true, jeśli zatrzymała go ściana
##   wall_pos / wall_normal  punkt i normalna ściany (gdy wall)
##   barriers [{node, pos, rid}] — przegrody (breakable.gd) na drodze bez dziury: przebite (`wall_px`) i ta, która zatrzymała promień (ostatnia,
##            gdy `wall` i jej `pos` == `wall_pos`)
## `pierce` = ile dodatkowych celów przebija, `wall_px` = ile px ściany przebija (RAIL).
static func trace(space: PhysicsDirectSpaceState2D, from: Vector2, dir: Vector2, length: float,
		pierce: int, wall_px: float = 0.0, exclude: Array[RID] = [], rewind := -1.0) -> Dictionary:
	var out := {"end": from + dir * length, "hits": [], "wall": false, "wall_pos": Vector2.ZERO, "wall_normal": Vector2.ZERO, "barriers": []}
	var ex: Array[RID] = exclude.duplicate()
	var cur := from
	var left := length
	var targets_hit := 0
	var wall_budget := wall_px
	var guard := 0
	# kompensacja opóźnienia (szyna klienta): ciała wrogów z historią pomijamy, trafiamy ich pozycje sprzed `rewind`
	var comp := rewind >= 0.0
	var comp_rids: Array[RID] = []
	if comp:
		comp_rids = LagComp.rewound_rids()
	while left > 0.5 and guard < 64:
		guard += 1
		var q := PhysicsRayQueryParameters2D.create(cur, cur + dir * left, Layers.WORLD | Layers.SHOT_TARGET)
		q.collide_with_areas = true                               # strefy trafień wrogów (hurtbox.gd) — wyższe niż ciała ruchu
		if comp:
			var all_ex: Array[RID] = ex.duplicate()
			all_ex.append_array(comp_rids)
			q.exclude = Hurtbox.with_areas(all_ex)
		else:
			q.exclude = Hurtbox.with_areas(ex)
		var hit := Hurtbox.resolve(space.intersect_ray(q))
		if comp:
			var lim: Vector2 = cur + dir * left if hit.is_empty() else hit["position"]
			var eh := LagComp.enemy_hit(cur, lim, rewind, ex)
			if not eh.is_empty() and (hit.is_empty() or cur.distance_to(eh["pos"]) <= cur.distance_to(hit["position"])):
				hit = {"collider": eh["node"], "position": eh["pos"], "normal": -dir, "rid": (eh["node"] as CollisionObject2D).get_rid(), "seen": eh["seen"]}
		if hit.is_empty():
			break
		var collider: Object = hit["collider"]
		var p: Vector2 = hit["position"]
		var n: Vector2 = hit["normal"]
		if collider is Node and (collider as Node).is_in_group("shootables"):
			# klosz lampy misji: trafiony (wołający stosuje obrażenia), ale nie zatrzymuje promienia i nie liczy się do przebić
			(out["hits"] as Array).append({"collider": collider, "pos": p, "normal": n, "dist": (p - from).length()})
			ex.append(hit["rid"])
			left = length - (p - from).length()
			cur = p
			continue
		var is_target: bool = collider is Node and (collider as Node).is_in_group("enemies") and not (collider is TileMapLayer)
		if not is_target and Sight.through_hole(collider, p):
			ex.append(hit["rid"])                                 # dziura w przegrodzie (breakable.gd): promień leci dalej
			left = length - (p - from).length()
			cur = p
			continue
		if not is_target:
			var bw := Sight.barrier_of(collider)
			if bw != null:
				# przegroda na drodze (SHOOT_DESTRUCTION_PLAN.md S1): szyna ją rani (weapon_controller `_server_rail`), wiązka nie
				(out["barriers"] as Array).append({"node": bw, "pos": p, "rid": hit["rid"]})
			# ściana: przebij cienką warstwę, jeśli broń pozwala
			if wall_budget > 0.0:
				var depth := _wall_depth(space, p, dir, wall_budget)
				if depth > 0.0:
					wall_budget -= depth
					cur = p + dir * (depth + 0.5)
					left = length - (cur - from).length()
					ex = ex.duplicate()
					continue
			out["end"] = p
			out["wall"] = true
			out["wall_pos"] = p
			out["wall_normal"] = n
			return out
		var row := {"collider": collider, "pos": p, "normal": n, "dist": (p - from).length()}
		if hit.has("seen"):
			row["seen"] = hit["seen"]
		(out["hits"] as Array).append(row)
		ex.append(hit["rid"])
		targets_hit += 1
		if targets_hit > pierce:
			out["end"] = p
			return out
		# przesuń minimalnie za trafiony cel; wyłączenie RID i tak go pomija
		left = length - (p - from).length()
		cur = p
	return out

## Grubość ściany od punktu wejścia (px), jeśli mieści się w limicie; 0 = zbyt gruba.
static func _wall_depth(space: PhysicsDirectSpaceState2D, enter: Vector2, dir: Vector2, limit: float) -> float:
	var step := 2.0
	var d := step
	while d <= limit:
		var q := PhysicsRayQueryParameters2D.create(enter + dir * d, enter + dir * (d + step), Layers.WORLD)
		q.hit_from_inside = true
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return d
		d += step
	return 0.0

## Środek sylwetki celu (do stożków i wybuchów).
static func center_of(n: Node2D) -> Vector2:
	if n.has_method("body_center"):
		return n.call("body_center")
	return n.global_position + Vector2(0, -8)

## Czy między dwoma punktami nie ma ściany (ciosy i płomień nie sięgają przez mur).
static func clear_line(space: PhysicsDirectSpaceState2D, a: Vector2, b: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.create(a, b, Layers.WORLD)
	return space.intersect_ray(q).is_empty()

## Cele w stożku (cios, płomień): w zasięgu `reach`, w kącie ±half_deg od `dir`, w linii wzroku.
static func in_cone(tree: SceneTree, space: PhysicsDirectSpaceState2D, origin: Vector2, dir: Vector2,
		reach: float, half_deg: float) -> Array:
	var found: Array = []
	for e in tree.get_nodes_in_group("enemies"):
		var n := e as Node2D
		if n == null or not is_instance_valid(n) or not n.visible:
			continue
		var c := center_of(n)
		var v := c - origin
		var rad: float = n.call("hit_radius") if n.has_method("hit_radius") else 6.0
		var dist := v.length()
		if dist - rad > reach:
			continue
		if dist > 1.0 and absf(rad_to_deg(dir.angle_to(v))) > half_deg + rad_to_deg(atan2(rad, dist)):
			continue
		if not clear_line(space, origin, c):
			continue
		found.append(n)
	for b in tree.get_nodes_in_group("breakables"):
		var rc: Rect2 = b.call("hit_rect")
		var q := Vector2(clampf(origin.x, rc.position.x, rc.end.x), clampf(origin.y, rc.position.y, rc.end.y))
		var vq := q - origin
		if vq.length() > reach:
			continue
		if vq.length() > 1.0 and absf(rad_to_deg(dir.angle_to(vq))) > half_deg + 25.0:
			continue
		found.append(b)                       # ściana jest sama w sobie przeszkodą — linii wzroku nie sprawdzamy
	for wi in tree.get_nodes_in_group("windows"):
		if not wi.intact:
			continue
		var rw: Rect2 = wi.hit_rect()
		var qw := Vector2(clampf(origin.x, rw.position.x, rw.end.x), clampf(origin.y, rw.position.y, rw.end.y))
		var vw := qw - origin
		if vw.length() <= reach and (vw.length() <= 1.0 or absf(rad_to_deg(dir.angle_to(vw))) <= half_deg + 25.0):
			found.append(wi)                  # szyba okna: cios ją tłucze
	for sb in tree.get_nodes_in_group("supports"):
		if not sb.intact:
			continue
		var rsb: Rect2 = sb.hit_rect()
		var qs := Vector2(clampf(origin.x, rsb.position.x, rsb.end.x), clampf(origin.y, rsb.position.y, rsb.end.y))
		var vs := qs - origin
		if vs.length() <= reach and (vs.length() <= 1.0 or absf(rad_to_deg(dir.angle_to(vs))) <= half_deg + 25.0) and clear_line(space, origin, qs):
			found.append(sb)                  # stempel (D3): kilof go łamie, maczeta odbija się (`support_beam.gd`)
	for pb in tree.get_nodes_in_group("dig_props"):
		if not pb.intact:
			continue
		var rpb: Rect2 = pb.hit_rect()
		var qp := Vector2(clampf(origin.x, rpb.position.x, rpb.end.x), clampf(origin.y, rpb.position.y, rpb.end.y))
		var vp := qp - origin
		# stempel gracza (G4, dig_zone.gd `PropBody`): tylko przed bijącym, w samym łuku ciosu — kto stoi przy własnym stemplu (dopiero go
		# postawił) albo kopie obok, nie wybija go przypadkiem
		if vp.length() > 3.0 and vp.length() <= reach and absf(rad_to_deg(dir.angle_to(vp))) <= half_deg and clear_line(space, origin, qp):
			found.append(pb)
	return found

# ---------------------------------------------------------------- wybuch

## Wybuch obszarowy (serwer). Wrogowie i obiekty: obrażenia malejące do brzegu (BLAST_EDGE),
## drużyna: 1 HP w promieniu (GDD §6: „friendly fire 100%"; żadna broń palna nie rani kolegów,
## ale wybuch tak — filar 3). Hałas = N_GRENADE, więc granat jest też wabikiem.
## Ściana (warstwa świata) zasłania przed wybuchem wrogów i graczy — jak przed ciosem i płomieniem (`in_cone`);
## zamurowane przejścia (`breakables`) są same przeszkodą i obrywają bez sprawdzania linii.
## `shot` — numer strzału, z którego jest wybuch (granat z broni; granat ręczny, mina i ładunek: 0).
static func explode(tree: SceneTree, pos: Vector2, radius: float, damage: float, shooter: int, w: int,
		silent_for_noise := false, demolition := false, src := "", shot := 0) -> void:
	if not NoiseMgr.is_server():
		return
	if not silent_for_noise:
		NoiseMgr.add_noise(NoiseMgr.N_GRENADE, pos, "explosive")
	Arsenal.broadcast_explosion(pos, radius, not demolition)
	var d: RefCounted = Weapons.def(w)
	var space: PhysicsDirectSpaceState2D = null
	for e in tree.get_nodes_in_group("enemies"):
		var n := e as Node2D
		if n == null or not is_instance_valid(n):
			continue
		var c := center_of(n)
		var dist := c.distance_to(pos)
		if dist > radius:
			continue
		if space == null:
			space = n.get_world_2d().direct_space_state
		if not blast_reaches(space, pos, n):
			continue
		var f := lerpf(1.0, BLAST_EDGE, dist / radius)
		var away := (c - pos)
		away = away.normalized() if away.length() > 0.5 else Vector2.UP
		var info := make_info(w, damage * f, c, away, shooter, "blast")
		if src != "":
			info["src"] = src                                     # źródło w dzienniku: granat ręczny pożycza odrzut WRATH-4, nie jego statystyki
		info["shot"] = shot
		info["knock"] = d.knock * f
		info["stun"] = d.stun * f
		info["heavy"] = true
		var res := apply(n, info)
		if bool(res["hit"]) and bool(res["killed"]):
			Arsenal.confirm(shooter, Arsenal.Confirm.KILL, c)
		elif bool(res["hit"]):
			Arsenal.confirm(shooter, Arsenal.Confirm.HIT, c)
	for b in tree.get_nodes_in_group("breakables"):
		var rc: Rect2 = b.call("hit_rect")
		var q := Vector2(clampf(pos.x, rc.position.x, rc.end.x), clampf(pos.y, rc.position.y, rc.end.y))
		if q.distance_to(pos) <= radius:
			var binfo := make_info(w, damage, q, (q - pos).normalized() if q.distance_to(pos) > 0.5 else Vector2.UP, shooter, "blast")
			binfo["demolition"] = demolition                 # ładunek burzący: drzwi zbrojone od jednego (breakable.gd `charge_blasts`)
			apply(b, binfo)
	for wi in tree.get_nodes_in_group("windows"):
		var rw: Rect2 = wi.hit_rect()
		var qw := Vector2(clampf(pos.x, rw.position.x, rw.end.x), clampf(pos.y, rw.position.y, rw.end.y))
		if wi.intact and qw.distance_to(pos) <= radius:
			apply(wi, make_info(w, damage, qw, (qw - pos).normalized() if qw.distance_to(pos) > 0.5 else Vector2.RIGHT, shooter, "blast"))   # okno: wybuch tłucze szybę
	for sb in tree.get_nodes_in_group("supports"):
		if not sb.intact:
			continue
		var rsb: Rect2 = sb.hit_rect()
		var qs := Vector2(clampf(pos.x, rsb.position.x, rsb.end.x), clampf(pos.y, rsb.position.y, rsb.end.y))
		if qs.distance_to(pos) > (radius if demolition else minf(radius, SUPPORT_BLAST_R)):
			continue
		if space == null:
			space = (sb as Node2D).get_world_2d().direct_space_state
		if clear_line(space, pos, qs):                            # stempel (D3): ściana zasłania go przed wybuchem
			apply(sb, make_info(w, damage, qs, (qs - pos).normalized() if qs.distance_to(pos) > 0.5 else Vector2.UP, shooter, "blast"))
	for dz in tree.get_nodes_in_group("dig_zones"):
		dz.blast_dig(pos, radius)                                 # strefa wydobycia (D5): okrągła wyrwa, każdy materiał
	for ml in tree.get_nodes_in_group("mission_lamps"):
		if ml.lit and (ml.bulb_pos() as Vector2).distance_to(pos) <= radius:
			apply(ml, make_info(w, damage, ml.bulb_pos(), Vector2.UP, shooter, "blast"))   # lampa misji: wybuch ją tłucze (lamp.gd)
	for p in tree.get_nodes_in_group("players"):
		if p.dead:
			continue
		var hp: Vector2 = p.hurt_point(pos)
		if hp.distance_to(pos) <= radius * 0.9 and clear_line((p as Node2D).get_world_2d().direct_space_state, pos, hp):
			p.deliver_hit(1, pos, "blast", false, "", HitDir.from_point(p, pos))

## Czy wybuch w `pos` sięga wroga `n`: ściana nie może stać między wybuchem a środkiem sylwetki albo jej górą
## (wróg za niską przeszkodą, wystający głową, nadal obrywa).
static func blast_reaches(space: PhysicsDirectSpaceState2D, pos: Vector2, n: Node2D) -> bool:
	var c := center_of(n)
	if clear_line(space, pos, c):
		return true
	var top := Vector2(c.x, c.y - (n.global_position.y - c.y) * 0.8)
	if n.has_method("_hurt_h"):
		top.y = n.global_position.y - float(n.call("_hurt_h")) * 0.9          # strefa trafień (wysokość modelu), tuż pod czubkiem głowy
	return top.y < c.y - 0.5 and clear_line(space, pos, top)

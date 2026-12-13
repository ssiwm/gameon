extends RefCounted
## Styk gracza z twardym ciałem wroga (1.7.853, Łupacz). Wrogowie i gracze nie mają ze sobą kolizji fizycznej: warstwy 4 i 2 nie widzą się,
## więc ciała mogły stać w tym samym miejscu. Pancerny wróg jest jednak bryłą i obie strony liczą ten sam styk z pozycji, które już mają:
## wróg na serwerze zatrzymuje się przed graczem (`enemy_mole.gd before_slide`), gracz u siebie zatrzymuje się na pancerzu
## (`player.gd _clash`). Bez nowych pakietów i bez sztywnej kolizji, która w ciasnym wykopie klinowałaby gracza między wrogiem a skałą.

const TOP := -0.7                         ## kierunek do gracza: y poniżej = stoi na grzbiecie, nie obok
const PLAYER := Vector2(10.0, 22.0)        ## px: prostokąt ciała gracza (player.tscn), stopy na środku dolnej krawędzi

static func player_rect(feet: Vector2) -> Rect2:
	return Rect2(feet - Vector2(PLAYER.x * 0.5, PLAYER.y), PLAYER)

## Bryła wroga to kapsuła: oś `a`–`b` i promień `r` [px świata]; gracz to prostokąt `rect`. Zwraca [odstęp px, kierunek od wroga do gracza]:
## odstęp < 0 — zachodzą na siebie, a kierunek jest tym, w którym najbliżej do rozdzielenia (w bok albo w górę, nigdy w dół — tam jest podłoga).
static func contact(a: Vector2, b: Vector2, r: float, rect: Rect2) -> Array:
	var lo := rect.position
	var hi := rect.end
	if not _crosses(a, b, rect):
		var best := INF
		var dir := Vector2.RIGHT
		for p in [a, b]:
			var q := Vector2(clampf(p.x, lo.x, hi.x), clampf(p.y, lo.y, hi.y))
			if p.distance_to(q) < best:
				best = p.distance_to(q)
				dir = (q - p) / maxf(best, 0.0001)
		for c in [lo, hi, Vector2(lo.x, hi.y), Vector2(hi.x, lo.y)]:
			var s := Geometry2D.get_closest_point_to_segment(c, a, b)
			if s.distance_to(c) < best:
				best = s.distance_to(c)
				dir = (c - s) / maxf(best, 0.0001)
		return [best - r, dir]
	var right := maxf(a.x, b.x) + r - lo.x
	var left := hi.x - (minf(a.x, b.x) - r)
	var up := hi.y - (minf(a.y, b.y) - r)
	# w górę tylko, gdy stopy są nad osią bryły (spada na grzbiet); kto stoi obok na tej samej podłodze, rozdziela się w bok
	if up < right and up < left and hi.y < Geometry2D.get_closest_point_to_segment(Vector2(rect.get_center().x, hi.y), a, b).y:
		return [-up, Vector2.UP]
	return [-right, Vector2.RIGHT] if right <= left else [-left, Vector2.LEFT]

static func _crosses(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	if rect.has_point(a) or rect.has_point(b):
		return true
	var c := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(a, b, c[i], c[(i + 1) % 4]) != null:
			return true
	return false

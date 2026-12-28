extends RefCounted
## Skąd przyszło trafienie gracza, w dwóch bajtach (znak w HUD: hit_marks.gd). Liczy je serwer w chwili ciosu (`Player.deliver_hit`,
## `deliver_chip`), bo tylko on zna wtedy oba położenia; klient dostaje gotowy kierunek razem z trafieniem i nie pyta potem o wroga, który
## zdążył odskoczyć. Młodszy bajt to kąt w płaszczyźnie gry (1–255, co ok. 1,4°; 0 — trafienie bez kierunku), starszy — odległość źródła
## co DIST_PX. Z odległości klient poznaje, że źródło jest poza jego kadrem (każdy ma własne zbliżenie kamery).

const AUTO := -1                          ## kierunek liczy `deliver_hit` z `from_pos` (wróg: stopy do stóp)
const NONE := 0                           ## trafienie bez kierunku: znaku nie ma
const CENTER := Vector2(0.0, -11.0)       ## środek sylwetki gracza nad jego stopami (px)
const DIST_PX := 8.0
const DIST_MAX := 127                     ## razem z kątem mieści się w dodatnim int16, czyli w dwóch bajtach RPC
const STEPS := 255
const MIN_PX := 2.0                       ## bliżej źródło jest „w tym samym miejscu” — kąt byłby przypadkowy
const UNDER_PX := 16.0                    ## cios spod podłogi albo spod wody: źródło tyle px pod powierzchnią, na której stoi gracz
const TOUCH_PX := 5.0                     ## wybuch albo ogień tak blisko sylwetki jest pod nogami, a nie z boku

static func pack(d: Vector2) -> int:
	if d.length() < MIN_PX:
		return NONE
	return 1 + posmod(roundi(d.angle() / TAU * STEPS), STEPS) + (mini(roundi(d.length() / DIST_PX), DIST_MAX) << 8)

## Wróg i wszystko, co stoi na ziemi: stopy do stóp. Od środka sylwetki kąt wychodziłby skośny nawet na płaskiej podłodze.
static func from_feet(p: Node2D, feet: Vector2) -> int:
	return pack(feet - p.global_position)

## Cios spod podłogi, spod ziemi albo spod wody w miejscu `at` na jej powierzchni. Taki napastnik podchodzi dokładnie pod gracza, więc od stóp do stóp
## znaku by nie było, a krok w bok pokazywałby pusty bok zamiast dołu.
static func from_under(p: Node2D, at: Vector2) -> int:
	return from_feet(p, at + Vector2(0.0, UNDER_PX))

## Punkt w przestrzeni (środek wybuchu, miejsce rzutu albo strzału) względem środka sylwetki.
static func from_point(p: Node2D, at: Vector2) -> int:
	if (p.call("hurt_point", at) as Vector2).distance_to(at) < TOUCH_PX:
		return NONE
	return pack(at - p.global_position - CENTER)

static func angle(code: int) -> float:
	return float((code & 0xff) - 1) / float(STEPS) * TAU

static func dist(code: int) -> float:
	return float(code >> 8) * DIST_PX

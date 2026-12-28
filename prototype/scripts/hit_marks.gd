extends CanvasLayer
## Znak kierunku trafienia: łuk z ostrzem wokół widocznej postaci lokalnego gracza, po stronie, z której przyszedł cios, pocisk albo wybuch.
## Element interfejsu nad obrazem horroru, pod paskami nad postaciami, znacznikiem [E] i HUD-em, więc żadnego z nich nie zasłania; przy
## celowniku blednie. Pojawia się tylko przy trafieniu — bez znaku węzeł nie liczy i nie rysuje niczego.
##
## Kąt i odległość źródła przychodzą z serwera razem z trafieniem (hit_dir.gd) i już się nie zmieniają: znak mówi, skąd przyszedł cios, a nie
## gdzie jest wróg. Siła (szerokość, grubość, krycie) i czas zależą od tego, jaką część życia zabrał cios.
## Kształt wystarcza bez koloru: czerwień w ciemnym obrysie z jasną krawędzią czyta się na ciemnym i na jasnym tle, ostrze pokazuje na zewnątrz.
## Źródło poza kadrem ma za ostrzem dwa groty. Znak zostaje przy postaci, bo tam gracz patrzy, a na krawędzi ekranu trafiałby na miernik
## hałasu, życie i broń albo na strzałkę porwanego (taken_arrow.gd).

const UiTheme := preload("res://scripts/ui_theme.gd")
const HitDir := preload("res://scripts/hit_dir.gd")
const Interact := preload("res://scripts/interact.gd")
const ResultScreen := preload("res://scripts/result_screen.gd")

const MAX := 4                            ## znaków naraz; piąty kierunek zajmuje miejsce tego, który i tak zaraz zgaśnie
const MERGE := PI / 6.0                   ## trafienie bliżej istniejącego znaku odświeża go, zamiast dokładać drugi
const LIFE := Vector2(1.2, 1.5)           ## s: czas znaku po lekkim trafieniu i po takim, które zabrało całe życie
const FADE_S := 0.5                       ## s gaśnięcia na końcu tego czasu: najpierw prawie nic, potem szybko (`_fade`)
const APPEAR_S := 0.08
const RING_PX := 30.0                     ## promień w px świata: poza sylwetką, imieniem i kreskami życia nad głową
const RING_MIN_PX := 12.0                 ## najmniejszy, gdy postać stoi przy samej krawędzi kadru
const HALF := Vector2(0.23, 0.38)         ## rad: połowa łuku (lekkie trafienie, całe życie)
const THICK := Vector2(3.5, 6.5)          ## grubość łuku w środku [jednostki okna przy HUD-zie NORMAL]
const TOOTH := 5.0                        ## wysokość ostrza na środku łuku …
const TOOTH_T := 0.28                     ## … i część połowy łuku, na której wyrasta
const CHEV := 4.5                         ## grot źródła poza kadrem: połowa szerokości, odstęp 1,3 × tyle
const EDGE := 4.0                         ## odstęp znaku od krawędzi ekranu
const SEGS := 20                          ## odcinków łuku
const CROSS_PX := Vector2(6.0, 14.0)      ## px świata od celownika: bliżej znak ma tylko CROSS_A krycia, dalej pełne
const CROSS_A := 0.3
const OUTLINE := Color(0.0, 0.0, 0.0, 0.8)

## Żywe znaki: `ang` — kąt ku źródłu (rad), `part` — zabrana część życia 0..1, `far` — źródło poza kadrem, `age` / `life` (s), `a` — krycie 0..1,
## `pop` — wejście nowego znaku 0..1 (odświeżony już się nie rusza).
var marks: Array[Dictionary] = []
var _face := Control.new()

func _init() -> void:
	name = "HitMarks"
	layer = 1
	add_to_group("hit_marks")
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.draw.connect(_draw_marks)
	add_child(_face)

func _ready() -> void:
	clear()

## Trafienie lokalnego gracza (player.gd `_mark_hit`): `code` z hit_dir.gd, `part` — jaką część życia zabrało.
func add(code: int, part: float) -> void:
	if not Settings.hit_marks or Settings.dev_nohud:
		return
	var ang := HitDir.angle(code)
	var life := lerpf(LIFE.x, LIFE.y, part)
	var m := _same(ang)
	if m.is_empty():
		if marks.size() >= MAX:
			marks.erase(marks.reduce(func(a: Dictionary, b: Dictionary) -> Dictionary: return a if _left(a) <= _left(b) else b))
		m = {"a": 0.0, "pop": 0.0}
		marks.append(m)
	else:
		# seria z jednego miejsca (ogień gniazda parzy co sekundę): znak dotrwa pełnym kryciem do następnego trafienia, zamiast mrugać.
		# Przed pierwszym odświeżeniem trzyma go LIFE.x i krzywa gaśnięcia: po sekundzie ma jeszcze ponad 80% krycia.
		life = clampf(float(m["age"]) + FADE_S, life, LIFE.y)
		part = maxf(part, float(m["part"]) * float(m["a"]))
	m["ang"] = ang
	m["part"] = part
	m["far"] = _off_screen(ang, HitDir.dist(code))
	m["age"] = 0.0
	m["life"] = life
	_face.show()
	set_process(true)

## Odrodzenie i restart misji (player.gd `_respawn`), a także koniec ostatniego znaku.
func clear() -> void:
	marks.clear()
	_face.hide()
	set_process(false)

func _process(delta: float) -> void:
	for i in range(marks.size() - 1, -1, -1):
		var m := marks[i]
		m["age"] = float(m["age"]) + delta
		if _left(m) <= 0.0:
			marks.remove_at(i)
			continue
		m["a"] = minf(_fade(m), float(m["a"]) + delta / APPEAR_S)
		m["pop"] = minf(1.0, float(m["pop"]) + delta / APPEAR_S)
	if marks.is_empty() or not Settings.hit_marks:
		clear()
		return
	_face.queue_redraw()

static func _left(m: Dictionary) -> float:
	return float(m["life"]) - float(m["age"])

static func _fade(m: Dictionary) -> float:
	return 1.0 - pow(1.0 - clampf(_left(m) / FADE_S, 0.0, 1.0), 3.0)

## Najbliższy znak w MERGE od kąta `ang` albo {}.
func _same(ang: float) -> Dictionary:
	var best := {}
	var best_d := MERGE
	for m in marks:
		var d := absf(angle_difference(float(m["ang"]), ang))
		if d <= best_d:
			best_d = d
			best = m
	return best

# ---------------------------------------------------------------- położenie na ekranie

## Środek widocznej sylwetki na ekranie [jednostki okna]: obraz ma przesunięcie, wyprzedzenie i wstrząsy kamery, więc to nie jest środek ekranu.
func center(me: Node2D) -> Vector2:
	return get_viewport().get_canvas_transform() * ((me.call("view_pos") as Vector2) + HitDir.CENTER)

func _zoom() -> float:
	return get_viewport().get_canvas_transform().x.length()

func _off_screen(ang: float, dist_px: float) -> bool:
	var me := Interact.local_player(get_tree())
	return me != null and not get_viewport().get_visible_rect().has_point(center(me) + Vector2.from_angle(ang) * dist_px * _zoom())

## Miary znaku [jednostki okna]: `r` — wewnętrzny promień, `half` — połowa łuku (rad), `th` — grubość, `u` — skala z „HUD size”. Przy krawędzi
## kadru promień maleje, żeby ostrze i groty zostały na ekranie.
func shape(m: Dictionary, c: Vector2) -> Dictionary:
	var u := Settings.ui_rel()
	var part := float(m["part"])
	var th := lerpf(THICK.x, THICK.y, part) * u
	var out := th + TOOTH * u + (CHEV * 3.2 * u if bool(m["far"]) else 0.0) + EDGE
	var dir := Vector2.from_angle(float(m["ang"]))
	var room := INF
	var view := get_viewport().get_visible_rect()
	for axis in 2:
		if absf(dir[axis]) > 0.001:
			room = minf(room, ((view.end[axis] if dir[axis] > 0.0 else view.position[axis]) - c[axis]) / dir[axis])
	var z := _zoom()
	return {"r": clampf(room - out, RING_MIN_PX * z, RING_PX * z), "half": lerpf(HALF.x, HALF.y, part), "th": th, "u": u}

## Czubek ostrza na ekranie.
func tip(m: Dictionary, c: Vector2) -> Vector2:
	var s := shape(m, c)
	return c + Vector2.from_angle(float(m["ang"])) * (float(s["r"]) + float(s["th"]) + TOOTH * float(s["u"]))

# ---------------------------------------------------------------- rysunek

func _draw_marks() -> void:
	var me := Interact.local_player(get_tree())
	if me == null or ResultScreen.showing():
		return
	var fade := 1.0
	var v3 := get_parent().get_node_or_null("View3D")
	if v3 != null:
		fade = float(v3.get("label_fade"))                  # widok z oczu (oględziny, strzelnica): gaśnie razem z paskami nad postaciami
	if fade <= 0.0:
		return
	var c := center(me)
	var cross := Vector2.INF                                 # leżący nie ma celownika
	if me.view != null and not me.dead:
		cross = get_viewport().get_canvas_transform() * (me.view.cross_world() as Vector2) - c
	# rysunek w pikselach ekranu (jak interact_mark.gd): wygładzanie krawędzi ma wtedy zawsze ok. 1 px
	var px := maxf(0.5, get_viewport().get_stretch_transform().get_scale().x)
	_face.draw_set_transform(c, 0.0, Vector2.ONE / px)
	for m in marks:
		_draw_mark(m, shape(m, c), cross, px, float(m["a"]) * fade * lerpf(0.8, 1.0, float(m["part"])))
	_face.draw_set_transform(Vector2.ZERO)

func _draw_mark(m: Dictionary, s: Dictionary, cross: Vector2, px: float, a: float) -> void:
	var ang := float(m["ang"])
	var r := float(s["r"])
	var th := float(s["th"])
	var u := float(s["u"])
	if not Settings.reduce_fx:
		r *= lerpf(0.86, 1.0, float(m["pop"]))                               # nowy znak wyskakuje od postaci
	var rim := PackedVector2Array()                                          # obrys: łuk zewnętrzny z ostrzem, potem wewnętrzny z powrotem
	var inner := PackedVector2Array()
	for i in SEGS + 1:
		var t := float(i) / float(SEGS) * 2.0 - 1.0
		var e := Vector2.from_angle(ang + t * float(s["half"]))
		rim.append(e * (r + th * (1.0 - t * t) + TOOTH * u * maxf(0.0, 1.0 - absf(t) / TOOTH_T)))
		inner.append(e * r)
	for i in range(SEGS - 1, 0, -1):
		rim.append(inner[i])                                                 # bez końców łuku: tam oba brzegi schodzą się w punkt
	_face.draw_polygon(_px(rim, px), _tint(rim, UiTheme.DANGER, a, cross))
	rim.append(rim[0])
	_face.draw_polyline_colors(_px(rim, px), _tint(rim, OUTLINE, a, cross), 1.5 * u * px, true)
	_face.draw_polyline_colors(_px(inner, px), _tint(inner, UiTheme.WARM, a, cross), 0.9 * u * px, true)
	if not bool(m["far"]):
		return
	var dir := Vector2.from_angle(ang)
	var side := dir.orthogonal() * CHEV * u
	for i in 2:
		var at := dir * (r + th + (TOOTH + CHEV * (1.6 + 1.3 * float(i))) * u)
		var chev := PackedVector2Array([at + side - dir * CHEV * 0.8 * u, at, at - side - dir * CHEV * 0.8 * u])
		_face.draw_polyline_colors(_px(chev, px), _tint(chev, OUTLINE, a, cross), 4.0 * u * px, true)
		_face.draw_polyline_colors(_px(chev, px), _tint(chev, UiTheme.DANGER.lerp(UiTheme.WARM, 0.25), a, cross), 2.2 * u * px, true)

static func _px(pts: PackedVector2Array, px: float) -> PackedVector2Array:
	return Transform2D(0.0, Vector2(px, px), 0.0, Vector2.ZERO) * pts

## Kolor każdego punktu: przy celowniku (`cross`, względem środka znaku) znak blednie, żeby nie zasłaniał, gdzie poleci kula.
func _tint(pts: PackedVector2Array, col: Color, a: float, cross: Vector2) -> PackedColorArray:
	var z := _zoom()
	var out := PackedColorArray()
	for p in pts:
		out.append(Color(col, col.a * a * lerpf(CROSS_A, 1.0, smoothstep(CROSS_PX.x * z, CROSS_PX.y * z, p.distance_to(cross)))))
	return out

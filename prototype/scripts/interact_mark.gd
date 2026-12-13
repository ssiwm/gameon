extends Control
## Znacznik celu interakcji [E] (INTERACT_KEY_PLAN.md): litera klawisza w ciemnym krążku nad obiektem, który wybrał arbiter (interact.gd),
## i cienki okrągły pasek postępu. Ten sam język co pasek akcji HUD: pole, litera i krój klawisza z `UiTheme.keycaps`, kolor postępu
## z paska pod napisem. Bez podpisu — nazwa akcji i koszt zostają w pasku akcji.
##
## Rysuje go warstwa ekranu (ta sama co paski życia i plakietki, world_bars.gd): nad obrazem 3D i postaciami, pod HUD-em, w rozdzielczości
## okna. Postać ani pierwszy plan nie zasłaniają go, nie łapie poświaty, mgły ani skalowania obrazu.
##
## Stany:
## - możliwa — krążek z literą; przy czynności na przytrzymanie dookoła cichy tor paska (widać, że trzeba trzymać);
## - cel ulepszeń — bursztynowa obwódka (UPGRADES_CLARITY_PLAN.md E4);
## - przytrzymanie — pasek rośnie od góry zgodnie z zegarem: zielony, gdy trzymam ja, bursztynowy, gdy pracuje kolega, szary, gdy postęp
##   się cofa (klucz oferty `prog_state`, work_state.gd); pompowanie drezyny — pełny zielony okrąg i krążek lekko wciśnięty;
## - koniec przytrzymania — pełny pasek rozchodzi się i gaśnie (DONE_S); naciśnięcie — krążek na chwilę maleje;
## - niemożliwa — przygaszony; naciśnięcie daje czerwoną obwódkę i literę (DENY_S).
## „Reduce effects”: bez ruchu (wskakiwania, zmniejszania, rozchodzenia), zostają same kolory.
##
## Przy broni z przypisanymi oględzinami stoi para [E] + [H]; na padzie Classic (oględziny przytrzymaniem) jeden [B] z paskiem 0,4 s.
## Dłuższa nazwa klawisza (ESC, BACKSPACE, CIRCLE) rozciąga krążek w pigułkę, a pasek biegnie po jej obrysie — litera nie maleje.
## Do 1.7.846 znacznikiem był model klawisza 3D owijany drutem kolczastym (historia w INTERACT_KEY_PLAN.md).

const UiTheme := preload("res://scripts/ui_theme.gd")
const Actions := preload("res://scripts/actions.gd")
const Level3D := preload("res://scripts/level3d.gd")
const Interact := preload("res://scripts/interact.gd")
const WorkState := preload("res://scripts/work_state.gd")

const DISC := Color(UiTheme.KEYCAP_BG)        ## pole i litera klawisza jak w pasku akcji (UiTheme.keycaps)
const LETTER := Color(UiTheme.KEYCAP_FG)
const DISC_A := 0.86
const TRACK_A := 0.30                         ## krycie toru paska
const DWELL_S := 0.15                         ## s przy tym samym celu, zanim znacznik się pokaże
const FADE_S := 0.15
const APPEAR_S := 0.14
const PRESS_S := 0.16
const DENY_S := 0.32
const DONE_S := 0.28
const KEY_PX := 4.4                           ## średnica krążka w px świata (gracz ma ok. 22 px)
const KEY_MIN := 9.0                          ## najmniejsza średnica w jednostkach okna (18 px przy 720p) — kamera WIDE
const FONT_K := 0.74                          ## rozmiar pisma jednej litery względem średnicy
const NAME_K := 0.64                          ## … i dłuższej nazwy klawisza
const CAP_K := 0.349                          ## połowa wysokości wersalika IBM Plex Sans (0,698 em) — środek litery na środku krążka
const RING_GAP := 0.16                        ## odstęp paska od krążka, w średnicach
const RING_W := 0.11                          ## grubość paska, w średnicach
## Kolor paska wg tego, kto posuwa czynność (work_state.gd)
const RING_COL := {WorkState.HOLD: UiTheme.OK, WorkState.ALLY: UiTheme.ACCENT, WorkState.DECAY: UiTheme.MUTED, WorkState.STEADY: UiTheme.OK}
const STEADY_S := 0.12                        ## s, w których krążek „wciska się” przy pompowaniu
const STEADY_K := 0.08                        ## o tyle mniejszy krążek przy pompowaniu
const ARC_N := 14                             ## odcinków na ćwierć okręgu
const PAIR_GAP_PX := 1.6                      ## odstęp krążków pary [E] + [H] w px świata
const TOP_GAP_PX := 0.8                       ## odstęp spodu krążka od wierzchu obiektu
const SURFACE_PX := 11.0                      ## najwyższy „wierzch” obiektu nad podłogą (ok. 0,9 m — blat ławy)
## Przytrzymanie [B] na padzie Classic (`look`, 0..1 z Actions.INSPECT_HOLD_S): pasek dopiero od tej części czasu (0,1 z 0,4 s), żeby
## szybkie stuknięcie (wzięcie broni) nie migało paskiem.
const LOOK_RING_FROM := 0.25

## Jeden klawisz znacznika. [E] / [B] i [H] to dwa egzemplarze.
class MarkKey:
	var action := "interact"                   ## akcja z actions.gd — litera klawisza
	var text := ""
	var shown := false
	var dx := 0.0                              ## przesunięcie w parze [średnice]
	var prog := -1.0                           ## postęp paska 0..1; < 0 — bez paska
	var track := false                         ## czynność na przytrzymanie: cichy tor paska (nie przy [B] na padzie Classic — tam stuknięcie bierze broń)
	var press := 0.0                           ## s wciśnięcia
	var deny := 0.0                            ## s odmowy
	var steady := 0.0                          ## 0..1 wciśnięcie trwałe (pompowanie drezyny)
	var state := "ok"                          ## ok / muted / goal / hold / ally / decay / steady

var target: Node = null                       ## obiekt, przy którym stoi znacznik (test, view3d)
var alpha := 0.0                              ## bieżąca widoczność 0..1
var state := "hidden"                         ## hidden / done / stan `MarkKey.state` — stan klawisza [E] dla testu i zrzutów
var pair := false                             ## widać parę [E] + [H]
var keys: Array = [MarkKey.new(), MarkKey.new()]
var at_px := Vector2.ZERO                     ## środek klawisza albo pary w px świata
var done := -1.0                              ## s od końca przytrzymania (< 0 — bez potwierdzenia)
var _done_px := Vector2.ZERO
var _done_text := ""
var _calm := false
var _dwell := 0.0
var _shown_t := 0.0                           ## s od pojawienia się (wskakiwanie)
var _gesture := -1
var _font: Font

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_font = load(UiTheme.FONT_BODY_BOLD)

## Rzut brył `boxes` (AABB w metrach świata 3D) z oka kamery `eye` na płaszczyznę gry (z = 0) — prostokąt w pikselach świata 2D, który
## na ekranie dokładnie obejmuje bryły (perspektywa: model w głębi wychodzi mniejszy, przed płaszczyzną — większy). Pusty bez brył albo
## gdy całe leżą za okiem.
static func project_box(boxes: Array, eye: Vector3) -> Rect2:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for b in boxes:
		var bb: AABB = b
		for i in 8:
			var p := bb.get_endpoint(i)
			if p.z >= eye.z - 0.01:
				continue
			var q := eye + (p - eye) * (eye.z / (eye.z - p.z))
			var px := Vector2(q.x, -q.y) / Level3D.PX
			lo = lo.min(px)
			hi = hi.max(px)
	return Rect2(lo, hi - lo) if lo.x <= hi.x else Rect2()

## Punkt klawisza (albo środka pary) w pikselach świata: `anchor` oferty albo oś `fit` na wierzchu strefy `zone` (INTERACT_KEY_PLAN.md
## „Położenie”). Statyczne — sprawdza test_interact.gd.
static func anchor_px(offer: Dictionary, fit: Rect2) -> Vector2:
	var zone: Rect2 = offer.get("box", fit)
	var axis: Rect2 = fit if fit.size != Vector2.ZERO else zone
	var surface := zone.end.y - minf(zone.size.y, SURFACE_PX)
	return offer.get("anchor", Vector2(axis.get_center().x, surface - KEY_PX * 0.5 - TOP_GAP_PX))

## Postęp paska przy przytrzymaniu [B] na padzie Classic: `look` (0..1 z Actions.INSPECT_HOLD_S, < 0 — nie trzymane) → 0..1 od
## LOOK_RING_FROM; przed progiem −1 (krótkie stuknięcie bez paska).
static func look_ring(look: float) -> float:
	return -1.0 if look < LOOK_RING_FROM else clampf((look - LOOK_RING_FROM) / (1.0 - LOOK_RING_FROM), 0.0, 1.0)

## Co klatkę: `node` — cel (null — brak), `offer` — jego oferta (interact.gd; broń: `alt` — akcja drugiego klawisza, `alt_hold` —
## oględziny przytrzymaniem [B]), `show` — czy znacznik może być widoczny, `calm` — bez ruchu („Reduce effects”), `fit` — rzut
## modeli celu (`project_box`), `pressed` — w tej klatce wciśnięto [E] / [B], `pressed_alt` — [H], `look` — przytrzymanie [B] na padzie
## Classic (weapon_controller.pad_look_progress).
func tick(delta: float, node: Node, offer: Dictionary, show: bool, calm: bool, fit := Rect2(), pressed := false, pressed_alt := false, look := -1.0, completed := -1, tapped := false) -> void:
	_calm = calm
	var box: Rect2 = (fit if fit.size != Vector2.ZERO else offer.get("box", Rect2())) if node != null else Rect2()
	var want := show and node != null and box.size != Vector2.ZERO
	var alt := String(offer.get("alt", "")) if node != null else ""
	var alt_hold := bool(offer.get("alt_hold", false)) if node != null else false
	var muted := bool(offer.get("muted", false))
	# [E] / [B]: postęp z oferty (przytrzymanie) albo z przytrzymania [B] na padzie; puszczenie [B] przed czasem = naciśnięcie
	var prog := float(offer.get("prog", -1.0)) if node != null else -1.0
	var press_e := pressed and int(offer.get("kind", 0)) == Interact.Kind.PRESS and not alt_hold
	var deny_e := pressed and muted and not alt_hold
	var who := String(offer.get("prog_state", WorkState.HOLD))      # bez klucza: postęp podaje ten, kto trzyma (ratowanie)
	if alt_hold:
		prog = look_ring(look)
		press_e = tapped
		deny_e = tapped and muted
	var e := keys[0] as MarkKey
	var h := keys[1] as MarkKey
	# Potwierdzenie dotyczy poprzednio wyświetlonej czynności, zanim zmieni się położenie klawisza.
	if completed >= 0 and completed == _gesture and visible and e.shown:
		done = 0.0
		_done_px = at_px
		_done_text = e.text
	_gesture = int(offer.get("gesture", -1))
	if node != target:
		target = node
		_dwell = 0.0
		alpha = 0.0                               # nowy cel: bez przesuwania starego klawisza — pojawia się od nowa
		_shown_t = 0.0
	if want:
		_dwell += delta
		if _dwell >= DWELL_S:
			alpha = move_toward(alpha, 1.0, delta / FADE_S)
			_shown_t += delta
	else:
		alpha = move_toward(alpha, 0.0, delta / FADE_S)
	if done >= 0.0:
		done += delta
		if done >= DONE_S:
			done = -1.0
	e.shown = alpha > 0.001 and box.size != Vector2.ZERO
	visible = e.shown or done >= 0.0
	if visible:
		queue_redraw()
	if not e.shown:
		h.shown = false
		state = "done" if done >= 0.0 else "hidden"
		return
	at_px = anchor_px(offer, fit)
	pair = alt != ""
	h.shown = pair
	h.action = alt if pair else "inspect_weapon"
	_tick_key(e, delta, muted, prog, who, int(offer.get("kind", 0)) == Interact.Kind.HOLD, press_e, deny_e, bool(offer.get("goal", false)))
	if pair:
		# [H]: oględziny są dozwolone także przy broni zablokowanej — klawisz zostaje aktywny
		_tick_key(h, delta, false, -1.0, WorkState.IDLE, false, pressed_alt, false, false)
	state = e.state

## Stan jednego klawisza: `muted` — oferta niemożliwa, `prog` — pasek 0..1 (< 0 — bez przytrzymania), `who` — kto go posuwa
## (work_state.gd; IDLE — postęp stoi, bez paska), `track` — czynność na przytrzymanie, `press` — wciśnięcie w tej klatce, `deny` — naciśnięcie przy niemożliwej.
func _tick_key(k: MarkKey, delta: float, muted: bool, prog: float, who: String, track: bool, press: bool, deny: bool, goal: bool) -> void:
	var holding := prog > 0.0 and who != WorkState.IDLE      # zwłoki i sejf podają 0, zanim ktoś zacznie trzymać
	if deny:
		k.deny = DENY_S
	elif press and not muted:
		k.press = PRESS_S
	k.deny = maxf(0.0, k.deny - delta)
	k.press = maxf(0.0, k.press - delta)
	k.prog = clampf(prog, 0.0, 1.0) if holding else -1.0
	k.track = track and not muted
	k.state = "muted" if muted else (who if holding else ("goal" if goal else "ok"))
	k.steady = move_toward(k.steady, 1.0 if k.state == WorkState.STEADY else 0.0, delta / STEADY_S)
	k.text = Actions.key(k.action).to_upper()

# ---------------------------------------------------------------- rysunek

func _draw() -> void:
	var cx := get_viewport().get_canvas_transform()
	var zoom := cx.x.length()                         # jednostki okna na px świata
	var d := maxf(KEY_PX * zoom, KEY_MIN)
	var e := keys[0] as MarkKey
	var h := keys[1] as MarkKey
	if e.shown:
		var u := 1.0 if _calm else clampf(_shown_t / APPEAR_S, 0.0, 1.0)
		var pop := 0.85 + 0.15 * (1.0 - pow(1.0 - u, 3.0))
		var at := cx * at_px
		if pair:
			var gap := PAIR_GAP_PX * zoom
			var we := _key_w(e.text, d)
			var wh := _key_w(h.text, d)
			var x0 := at.x - (we + gap + wh) * 0.5
			_draw_key(e, Vector2(x0 + we * 0.5, at.y), d * pop)
			_draw_key(h, Vector2(x0 + we + gap + wh * 0.5, at.y), d * pop)
		else:
			_draw_key(e, at, d * pop)
	if done >= 0.0:
		var t := done / DONE_S
		var grow := 0.0 if _calm else 0.45 * (1.0 - pow(1.0 - t, 2.0)) * d
		_ring(cx * _done_px, _key_w(_done_text, d), d, RING_GAP * d + grow, RING_W * d * (1.0 - 0.5 * t), 1.0, Color(UiTheme.OK, 1.0 - t))

## Szerokość klawisza: krążek dla jednego znaku, pigułka dla dłuższej nazwy.
func _key_w(text: String, d: float) -> float:
	if text.length() <= 1:
		return d
	return maxf(d, _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x * d * NAME_K / 32.0 + d * 0.5)

func _draw_key(k: MarkKey, c: Vector2, d: float) -> void:
	var press := 0.0 if _calm or k.press <= 0.0 else sin(PI * (1.0 - k.press / PRESS_S))
	d *= 1.0 - 0.12 * press - (0.0 if _calm else STEADY_K * k.steady)
	var muted := k.state == "muted"
	var deny := minf(1.0, 1.6 * k.deny / DENY_S)                 # pełna czerwień przez pierwszą część, potem gaśnie
	var w := _key_w(k.text, d)
	var col := UiTheme.MUTED if muted else (UiTheme.ACCENT if k.state == "goal" else LETTER)
	col = col.lerp(UiTheme.ACCENT, press).lerp(UiTheme.DANGER, deny)
	var a := alpha * (0.75 if muted and deny <= 0.0 else 1.0)
	_disc(c, w, d, Color(DISC, DISC_A * a))
	_text(c, k.text, d * (FONT_K if k.text.length() <= 1 else NAME_K), Color(col, a))
	var gap := RING_GAP * d
	var rw := RING_W * d
	if k.track or k.prog >= 0.0:
		_ring(c, w, d, gap, rw + 1.1, 1.0, Color(Color.BLACK, 0.45 * a))              # ciemna podkładka: tor czytelny na jasnej ścianie
		_ring(c, w, d, gap, rw, 1.0, Color(LETTER, TRACK_A * a))
	if k.prog >= 0.0:
		_ring(c, w, d, gap, rw, k.prog, Color(RING_COL.get(k.state, UiTheme.OK), a))
	if deny > 0.0:
		_ring(c, w, d, gap, rw, 1.0, Color(UiTheme.DANGER, deny * a))
	elif k.state == "goal":
		_ring(c, w, d, gap, rw * 0.8, 1.0, Color(UiTheme.ACCENT, a))

## Piksele ekranu na jednostkę okna: rysunek liczymy w pikselach, żeby wygładzanie krawędzi miało zawsze ok. 1 px.
func _px() -> float:
	return maxf(0.5, get_viewport().get_stretch_transform().get_scale().x)

func _disc(c: Vector2, w: float, d: float, col: Color) -> void:
	var s := _px()
	draw_set_transform(c, 0.0, Vector2.ONE / s)
	var pts := outline(w * s, d * s)
	draw_colored_polygon(pts, col)
	pts.append(pts[0])
	draw_polyline(pts, Color(col, col.a * 0.5), 1.0, true)
	draw_set_transform(Vector2.ZERO)

## Pasek wzdłuż obrysu klawisza, `gap` na zewnątrz, od góry zgodnie z zegarem do `prog`.
func _ring(c: Vector2, w: float, d: float, gap: float, width: float, prog: float, col: Color) -> void:
	if col.a <= 0.003 or prog <= 0.0:
		return
	var s := _px()
	draw_set_transform(c, 0.0, Vector2.ONE / s)
	draw_polyline(arc((w + 2.0 * gap) * s, (d + 2.0 * gap) * s, prog), col, width * s, true)
	draw_set_transform(Vector2.ZERO)

## Obrys pigułki `w` × `d` (krążek przy w = d), zgodnie z zegarem od środka górnej krawędzi, bez powtórzonego punktu na końcu.
static func outline(w: float, d: float) -> PackedVector2Array:
	var r := d * 0.5
	var pts := PackedVector2Array([Vector2(0.0, -r)])
	for q in 4:
		var cx := (w * 0.5 - r) * (1.0 if q < 2 else -1.0)
		for i in ARC_N + 1:
			var a := (-1.0 + float(q) + float(i) / float(ARC_N)) * PI * 0.5
			var p := Vector2(cx + cos(a) * r, sin(a) * r)
			if p.distance_to(pts[pts.size() - 1]) > 0.01 and p.distance_to(pts[0]) > 0.01:
				pts.append(p)
	return pts

## Część `prog` (0..1) tego obrysu, liczona jego długością — pasek postępu.
static func arc(w: float, d: float, prog: float) -> PackedVector2Array:
	var full := outline(w, d)
	full.append(full[0])
	if prog >= 1.0:
		return full
	var left := 0.0
	for i in full.size() - 1:
		left += full[i].distance_to(full[i + 1])
	left *= maxf(prog, 0.0)
	var pts := PackedVector2Array([full[0]])
	for i in full.size() - 1:
		var l := full[i].distance_to(full[i + 1])
		if l >= left:
			pts.append(full[i].lerp(full[i + 1], left / l))
			break
		pts.append(full[i + 1])
		left -= l
	return pts

## Tekst wyśrodkowany w `c` wg wysokości wersalików; rozmiar pisma całkowity, reszta skalą bliską 1, więc krój zostaje ostry.
func _text(c: Vector2, text: String, size_u: float, col: Color) -> void:
	var fs := maxi(6, ceili(size_u))
	var sc := size_u / float(fs)
	var tw := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_set_transform(c, 0.0, Vector2(sc, sc))
	draw_string(_font, Vector2(-tw * 0.5, float(fs) * CAP_K), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	draw_set_transform(Vector2.ZERO)

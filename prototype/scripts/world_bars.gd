extends Control
## Paski życia wrogów i plakietki graczy w warstwie ekranu: nad obrazem 3D i efektami ekranu (winieta, aberracja), pod HUD-em.
## Pozycję daje widok 3D (view3d.gd): punkt nad czubkiem modelu w bieżącej pozie — najwyższa z kości kontrolnych (głowa, a bez niej cały
## szkielet) plus odległość czubka siatki od tych kości w spoczynku — rzutowany kamerą świata na ekran. Rysunek jest w jednostkach okna
## (stretch canvas_items), więc pozostaje ostry w każdej rozdzielczości i nie łapie poświaty ani rozjechania kolorów sceny.
## Symulacja tylko podaje stan: `bar_state()` wroga i gniazda, `plate_state()` gracza.
##
## Pasek wroga: kość na ciemnym torze z obwódką, poniżej LOW_FRAC rdzawy; po trafieniu jasny ślad obrażeń trzyma się GHOST_HOLD s
## i spływa; pasek gaśnie SHOW_S s po ostatnim trafieniu (elita pokazuje go też przy pierwszym wejściu w kadr). Elita ma grubszy pasek
## w bursztynowym obrysie, romb przed nim, nazwę z kodeksu przez NAME_S s od pierwszego wejścia w kadr i tarcze pancerza za paskiem.
## Plakietka gracza: imię w kolorze slotu i pod nim te same kreski życia co na karcie drużyny w HUD-zie (bez ramki).

const UiTheme := preload("res://scripts/ui_theme.gd")
const ResultScreen := preload("res://scripts/result_screen.gd")
const Interact := preload("res://scripts/interact.gd")

const SHOW_S := 4.0                 ## s widoczności paska wroga po ostatnim trafieniu
const FADE_S := 0.6                 ## s gaśnięcia
const GHOST_HOLD := 0.35            ## s, zanim ślad obrażeń zacznie spływać
const GHOST_RATE := 1.4             ## szybkość spływania śladu [ułamek paska / s]
const BAR_H := 1.4                  ## grubość paska wroga [jednostki okna]
const ELITE_H := 1.8
const BAR_MIN_W := 12.0
const TOP_CAP := 0.35              ## najwyżej tyle wysokości kości nad korzeniem może dołożyć czubek siatki
const GAP := 1.4                    ## odstęp paska / plakietki nad czubkiem modelu [jednostki okna]
const LOW_FRAC := 0.25
const BONE := Color(0.78, 0.73, 0.62)
const LOW := Color(0.87, 0.42, 0.24)
const GHOST := Color(1.0, 0.98, 0.9)
const TRACK := Color(0.043, 0.039, 0.035, 0.85)
const EDGE := Color(0.0, 0.0, 0.0, 0.8)
const MIMIC_COL := Color(0.72, 0.8, 0.72)
const NAME_S := 3.0                 ## s widoczności nazwy elity od pierwszego wejścia w kadr
const ARMOR := Color(0.66, 0.65, 0.61)
## Kreski życia na plakietce (jednostki projektu przed skalą PLATE_SCALE), jak `Pips` „seg” na karcie drużyny.
const SEG := Vector2(5.0, 1.1)
const SEG_GAP := 0.9
const SEG_OFF := Color(1, 1, 1, 0.16)
const SEG_BONUS := Color(1.0, 0.8, 0.25)
const MATE := Color("d8d2c4")
const BOT := Color("8d8a7c")
## Plakietka gracza (w px świata przed skalą PLATE_SCALE): font NAME_SIZE.
const NAME_SIZE := 4.0
const NAME_UP := 2.0                ## imię bez kresek życia tyle nad dolną krawędzią plakietki; tak samo u udającego Mimika
const PLATE_SCALE := 0.5
const FONT_BASE := 16               ## rozmiar, w jakim rasteryzujemy tekst przed skalowaniem do rozmiaru docelowego

var view: Node                      ## view3d.gd: rzut punktów 3D i listy modeli
var _st := {}                       ## id węzła wroga → {frac, ghost, hold, t, a, seen}
var _rigs := {}                     ## id modelu 3D → {bones, off, meshes, sk}
var _bars: Array = []               ## paski do narysowania w tej klatce
var _plates: Array = []             ## plakietki graczy do narysowania w tej klatce
var _font: Font
var _names := {}                    ## rodzaj elity → nazwa z kodeksu

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_priority = 10           # po widoku 3D: kamera i pozy modeli są już z tej klatki
	_font = ThemeDB.fallback_font

func _process(delta: float) -> void:
	_bars.clear()
	_plates.clear()
	if view == null or not is_instance_valid(view):
		queue_redraw()
		return
	modulate.a = float(view.get("label_fade"))
	var cx := get_viewport().get_canvas_transform()
	var zoom := cx.x.length()                         # jednostki okna na px świata (Camera2D, „Camera zoom”)
	var live := {}
	for pair in view.call("bar_targets"):
		var src = pair[0]
		# przy zmianie mapy wróg jest już poza drzewem, ale widok jeszcze go trzyma, a Mimik pyta drzewo o graczy (błąd skryptu przy wejściu do kryjówki)
		if not is_instance_valid(src) or not (src as Node).is_inside_tree() or not (src as Node).has_method("bar_state"):
			continue
		var id: int = (src as Node).get_instance_id()
		live[id] = true
		var as_mate: Node = view.call("decoy_model", id)          # Mimik przed demaskacją rysuje się modelem gracza (mimic_decoy.gd), a model wroga czeka ukryty
		if pair[1] != null and is_instance_valid(pair[1]) and not (pair[1] as Node3D).visible and as_mate == null and not (src as Node).is_in_group("downed_mimics"):
			continue                                  # poza kadrem paska i tak nie widać: trafienie stamtąd pokaże się po wejściu w kadr (stan `frac` jest starszy)
		_enemy(src, pair[1], id, delta, cx, zoom, as_mate)
	for id in _st.keys():
		if not live.has(id):
			_st.erase(id)
	if not Settings.dev_nohud and not ResultScreen.showing():           # pod raportem po akcji drużynę podpisują nieśmiertelniki
		for p in get_tree().get_nodes_in_group("players"):
			if is_instance_valid(p) and not p.is_queued_for_deletion() and p.has_method("plate_state") and (p as CanvasItem).is_visible_in_tree():
				_player(p, cx, zoom)
	queue_redraw()

# ---------------------------------------------------------------- stan

func _enemy(src: Node2D, model, id: int, delta: float, cx: Transform2D, zoom: float, as_mate: Node = null) -> void:
	var bs: Dictionary = src.call("bar_state")
	var f: float = bs["frac"]
	var s: Dictionary = _st.get(id, {})
	if s.is_empty():
		s = {"frac": f, "ghost": f, "hold": 0.0, "t": 0.0, "a": 0.0, "seen": false, "name_t": 0.0}
		_st[id] = s
	if f < float(s["frac"]) - 0.0001:
		s["ghost"] = maxf(float(s["ghost"]), float(s["frac"]))       # trafienie: ślad od poprzedniej wartości
		s["hold"] = GHOST_HOLD
		s["t"] = SHOW_S
	s["frac"] = f
	if float(s["hold"]) > 0.0:
		s["hold"] = float(s["hold"]) - delta
	else:
		s["ghost"] = move_toward(float(s["ghost"]), f, GHOST_RATE * delta)
	s["ghost"] = maxf(float(s["ghost"]), f)                          # leczenie (Kapłan): wypełnienie od razu, bez śladu
	var e: Node3D = model as Node3D if model != null and is_instance_valid(model) else null
	var on_screen := e.visible or as_mate != null if e != null else src.is_visible_in_tree()
	var alive: bool = bs["alive"]
	var dn: Dictionary = bs.get("down", {})
	if not dn.is_empty() and alive and not Settings.dev_nohud:
		_plates.append({"pos": cx * src.global_position, "zoom": zoom, "st": dn, "mine": Interact.held_subject(src)})     # Mimik jako powalony kolega (MIMIC_PLAN.md M9): plakietka leżącego gracza
		return
	if bool(bs["elite"]) and alive and on_screen and not bool(s["seen"]):
		s["seen"] = true
		s["t"] = SHOW_S
		s["name_t"] = NAME_S
	s["t"] = maxf(0.0, float(s["t"]) - delta)
	s["name_t"] = maxf(0.0, float(s["name_t"]) - delta)
	var want: bool = alive and on_screen and float(s["t"]) > 0.0
	s["a"] = move_toward(float(s["a"]), 1.0 if want else 0.0, delta / (0.12 if want else FADE_S))
	if not alive or not on_screen:
		s["a"] = 0.0
	var label: String = bs["label"]
	if float(s["a"]) <= 0.005 and (label == "" or not alive or not on_screen):
		return
	var top := _anchor(e, src, float(bs["h"]), cx) if as_mate == null else _head_top(as_mate)
	if is_nan(top.x):
		return
	if label != "":
		_plates.append({"pos": top, "u": PLATE_SCALE * zoom, "label": label, "col": bs.get("label_col", MIMIC_COL)})
	if float(s["a"]) > 0.005:
		var elite: bool = bs["elite"]
		_bars.append({"pos": top, "w": maxf(float(bs["w"]) * zoom, BAR_MIN_W), "frac": f, "ghost": float(s["ghost"]), "a": float(s["a"]),
			"elite": elite, "armor": int(round(float(bs.get("armor", 0.0)))) if elite else 0,
			"name": _elite_name(String(bs.get("kind", ""))) if elite else "", "name_a": clampf(float(s["name_t"]) / 0.5, 0.0, 1.0)})

## Nazwa elity z kodeksu (THE PRIEST…), przetłumaczona.
func _elite_name(kind: String) -> String:
	if not _names.has(kind):
		var nm := ""
		for e in load("res://scripts/codex.gd").ENEMIES:
			if String(e[0]) == kind:
				nm = String(e[3])
		_names[kind] = nm
	return tr(String(_names[kind]))

func _player(p: Node2D, cx: Transform2D, zoom: float) -> void:
	var ps: Dictionary = p.call("plate_state")
	var u := PLATE_SCALE * zoom
	if bool(ps["dead"]):
		# leżąca postać: napisy jak dotąd nad punktem stóp (model leży, czubek głowy jest przy ziemi)
		_plates.append({"pos": cx * (p.call("view_pos") as Vector2), "zoom": zoom, "st": ps, "mine": Interact.held_subject(p)})   # widoczna pozycja (u zdalnego gracza wygładzona)
		return
	var c3 = view.call("player_model", p)
	var top := Vector2(NAN, NAN)
	if c3 != null:
		top = _head_top(c3)
	if is_nan(top.x):
		top = cx * (p.global_position + Vector2(0.0, float(ps["top"])))
	_plates.append({"pos": top, "u": u, "st": ps})

## Ekranowy punkt nad głową modelu gracza (Char3D); NAN, gdy model niegotowy.
func _head_top(c3: Node) -> Vector2:
	var sk = c3.get("_sk")
	var b: Dictionary = c3.get("_b")
	var m = c3.get("_char_node")
	if sk != null and is_instance_valid(sk) and b.has("Head") and m != null and is_instance_valid(m):
		return _model_top(m, sk, [b["Head"]])
	return Vector2(NAN, NAN)

## Ekranowy punkt nad czubkiem modelu wroga; bez modelu — z wysokości sprite'a 2D.
func _anchor(e: Node3D, src: Node2D, h_px: float, cx: Transform2D) -> Vector2:
	if e != null:
		var sk = e.get("_sk")
		if sk != null and is_instance_valid(sk):
			var b: Dictionary = e.get("_b")
			var crawler: bool = (e.get("_spec") as Dictionary).get("crawler", false)
			var bones: Array = [b["Head"]] if b.has("Head") and not crawler else []     # pełzacz (Skoczek): grzbiet i kolce są wyżej niż głowa
			return _model_top(e, sk, bones)
		var rig: Dictionary = _rig(e, null, [])
		var top := _mesh_top(rig["meshes"])
		if not is_inf(top):
			return view.call("screen_point", Vector3(e.global_position.x, top, e.global_position.z))
	return cx * (src.global_position + Vector2(0.0, -h_px))

## Czubek modelu w bieżącej pozie, rzutowany na ekran: najwyższa z kości `bones` (pusta lista = cały szkielet) plus odległość czubka
## siatki od nich w spoczynku. W poziomie bliżej tej kości niż korzenia modelu (pasek nad głową, ale pochylona głowa nie ściąga go całkiem z tułowia).
func _model_top(model: Node3D, sk: Skeleton3D, bones: Array) -> Vector2:
	var rig := _rig(model, sk, bones)
	var gx := sk.global_transform
	var best := Vector3(0.0, -INF, 0.0)
	for i in rig["bones"]:
		var q: Vector3 = gx * sk.get_bone_global_pose(int(i)).origin
		if q.y > best.y:
			best = q
	if is_inf(best.y):
		return Vector2(NAN, NAN)
	var root := model.global_position
	return view.call("screen_point", Vector3(lerpf(root.x, best.x, 0.85), best.y + float(rig["off"]), best.z))

## Dane modelu liczone raz: kości kontrolne, odległość czubka siatki ponad nimi w spoczynku [m], siatki (widoczne przy pierwszym pomiarze).
func _rig(model: Node3D, sk: Skeleton3D, bones: Array) -> Dictionary:
	var id := model.get_instance_id()
	if _rigs.has(id):
		return _rigs[id]
	var meshes: Array = []
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh != null and m.visible:
			meshes.append(m)
	var r := {"bones": bones, "off": 0.0, "meshes": meshes, "sk": sk}
	if sk != null:
		if bones.is_empty():
			for i in sk.get_bone_count():
				bones.append(i)
		var gx := sk.global_transform
		var bone_top := -INF
		for i in bones:
			bone_top = maxf(bone_top, (gx * sk.get_bone_global_rest(int(i)).origin).y)
		var mesh_top := _mesh_top(meshes)
		if not is_inf(mesh_top) and not is_inf(bone_top):
			# AABB siatki to poza wiązania, a nie spoczynek szkieletu — u modeli z Tripo (Trzosek) bywa o połowę wyższa niż stojący model,
			# więc odległość ograniczamy ułamkiem wysokości kości nad korzeniem (głowa człowieka ok. 0,2 m, rogi Wołka ok. 0,6 m mieszczą się)
			r["off"] = clampf(mesh_top - bone_top, 0.0, maxf(bone_top - model.global_position.y, 0.0) * TOP_CAP)
	_rigs[id] = r
	if _rigs.size() > 256:
		for k in _rigs.keys():
			if not is_instance_valid(instance_from_id(int(k))):
				_rigs.erase(k)
	return r

static func _mesh_top(meshes: Array) -> float:
	var top := -INF
	for mi in meshes:
		if is_instance_valid(mi):
			var m := mi as MeshInstance3D
			top = maxf(top, (m.global_transform * m.get_aabb()).end.y)
	return top

# ---------------------------------------------------------------- rysunek

func _draw() -> void:
	for b in _bars:
		_draw_bar(b)
	for p in _plates:
		if p.has("label"):
			# jak imię gracza przy pełnym życiu (plakietka bez kresek): kolor udawanego gracza, alfa jak `_draw_plate` przy a = 0 (MIMIC_PLAN.md M1)
			_text(p["pos"] - Vector2(0.0, GAP + NAME_UP * float(p["u"])), String(p["label"]), NAME_SIZE * float(p["u"]), Color(p["col"] as Color, 0.45), true)
		elif bool(p["st"]["dead"]):
			_draw_down(p["pos"], float(p["zoom"]), p["st"], bool(p["mine"]))
		else:
			_draw_plate(p["pos"] - Vector2(0.0, GAP), float(p["u"]), p["st"])

func _draw_bar(b: Dictionary) -> void:
	var a: float = b["a"]
	var h := ELITE_H if bool(b["elite"]) else BAR_H
	var w: float = b["w"]
	var pos: Vector2 = b["pos"]
	var left := (1.6 + h * 1.8) if bool(b["elite"]) else 0.0                               # romb elity przed paskiem
	var right := (1.3 + float(int(b["armor"])) * (h * 0.85 + 0.45)) if bool(b["elite"]) else 0.0     # tarcze pancerza za paskiem
	var lo := w * 0.5 + left + 2.0
	var x := clampf(pos.x, lo, maxf(size.x - w * 0.5 - right - 2.0, lo))     # przy krawędzi ekranu pasek z rombem i tarczami zostaje cały w kadrze
	var r := Rect2(x - w * 0.5, pos.y - GAP - h, w, h)
	var f: float = b["frac"]
	draw_rect(r.grow(0.35), Color(EDGE, EDGE.a * a))
	draw_rect(r, Color(TRACK, TRACK.a * a))
	draw_rect(Rect2(r.position + Vector2(0.0, h - 0.22), Vector2(w, 0.22)), Color(1, 1, 1, 0.12 * a))     # dno toru: pusty pasek widać na ciemnym tle
	draw_rect(Rect2(r.position, Vector2(w * float(b["ghost"]), h)), Color(GHOST, a))
	draw_rect(Rect2(r.position, Vector2(w * f, h)), Color(LOW if f < LOW_FRAC else BONE, a))
	if not bool(b["elite"]):
		return
	var acc := Color(UiTheme.ACCENT, 0.7 * a)
	draw_rect(r.grow(0.75), acc, false, 0.35)
	# romb przed paskiem
	var c := Vector2(r.position.x - 1.6 - h * 0.9, r.get_center().y)
	var d := h * 0.9
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0)]), Color(UiTheme.ACCENT, a))
	# tarcze pancerza za paskiem: szare, ścięte u dołu — pociski tracą na nich część obrażeń
	var ax := r.end.x + 1.3
	for i in int(b["armor"]):
		var sx := ax + float(i) * (h * 0.85 + 0.45)
		var sw := h * 0.85
		draw_colored_polygon(PackedVector2Array([Vector2(sx, r.position.y), Vector2(sx + sw, r.position.y), Vector2(sx + sw, r.position.y + h * 0.65),
			Vector2(sx + sw * 0.5, r.end.y + 0.15), Vector2(sx, r.position.y + h * 0.65)]), Color(ARMOR, a))
	var na := float(b["name_a"]) * a
	if na > 0.01 and String(b["name"]) != "":
		_text(Vector2(r.get_center().x, r.position.y - 1.2), String(b["name"]), 2.6, Color(UiTheme.ACCENT, na), true)

## Tekst o wysokości `size` [jednostki okna]: rasteryzowany w FONT_BASE i skalowany, bo rozmiar fontu jest całkowity.
func _text(pos: Vector2, txt: String, size: float, col: Color, center: bool) -> void:
	var sc := size / float(FONT_BASE)
	draw_set_transform(pos, 0.0, Vector2(sc, sc))
	var x := -400.0 if center else 0.0
	var sh := 0.12 / sc                                # cień pod tekstem — czytelność na jasnym tle (snop latarki, flara)
	draw_string(_font, Vector2(x + sh, sh), txt, HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT, 800.0 if center else -1.0,
		FONT_BASE, Color(0, 0, 0, 0.8 * col.a))
	draw_string(_font, Vector2(x, 0.0), txt, HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT, 800.0 if center else -1.0, FONT_BASE, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _text_w(txt: String, size: float) -> float:
	return _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_BASE).x * size / float(FONT_BASE)

## Powalony gracz: imię, odliczanie (wykrwawianie / porwanie) i pasek podnoszenia — nad punktem stóp, miary w px świata. Wszystko stoi nad
## znacznikiem [E] (interact_mark.gd: krążek z paskiem sięga 17 px nad stopy). Kto sam podnosi (`mine`), widzi postęp na znaczniku, więc paska
## tu nie ma; tak samo przy Mimiku, który udaje powalonego.
const DOWN_NAME_Y := -32.0
const DOWN_TIMER_Y := -24.0
const DOWN_BAR := Rect2(-12.0, -20.5, 24.0, 3.0)

func _draw_down(feet: Vector2, zoom: float, ps: Dictionary, mine: bool) -> void:
	var col: Color = ps["col"]
	_text(feet + Vector2(0.0, DOWN_NAME_Y * zoom), String(ps["name"]), NAME_SIZE * zoom, col, true)
	var taken: bool = ps["taken"]
	_text(feet + Vector2(0.0, DOWN_TIMER_Y * zoom), "%ds" % int(ps["timer"]), NAME_SIZE * zoom, Color(1.0, 0.5, 0.25) if taken else Color(0.95, 0.4, 0.4), true)
	var rv: float = ps["revive"]
	if rv > 0.0 and not mine:
		var r := Rect2(feet + DOWN_BAR.position * zoom, DOWN_BAR.size * zoom)
		draw_rect(r.grow(0.3), EDGE)
		draw_rect(r, Color(0.1, 0.1, 0.12, 0.9))
		draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(rv, 0.0, 1.0), r.size.y)), Color(0.4, 0.95, 0.5))

## Plakietka życia nad głową: imię w kolorze slotu, pod nim kreski życia jak na karcie drużyny (własne czerwone, kolegów jasne, bota
## szare, ponad bazę złote, puste ledwo widoczne, pół punktu z głazu Wołka jako pół kreski z nacięciem); utracona kreska błyska,
## a przy 1 życiu pod kreskami pulsuje czerwona linia (puls wyłącza „Reduce effects”). Przy pełnym życiu rysujemy samo przygaszone imię.
## `o` to środek dolnej krawędzi plakietki, `u` — jednostki okna na jednostkę projektu.
func _draw_plate(o: Vector2, u: float, ps: Dictionary) -> void:
	var hp: int = ps["hp"]
	var base: int = ps["base"]
	var n := maxi(base, hp)
	var a: float = ps["a"]
	var col: Color = ps["col"]
	var name_txt: String = ps["name"]
	var label_col := Color(col.r, col.g, col.b, lerpf(0.45, 1.0, a))
	var fs := NAME_SIZE * u
	if a < 0.02:
		_text(o + Vector2(0.0, -NAME_UP * u), name_txt, fs, label_col, true)
		return
	_text(o + Vector2(0.0, -4.2 * u), name_txt, fs, label_col, true)
	var on: Color = UiTheme.DANGER if bool(ps["self"]) else (BOT if bool(ps["bot"]) else MATE)
	var w := float(n) * SEG.x + float(n - 1) * SEG_GAP
	var x0 := -w * 0.5
	var y := -2.6
	var flash: float = ps["flash"]
	var cracked := hp - 1 if hp > 0 and bool(ps["chip"]) else -1
	for i in n:
		var r := Rect2(o + Vector2(x0 + float(i) * (SEG.x + SEG_GAP), y) * u, SEG * u)
		draw_rect(r.grow(0.25), Color(EDGE, 0.6 * a))
		var c := SEG_BONUS if i >= base else on
		if i >= hp:
			draw_rect(r, Color(SEG_OFF, SEG_OFF.a * a))
			if flash > 0.0 and i < base:
				draw_rect(r, Color(1.0, 0.85, 0.85, minf(1.0, flash * 2.0) * a))          # kreska utracona przed chwilą błyska
		elif i == cracked:
			draw_rect(r, Color(SEG_OFF, SEG_OFF.a * a))
			draw_rect(Rect2(r.position, Vector2(r.size.x * 0.5, r.size.y)), Color(c, a))
		else:
			draw_rect(r, Color(c, a))
	if hp <= 1 and base > 1:
		var pulse := 1.0
		if Settings.fx_mult() > 0.0:
			pulse = 0.35 + 0.65 * (0.5 + 0.5 * sin(float(ps["wound_t"]) * 5.0))
		draw_rect(Rect2(o + Vector2(x0, y + SEG.y + 0.9) * u, Vector2(w, 0.35) * u), Color(UiTheme.DANGER, pulse * a))


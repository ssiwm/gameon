extends RefCounted
## Grafiki komunikatów (NOTIFY_ICONS_PLAN.md): klucz `icon` z wiadomości `Msg` → tekstura albo znak wektorowy, kafelek w stylu raportu po akcji
## i znaki rysowane w `_draw` (jak StatIcon raportu). Klucz to dane, nie tekstura — arbiter zostaje testowalny bez okna, a sieć nic nie przesyła.
##
## Przestrzenie kluczy (§3.1):
##   hud:<k>    res://art/hud/<k>.png              przedmiot, broń, sprzęt (tools/bake_hud_icons.gd)
##   part:<id>  res://art/hud/parts/<id>.png       część broni (--parts)
##   beast:<id> res://art/portraits/<id>.png       portret potwora (kadr głowy)
##   look:<res> ścieżka portretu stroju gracza      nieśmiertelnik (awans)
##   glyph:<k>  znak wektorowy (GLYPHS)
##   code:<t>   krótki napis w ramce (kod mapy „1.1”)
##   none       bez kafelka (odliczanie: cyfra jest grafiką)
## Bez klucza: tabela przedrostków id (PREFIX), a na końcu znak wg stylu (STYLE_GLYPH) — nowe `Msg.post` bez `icon` nie psuje widoku.

const UiTheme := preload("res://scripts/ui_theme.gd")
const NotifyIcons := preload("res://scripts/notify_icons.gd")   ## własny skrypt — klasy wewnętrzne wołają przez niego funkcje statyczne

const Keys := preload("res://scripts/notify_keys.gd")
const GLYPHS := Keys.GLYPHS
const WIDE_K := Keys.WIDE_K

## Kolor stylu (ten sam co ramka komunikatu). LORE: mosiądz archiwum.
static func style_color(style: int) -> Color:
	match style:
		4: return UiTheme.DANGER
		2: return UiTheme.OK
		3: return UiTheme.WARM
		1: return UiTheme.ACCENT
		5: return Color(0.69, 0.54, 0.29)
	return UiTheme.MUTED

static func key_of(m: Dictionary) -> String:
	return Keys.key_of(m)

static func resolve(key: String, fallback := "dot") -> Dictionary:
	return Keys.resolve(key, fallback)

# ---------------------------------------------------------------- wczytywanie w tle

static var _tex := {}                 ## ścieżka → Texture2D
static var _pending := {}             ## ścieżka → true (żądanie w toku)

## Tekstura, gdy już wczytana; inaczej zgłasza wczytanie w tle i zwraca null (kafelek pyta co klatkę). Pierwszy toast w walce nie przycina klatki.
static func tex(path: String) -> Texture2D:
	if _tex.has(path):
		return _tex[path]
	if not _pending.has(path):
		if ResourceLoader.has_cached(path):
			_tex[path] = load(path)
			return _tex[path]
		if ResourceLoader.load_threaded_request(path, "Texture2D") != OK:
			_tex[path] = load(path)
			return _tex[path]
		_pending[path] = true
		return null
	var st := ResourceLoader.load_threaded_get_status(path)
	if st == ResourceLoader.THREAD_LOAD_LOADED:
		_pending.erase(path)
		_tex[path] = ResourceLoader.load_threaded_get(path)
		return _tex[path]
	if st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_pending.erase(path)
		_tex[path] = null
	return null

# ---------------------------------------------------------------- kafelek

const TILE_BG := Color("15161a")
const SHADER := """
shader_type canvas_item;
uniform float bright = 1.3;
uniform float sat = 1.0;
uniform vec2 ofs = vec2(0.0);
uniform vec4 rim : source_color = vec4(1.0, 0.925, 0.78, 0.0);
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float a = 0.0;
	if (rim.a > 0.0) {
		a = max(a, texture(TEXTURE, UV + vec2(ofs.x, 0.0)).a);
		a = max(a, texture(TEXTURE, UV - vec2(ofs.x, 0.0)).a);
		a = max(a, texture(TEXTURE, UV + vec2(0.0, ofs.y)).a);
		a = max(a, texture(TEXTURE, UV - vec2(0.0, ofs.y)).a);
	}
	vec3 col = c.rgb * bright;
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(l), col, sat);
	float edge = clamp(a - c.a, 0.0, 1.0) * rim.a;
	float oa = max(c.a, edge);
	vec3 o = mix(rim.rgb, col, c.a / max(oa, 0.001));
	COLOR = vec4(o, oa) * COLOR;
}
"""
static var _shader: Shader
static var _lamp: GradientTexture2D

static func _get_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	return _shader

## „Lampa” pod przedmiotem: jaśniejszy środek kafelka (ciemne części broni nie giną na ciemnym tle).
static func _get_lamp() -> GradientTexture2D:
	if _lamp == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		g.colors = PackedColorArray([Color("4a473d"), Color("25241f"), Color("151518")])
		_lamp = GradientTexture2D.new()
		_lamp.gradient = g
		_lamp.fill = GradientTexture2D.FILL_RADIAL
		_lamp.fill_from = Vector2(0.55, 0.45)
		_lamp.fill_to = Vector2(1.15, 1.05)
		_lamp.width = 64
		_lamp.height = 64
	return _lamp

## Kafelek grafiki komunikatu: tło (lampa pod przedmiotem, płaskie pod znakiem), ramka LINE2 i pasek stylu z lewej (jak slot portretu raportu),
## opcjonalny mały znak w rogu (`badge`: lock, crack, check). `s` — wysokość w jednostkach HUD-u; szeroki przedmiot dostaje WIDE_K × s.
class Tile extends Control:
	var info: Dictionary = {}
	var col: Color = UiTheme.OK              ## pasek i znak w kolorze stylu
	var dim := 0.0                          ## 0..1 — przygaszenie (potwór „za ścianą”, zablokowana broń)
	var badge := ""
	var badge_col: Color = UiTheme.DANGER
	var tag := false                        ## stalowa blaszka nieśmiertelnika pod portretem (awans)
	var _img: _Img
	func _init(key: String, c: Color, s: float, fallback := "dot") -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		col = c
		info = NotifyIcons.resolve(key, fallback)
		var w := s * (NotifyIcons.WIDE_K if bool(info.get("wide", false)) else 1.0)
		custom_minimum_size = Vector2(roundf(w), roundf(s))
		if String(info.get("kind", "")) == "tex":
			_img = _Img.new()
			_img.path = String(info["path"])
			_img.mode = String(info["mode"])
			add_child(_img)
	func set_dim(d: float) -> void:
		dim = d
		if _img != null:
			_img.dim = d
	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED and _img != null:
			_layout()
	func _layout() -> void:
		var pad := Vector4(3, 2, 2, 2) if _img.mode == "item" else Vector4(2, 1, 1, 1)     # lewo (za paskiem), góra, prawo, dół
		if tag:
			pad = Vector4(maxf(6.0, size.y * 0.28), 3, 3, 3)
		_img.position = Vector2(pad.x, pad.y)
		_img.size = size - Vector2(pad.x + pad.z, pad.y + pad.w)
	func _ready() -> void:
		if _img != null:
			_img.dim = dim
			_layout()
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var kind := String(info.get("kind", ""))
		if tag:
			_draw_tag(r)
		elif kind == "tex" and String(info.get("mode", "")) == "item":
			draw_texture_rect(NotifyIcons._get_lamp(), r, false)
		else:
			draw_rect(r, NotifyIcons.TILE_BG)
		match kind:
			"glyph":
				var gc := col if col != UiTheme.MUTED else Color("c9c4b3")
				var side := minf(size.x, size.y) * 0.66
				NotifyIcons.draw_glyph(self, String(info["glyph"]), Rect2((size - Vector2(side, side)) * 0.5 + Vector2(1, 0), Vector2(side, side)), gc)
			"code":
				var f := UiTheme.display_font(800)
				var fs := int(size.y * 0.42)
				var txt := String(info["text"])
				var ts := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
				draw_string(f, Vector2((size.x - ts.x) * 0.5 + 1.0, (size.y + f.get_ascent(fs) - f.get_descent(fs)) * 0.5), txt,
					HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT)
		if not tag:
			draw_rect(r, UiTheme.LINE2, false, 1.0)
			draw_rect(Rect2(0, 0, 2, size.y), col)
		if badge != "":
			var bs := roundf(size.y * 0.38)
			var br := Rect2(size - Vector2(bs + 1, bs + 1), Vector2(bs, bs))
			draw_rect(br, Color("0e0f0d"))
			draw_rect(br, UiTheme.LINE2, false, 1.0)
			NotifyIcons.draw_glyph(self, badge, br.grow(-1.5), badge_col)
	func _draw_tag(r: Rect2) -> void:
		var rad := r.size.y * 0.5
		var steel := Color(0.56, 0.58, 0.59)
		draw_circle(Vector2(rad, rad), rad, steel)
		draw_rect(Rect2(rad, 0, r.size.x - rad, r.size.y), steel)
		draw_rect(Rect2(rad, 0, r.size.x - rad, 1), Color(0.88, 0.9, 0.9))
		draw_circle(Vector2(rad * 0.55, rad), maxf(1.5, rad * 0.16), Color("0e0f0d"))

## Obraz w kafelku: wczytanie w tle, przedmiot w całości (z jasnym konturem), portret w kadrze twarzy. Własny materiał — rozjaśnienie i kontur
## nie dotykają tła i ramki kafelka.
class _Img extends Control:
	var path := ""
	var mode := "item"
	var dim := 0.0:
		set(v):
			dim = v
			_apply()
	var _t: Texture2D
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var mat := ShaderMaterial.new()
		mat.shader = NotifyIcons._get_shader()
		material = mat
		_apply()
	func _apply() -> void:
		var mat := material as ShaderMaterial
		if mat == null:
			return
		var base := 1.3 if mode == "item" else 1.45
		mat.set_shader_parameter("bright", base * (1.0 - dim))
		mat.set_shader_parameter("sat", 1.0 - dim * 0.7)
		mat.set_shader_parameter("rim", Color(1.0, 0.925, 0.78, 0.85 * (1.0 - dim) if mode == "item" else 0.0))
	func _ready() -> void:
		_apply()
		_poll()
	func _process(_d: float) -> void:
		_poll()
	func _poll() -> void:
		if _t != null:
			set_process(false)
			return
		_t = NotifyIcons.tex(path)
		if _t != null:
			set_process(false)
			queue_redraw()
	func _draw() -> void:
		if _t == null:
			return
		var tw := float(_t.get_width())
		var th := float(_t.get_height())
		var src := Rect2(0, 0, tw, th)
		if mode == "look":                                  # kadr jak Portrait raportu: Rect2(w*0.14, 0, w*0.68, w*0.68)
			src = Rect2(tw * 0.14, 0.0, tw * 0.68, tw * 0.68)
		elif mode == "beast":
			if th > tw * 1.25:                              # wysoka sylwetka: głowa i barki
				src = Rect2(0, 0, tw, minf(th, tw * 1.05))
		var k := minf(size.x / src.size.x, size.y / src.size.y)
		if mode != "item":                                  # portret wypełnia kafelek (przycięty), przedmiot się mieści
			k = maxf(size.x / src.size.x, size.y / src.size.y)
			var vis := size / k
			src = Rect2(src.position + Vector2((src.size.x - vis.x) * 0.5, (src.size.y - vis.y) * 0.2), vis)
		var dst_size := src.size * k
		var dst := Rect2((size - dst_size) * 0.5, dst_size)
		var mat := material as ShaderMaterial
		mat.set_shader_parameter("ofs", Vector2(0.8 / maxf(1.0, dst_size.x) * src.size.x / tw, 0.8 / maxf(1.0, dst_size.y) * src.size.y / th))
		draw_texture_rect_region(_t, dst, src)

# ---------------------------------------------------------------- znaki wektorowe (§3.4)

## Znak `kind` w prostokącie `r` (siatka 24 × 24 jak w makiecie), jednym kolorem. Kształt czytelny bez koloru.
static func draw_glyph(ci: CanvasItem, kind: String, r: Rect2, col: Color) -> void:
	var u := r.size.x / 24.0
	var o := r.position
	var w := maxf(1.2, 1.9 * u)
	var bg := Color("0e0f0d")
	var P := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * u
	match kind:
		"ear":
			var pts := PackedVector2Array()
			for i in 13:
				var a := PI + PI * float(i) / 12.0
				pts.append(P.call(12.0 + 5.0 * cos(a), 9.0 + 5.0 * sin(a)))
			for q in [[16.6, 12.0], [14.2, 15.0], [13.1, 18.0], [11.4, 19.8], [9.0, 19.4], [8.0, 18.0]]:
				pts.append(P.call(q[0], q[1]))
			ci.draw_polyline(pts, col, w, true)
			ci.draw_arc(P.call(12.0, 9.0), 2.0 * u, PI, TAU, 8, col, w, true)
			ci.draw_line(P.call(14.0, 9.0), P.call(12.0, 12.0), col, w, true)
			ci.draw_arc(P.call(13.3, 10.0), 5.7 * u, -0.61, 0.61, 8, Color(col, 0.7), w, true)
			ci.draw_arc(P.call(13.5, 10.0), 8.0 * u, -0.64, 0.64, 10, Color(col, 0.4), w, true)
		"flag":
			ci.draw_line(P.call(6, 21), P.call(6, 3), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(6, 4), P.call(17, 4), P.call(14.5, 8), P.call(17, 12), P.call(6, 12)]), col)
		"heart":
			var hp := PackedVector2Array()
			for i in 32:
				var t := TAU * float(i) / 32.0
				var x := 16.0 * pow(sin(t), 3)
				var y := 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)
				hp.append(P.call(12.0 + x * 0.52, 12.5 - y * 0.52))
			ci.draw_colored_polygon(hp, col)
			ci.draw_polyline(PackedVector2Array([P.call(12, 8.5), P.call(10.5, 12), P.call(13, 13.5), P.call(11.5, 18)]), bg, maxf(1.0, 1.5 * u), true)
		"skull":
			ci.draw_circle(P.call(12, 10), 7.5 * u, col)
			ci.draw_rect(Rect2(P.call(8, 14), Vector2(8, 6) * u), col)
			ci.draw_circle(P.call(9.3, 10.5), 2.0 * u, bg)
			ci.draw_circle(P.call(14.7, 10.5), 2.0 * u, bg)
			for x in [10.0, 12.0, 14.0]:
				ci.draw_line(P.call(x, 17), P.call(x, 20), bg, maxf(1.0, u), true)
		"radio", "radio_off":
			var off := kind == "radio_off"
			ci.draw_line(P.call(12, 9), P.call(8, 21), col, w, true)
			ci.draw_line(P.call(12, 9), P.call(16, 21), col, w, true)
			ci.draw_line(P.call(9.3, 17), P.call(14.7, 17), col, w, true)
			ci.draw_circle(P.call(12, 8), 1.4 * u, col)
			ci.draw_arc(P.call(12, 8), 3.6 * u, PI * 0.72, PI * 1.28, 8, Color(col, 0.5 if off else 0.8), w, true)
			ci.draw_arc(P.call(12, 8), 3.6 * u, -PI * 0.28, PI * 0.28, 8, Color(col, 0.5 if off else 0.8), w, true)
			if off:
				ci.draw_line(P.call(3, 3), P.call(21, 21), col, w * 1.2, true)
			else:
				ci.draw_arc(P.call(12, 8), 6.8 * u, PI * 0.74, PI * 1.26, 10, Color(col, 0.45), w, true)
				ci.draw_arc(P.call(12, 8), 6.8 * u, -PI * 0.26, PI * 0.26, 10, Color(col, 0.45), w, true)
		"check":
			ci.draw_circle(P.call(12, 12), 9.0 * u, Color(col, 0.14))
			ci.draw_arc(P.call(12, 12), 9.0 * u, 0.0, TAU, 28, col, maxf(1.0, u), true)
			ci.draw_polyline(PackedVector2Array([P.call(7.5, 12.3), P.call(10.5, 15.5), P.call(16.5, 8.9)]), col, w * 1.25, true)
		"warn":
			var tri := PackedVector2Array([P.call(12, 3), P.call(21.5, 20), P.call(2.5, 20)])
			ci.draw_colored_polygon(tri, Color(col, 0.14))
			tri.append(tri[0])
			ci.draw_polyline(tri, col, w, true)
			ci.draw_line(P.call(12, 9), P.call(12, 14), col, w * 1.25, true)
			ci.draw_circle(P.call(12, 17), 1.3 * u, col)
		"reel":
			ci.draw_rect(Rect2(P.call(2.5, 6), Vector2(19, 12) * u), col, false, w)
			ci.draw_arc(P.call(8, 12), 2.6 * u, 0.0, TAU, 12, col, w, true)
			ci.draw_arc(P.call(16, 12), 2.6 * u, 0.0, TAU, 12, col, w, true)
			ci.draw_line(P.call(8, 14.6), P.call(16, 14.6), col, w, true)
		"dot":
			ci.draw_circle(P.call(12, 12), 4.0 * u, col)
		"chevron":
			ci.draw_polyline(PackedVector2Array([P.call(5, 13), P.call(12, 8), P.call(19, 13)]), col, w * 1.25, true)
			ci.draw_polyline(PackedVector2Array([P.call(5, 19), P.call(12, 14), P.call(19, 19)]), col, w * 1.25, true)
		"lock":
			ci.draw_rect(Rect2(P.call(5, 11), Vector2(14, 10) * u), col)
			ci.draw_arc(P.call(12, 8), 4.0 * u, PI, TAU, 10, col, w * 1.25, true)
			ci.draw_line(P.call(8, 8), P.call(8, 11), col, w * 1.25)
			ci.draw_line(P.call(16, 8), P.call(16, 11), col, w * 1.25)
		"crack":
			ci.draw_polyline(PackedVector2Array([P.call(13, 2), P.call(9, 9), P.call(14, 12), P.call(10, 17), P.call(13, 22)]), col, w * 1.35, true)
		"question":
			var qp := PackedVector2Array()
			for i in 11:
				var a := PI * 1.05 + PI * 1.25 * float(i) / 10.0
				qp.append(P.call(12.0 + 3.6 * cos(a), 8.6 + 3.6 * sin(a)))
			qp.append(P.call(12, 13.6))
			qp.append(P.call(12, 14.6))
			ci.draw_polyline(qp, col, w * 1.25, true)
			ci.draw_circle(P.call(12, 18.5), 1.4 * u, col)

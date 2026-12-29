extends "res://scripts/menu_backdrop.gd"
## Tło ekranów startowych (menu główne, lobby): nocny las z żywą mgłą, wąska ścieżka do radiostacji z masztem (`menu_forest.gd`,
## scena 3D we własnym świecie, jedna kopia dla menu i lobby). Do czasu zbudowania sceny — i na stałe w trybie zgodności (OpenGL
## bez mgły wolumetrycznej) oraz headless — stoi statyczny kadr tej samej sceny (menu_backdrop.gd); gotowa scena przenika się z nim
## w `FADE_S`. „Reduce effects" zatrzymuje ruch (scena: mgła, światła, kamera; kadr: najazd i mgła).

const MenuForest := preload("res://scripts/menu_forest.gd")
const GpuProbe := preload("res://scripts/gpu_probe.gd")
const FADE_S := 1.2                    ## przenikanie kadru w żywą scenę
const RENDER_SCALE := [0.6, 0.75, 0.85] ## skala renderu sceny wg jakości (LOW / MEDIUM / HIGH) względem pikseli okna; mgła i noc są miękkie
const RENDER_LINES := [720, 1080, 1440] ## … i najwięcej wierszy obrazu, żeby okno 4K nie płaciło za pełną rozdzielczość

var _screen := Vector2.ZERO
var _live: TextureRect                 ## obraz sceny 3D (`menu_forest.gd`), nad kadrem
var _forest: SubViewport
var _active := false                   ## ten ekran pokazuje scenę (liczy się w `set_active` sceny)

func _init() -> void:
	super()
	_live = TextureRect.new()
	_live.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_live.stretch_mode = TextureRect.STRETCH_SCALE
	_live.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_live.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live.modulate.a = 0.0
	_live.visible = false
	add_child(_live)

func _ready() -> void:
	if MenuForest.supported():
		_forest = MenuForest.shared(get_tree(), full_forest(Settings.gfx_screen()))
		_live.texture = _forest.get_texture()
		_live.visible = true
		if bool(_forest.get("shown")):
			_live.modulate.a = 1.0              # lobby po menu: scena już stoi, bez przenikania
		_fit_forest()

func _exit_tree() -> void:
	_set_active(false)

func fit(screen: Vector2) -> void:
	super(screen)
	_screen = screen
	_live.position = Vector2.ZERO
	_live.size = screen
	_fit_forest()

func _fit_forest() -> void:
	if _forest != null and _screen.x > 0.0 and is_visible_in_tree():
		var px := _screen * get_viewport().get_final_transform().get_scale()
		_forest.call("fit", px, render_scale(px.y, int(Settings.quality_idx)))

## Skala renderu sceny dla obrazu wysokiego na `lines` pikseli okna. Do 1.7.948 liczyła się od jednostek interfejsu (640×360),
## więc las renderował się w 544×306 niezależnie od okna i był rozmyty.
static func render_scale(lines: float, quality: int) -> float:
	var q := clampi(quality, 0, RENDER_SCALE.size() - 1)
	return minf(float(RENDER_SCALE[q]), float(RENDER_LINES[q]) / maxf(lines, 1.0))

## Pełne sosny i cienie księżyca, od MEDIUM. Dopóki obowiązuje grafika dobrana przez grę (gpu_probe.gd), dostaje je tylko karta, która utrzyma z nimi
## 60 kl./s: przy zwykłych rozmiarach ekranu taki las jest droższy od misji. Kto wybrał jakość sam, ma las według niej.
static func full_forest(screen: Vector2i) -> bool:
	var q := int(Settings.quality_idx)
	if q == 0 or Settings.gfx_ref <= 0.0 or Settings.gfx_pick != Settings.gfx_name():
		return q > 0
	return GpuProbe.menu_ms(Settings.gfx_ref, render_scale(screen.y, q), screen) <= GpuProbe.BUDGET_MS

func _set_active(on: bool) -> void:
	if _forest == null or on == _active or not is_instance_valid(_forest):
		return
	_active = on
	_forest.call("set_active", on)
	if on:
		_fit_forest()

func _process(delta: float) -> void:
	var vis := is_visible_in_tree()
	_set_active(vis)
	if not vis:
		return
	_fit_forest()                                  # okno zmienia rozmiar i jakość bez zmiany układu 640×360
	if _forest != null and bool(_forest.get("shown")) and _live.modulate.a < 1.0:
		_live.modulate.a = minf(_live.modulate.a + delta / FADE_S, 1.0)
	_pan.visible = _live.modulate.a < 1.0          # kadr pod gotową sceną nie musi się rysować
	if _pan.visible:
		_drift(delta)

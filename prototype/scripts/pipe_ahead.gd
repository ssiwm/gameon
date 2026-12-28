extends RefCounted
## Shadery na zapas: dopóki gracz stoi w menu albo w kryjówce, kolejka (pipe_queue.gd) robi w tle te, których zażądają następne mapy
## (pipe_book.gd). Przy pierwszym uruchomieniu gracz i tak wybiera wtedy postać i ustawia jasność, a każda sekunda menu skraca pierwszą
## planszę: 1.1 po 30 s w menu wczytuje się w 12–17 s zamiast 41, a po minucie w 7–8 s, jak na gotowej karcie (i9-11900KF, RTX 3080, 1.7.1133).
## Woła view3d.gd, gdy żadna mapa się nie wczytuje.
## Raz na wydanie gry i kartę: mapy, których shadery sterownik ma już na dysku (`GfxReady.prepared`), kolejka pomija.

const PipeQueue := preload("res://scripts/pipe_queue.gd")
const PipeBook := preload("res://scripts/pipe_book.gd")
const PipeLooks := preload("res://scripts/pipe_looks.gd")
const MenuForest := preload("res://scripts/menu_forest.gd")
const GfxReady := preload("res://scripts/gfx_ready.gd")

const EVERY := 0.5                               ## s: co tyle sprawdza, czy gracz nie zmienił planu

static var _plan := []                           ## kolejność map z ostatniego sprawdzenia
static var _maps := []                           ## … i te z nich, których shadery kolejka teraz robi
static var _t := 0.0

## Co klatkę w menu i w kryjówce. `main` — main.gd.
static func tick(main: Node, delta: float) -> void:
	_t -= delta
	if _t > 0.0 or not PipeQueue.works():
		return
	_t = EVERY
	if not NoiseMgr.has_network() and MenuForest.pending():
		return                                        # las w menu ma pierwszeństwo: gracz właśnie na niego patrzy
	var plan: Array = main.next_maps()
	if plan != _plan:
		_plan = plan
		_maps = plan.filter(func(id: String) -> bool: return not PipeBook.list(id).is_empty() and not GfxReady.prepared(id))
		if _maps.is_empty():
			return
		PipeQueue.feed(orders(_maps), true)
		if NoiseMgr.has_network():
			PipeQueue.feed(PipeLooks.after_curtain(main.level), true)      # karty tej kryjówki dalej przed cudzymi mapami
	elif not _maps.is_empty() and PipeQueue.left() == 0:
		GfxReady.prepare(_maps)                           # następne uruchomienie ma je od sterownika
		_maps = []

## Plansza wchodzi: shadery innych map nie kompilują się w trakcie misji. Menu i kryjówka zamówią resztę od nowa.
static func pause() -> void:
	_plan = []
	_maps = []
	PipeQueue.drop()

## Wszystko, czego zażądają `maps`, w ich kolejności: pod planszą i po niej.
static func orders(maps: Array) -> Array:
	var out := []
	for id: String in maps:
		var rows := PipeBook.list(id)
		if not rows.is_empty():                           # gra ze źródeł nie ma spisu, a plansza pyta też o mapy spoza kampanii
			out.append_array(rows + PipeBook.later(id) + PipeLooks.nodes(id))
	return out

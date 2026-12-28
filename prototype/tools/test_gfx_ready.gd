extends SceneTree
## Kiedy plansza wczytywania mówi o przygotowaniu karty (gfx_ready.gd, FIRST_LAUNCH_PLAN.md E2) i które mapy mają już gotowe shadery (`prepared`):
##   godot --headless --path prototype -s tools/test_gfx_ready.gd
## Osobny plik user://test_gfx_ready.cfg, plik gracza nietknięty. Karta jest udawana (`fake_key`) — bez okna nie ma RenderingDevice.

const GfxReady := preload("res://scripts/gfx_ready.gd")
const PipeBook := preload("res://scripts/pipe_book.gd")
const S := GfxReady.State
var _fail := 0

func _check(ok: bool, what: String) -> void:
	print("[GFX-READY] %s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fail += 1

## Mapy, które kolejka pominie.
func _have() -> Array:
	return PipeBook.MAPS.filter(func(id: String) -> bool: return GfxReady.prepared(id))

func _initialize() -> void:
	GfxReady.path = "user://test_gfx_ready.cfg"
	DirAccess.remove_absolute(GfxReady.path)
	_check(GfxReady.key() == "", "headless: bez klucza karty")
	_check(GfxReady.state("z1_m1") == S.READY, "bez karty (headless, tryb zgodności) nie ma komunikatu")
	GfxReady.done("z1_m1")
	GfxReady.prepare(["z1_m1"])
	_check(not FileAccess.file_exists(GfxReady.path), "bez karty nic się nie zapisuje")

	GfxReady.fake_key = "karta|sterownik 1"
	_check(GfxReady.state("z1_hub") == S.FIRST and GfxReady.state("z1_m1") == S.FIRST, "nowy komputer: pierwsze wczytanie kryjówki i misji")
	GfxReady.adopt(GfxReady.ADOPT_S - 1.0)
	_check(GfxReady.state("z1_m1") == S.FIRST, "kilka minut gry to jeszcze nie znany komputer")
	GfxReady.done("z1_hub")
	GfxReady.adopt(1.0e6)
	_check(GfxReady.state("z1_hub") == S.READY, "kryjówka po kryjówce gotowa")
	_check(GfxReady.state("z1_m1") == S.FIRST, "pierwsza misja po samej kryjówce nadal pierwsza")
	GfxReady.done("z1_m1")
	_check(GfxReady.state("z1_m1") == S.READY and GfxReady.state("z1_b1") == S.READY, "po jednej misji gotowe wszystkie mapy")
	_check(_have() == ["z1_m1", "z1_hub"], "… ale shadery mają tylko te, które doszły do końca: %s" % str(_have()))
	GfxReady.done("z1_m1")
	var cf := ConfigFile.new()
	cf.load(GfxReady.path)
	_check(cf.get_value("gfx", "maps", []) == ["z1_hub", "z1_m1"], "mapa na liście raz: %s" % str(cf.get_value("gfx", "maps", [])))

	GfxReady.prepare(["z1_m2", "z1_m1"])
	_check(_have() == ["z1_m1", "z1_m2", "z1_hub"], "kolejka zrobiła 1.2 na zapas: następne uruchomienie jej nie powtarza")
	var was := GfxReady.version
	GfxReady.version = was + ".nowsza"
	_check(_have().is_empty() and GfxReady.state("z1_m2") == S.READY, "nowe wydanie gry: shadery na zapas od nowa, komunikatu nie ma")
	GfxReady.done("z1_m1")
	_check(_have() == ["z1_m1"] and GfxReady.state("z1_m1") == S.READY, "… i liczą się mapy zrobione już w nim")
	GfxReady.version = was

	GfxReady.fake_key = "karta|sterownik 2"
	_check(GfxReady.state("z1_m1") == S.DRIVER and GfxReady.state("z1_hub") == S.DRIVER, "nowy sterownik: komunikat na każdej mapie")
	_check(_have().is_empty(), "nowy sterownik: shadery na zapas od nowa")
	GfxReady.prepare(PipeBook.MAPS)
	_check(_have() == PipeBook.MAPS and GfxReady.state("z1_m1") == S.DRIVER, "same shadery na zapas komunikatu o sterowniku nie zdejmują")
	GfxReady.done("z1_hub")
	_check(GfxReady.state("z1_hub") == S.READY and GfxReady.state("z1_m1") == S.DRIVER, "nowy sterownik, po samej kryjówce: misja nadal z komunikatem o sterowniku")
	GfxReady.done("z1_m2")
	_check(GfxReady.state("z1_m1") == S.READY, "nowy sterownik: po misji znów gotowe")

	DirAccess.remove_absolute(GfxReady.path)
	GfxReady.adopt(3600.0)
	GfxReady.done("z1_hub")
	_check(GfxReady.state("z1_m1") == S.READY, "gracz sprzed 1.7.846 (godzina gry, brak pliku): bez komunikatu, także po kryjówce")
	_check(_have() == ["z1_hub"], "… a shadery nowego wydania robi na zapas raz, jak każdy")

	DirAccess.remove_absolute(GfxReady.path)
	GfxReady.prepare(["z1_m1"])
	_check(GfxReady.state("z1_m1") == S.FIRST, "nowy komputer, który zrobił shadery w menu, nadal jest nowy: żadnej mapy jeszcze nie rysował")

	DirAccess.remove_absolute(GfxReady.path)
	print("[GFX-READY] %s" % ("PASS" if _fail == 0 else "FAIL (%d)" % _fail))
	quit(1 if _fail > 0 else 0)

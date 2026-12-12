extends SceneTree
## Kiedy plansza wczytywania mówi o przygotowaniu karty (gfx_ready.gd, FIRST_LAUNCH_PLAN.md E2):
##   godot --headless --path prototype -s tools/test_gfx_ready.gd
## Osobny plik user://test_gfx_ready.cfg, plik gracza nietknięty. Karta jest udawana (`fake_key`) — bez okna nie ma RenderingDevice.

const GfxReady := preload("res://scripts/gfx_ready.gd")
const S := GfxReady.State
var _fail := 0

func _check(ok: bool, what: String) -> void:
	print("[GFX-READY] %s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fail += 1

func _initialize() -> void:
	GfxReady.path = "user://test_gfx_ready.cfg"
	DirAccess.remove_absolute(GfxReady.path)
	_check(GfxReady.key() == "", "headless: bez klucza karty")
	_check(GfxReady.state("z1_m1") == S.READY, "bez karty (headless, tryb zgodności) nie ma komunikatu")
	GfxReady.done("z1_m1")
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
	GfxReady.done("z1_m1")
	var cf := ConfigFile.new()
	cf.load(GfxReady.path)
	_check(cf.get_value("gfx", "maps", []) == ["z1_hub", "z1_m1"], "mapa na liście raz: %s" % str(cf.get_value("gfx", "maps", [])))

	GfxReady.fake_key = "karta|sterownik 2"
	_check(GfxReady.state("z1_m1") == S.DRIVER and GfxReady.state("z1_hub") == S.DRIVER, "nowy sterownik: komunikat na każdej mapie")
	GfxReady.done("z1_hub")
	_check(GfxReady.state("z1_hub") == S.READY and GfxReady.state("z1_m1") == S.DRIVER, "nowy sterownik, po samej kryjówce: misja nadal z komunikatem o sterowniku")
	GfxReady.done("z1_m2")
	_check(GfxReady.state("z1_m1") == S.READY, "nowy sterownik: po misji znów gotowe")

	DirAccess.remove_absolute(GfxReady.path)
	GfxReady.adopt(3600.0)
	GfxReady.done("z1_hub")
	_check(GfxReady.state("z1_m1") == S.READY, "gracz sprzed 1.7.846 (godzina gry, brak pliku): bez komunikatu, także po kryjówce")

	DirAccess.remove_absolute(GfxReady.path)
	print("[GFX-READY] %s" % ("PASS" if _fail == 0 else "FAIL (%d)" % _fail))
	quit(1 if _fail > 0 else 0)

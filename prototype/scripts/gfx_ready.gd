extends RefCounted
## Czy karta graficzna tego komputera przygotowała już obraz gry (FIRST_LAUNCH_PLAN.md E2). Pierwsze wczytanie mapy trwa kilka razy dłużej niż
## kolejne, bo sterownik kompiluje shadery i dopiero potem trzyma je we własnej pamięci na dysku. Gracz tego nie wie, więc plansza
## wczytywania mówi to wprost (load_curtain.gd: ramka porady). Tu tylko odpowiedź, czy to ten przypadek.
##
## `user://gfx_ready.cfg` pamięta kartę ze sterownikiem i mapy, które doszły do końca wczytywania; plik jest jeden na komputer, wspólny dla
## wszystkich postaci. Klucz sterownika to UUID pamięci potoków: zmienia się z modelem karty i wersją sterownika, czyli dokładnie wtedy, gdy
## sterownik sam odrzuca stare shadery. Przerwane wczytywanie nic nie zapisuje, więc następne znów pokaże komunikat.
##
## Wersji gry tu nie ma: po aktualizacji z 1.7.831 (15 wersji, w tym inny shader skóry) 1.1 wczytało się w 12,8 s wobec 9 s na gotowej karcie
## i 42 s na nowym komputerze — komunikat „potrwa minutę” po każdej aktualizacji byłby nieprawdą.

enum State { READY, FIRST, DRIVER }     ## gotowa · pierwszy raz na tym komputerze · inna karta albo sterownik niż ostatnio

const HUB := "z1_hub"
const ADOPT_S := 300.0                  ## s gry, od których komputer bez pliku uchodzi za znany (`adopt`)
static var path := "user://gfx_ready.cfg"
static var fake_key := ""               ## testy: klucz karty zamiast prawdziwego (bez okna karty nie ma)

## Karta i sterownik; "" = bez RenderingDevice (headless, tryb zgodności) — tam potoków się nie liczy.
static func key() -> String:
	if fake_key != "":
		return fake_key
	var rd := RenderingServer.get_rendering_device()
	return "%s|%s" % [RenderingServer.get_video_adapter_name(), rd.get_device_pipeline_cache_uuid()] if rd != null else ""

## Misja ma niemal wszystkie materiały gry, kryjówka tylko część: po samej kryjówce pierwsza misja nadal wczytuje się długo, a po
## dowolnej misji reszta map jest już prawie tak szybka jak zwykle.
static func state(map_id: String) -> State:
	var k := key()
	if k == "":
		return State.READY
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return State.FIRST
	if String(cf.get_value("gfx", "key", "")) != k:
		return State.DRIVER
	var maps: Array = cf.get_value("gfx", "maps", [])
	var known := maps.any(func(m) -> bool: return map_id == HUB or String(m) != HUB)
	if known:
		return State.READY
	return State.DRIVER if bool(cf.get_value("gfx", "again", false)) else State.FIRST

## Gracz sprzed 1.7.846 nie ma jeszcze pliku, a kartę ma dawno gotową. Pozna się go po czasie gry jego postaci (suma `play_time`).
static func adopt(play_time: float) -> void:
	var k := key()
	if k == "" or play_time < ADOPT_S or FileAccess.file_exists(path):
		return
	var cf := ConfigFile.new()
	cf.set_value("gfx", "key", k)
	cf.set_value("gfx", "maps", ["*"])
	cf.save(path)

## Mapa doszła do końca wczytywania (view3d.gd `_load_report`).
static func done(map_id: String) -> void:
	var k := key()
	if k == "" or map_id == "":
		return
	var cf := ConfigFile.new()
	cf.load(path)
	var old := String(cf.get_value("gfx", "key", ""))
	var maps: Array = cf.get_value("gfx", "maps", []) if old == k else []
	if maps.has(map_id):
		return
	maps.append(map_id)
	if old != "" and old != k:
		cf.set_value("gfx", "again", true)                     # po samej kryjówce misja dalej mówi o sterowniku, nie o pierwszym uruchomieniu
	cf.set_value("gfx", "key", k)
	cf.set_value("gfx", "maps", maps)
	cf.save(path)

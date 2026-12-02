extends "res://scripts/station.gd"
## Warsztat w kryjówce (znacznik „h"): ława z imadłem, kowadłem i skrzynką na złom. Gdy lokalny gracz stoi przy niej,
## HUD podpowiada [E]; naciśnięcie otwiera panel warsztatu w trybie „bench" (workshop_ui.gd): bronie, części, czyszczenie i zaopatrzenie za złom.

const REACH_X := 44.0
const REACH_Y := 40.0
## Modele 3D stanowiska (view3d.gd, grupa „station_props”; źródła: Meshy — ciężka ława rusznikarza z karabinem w imadle i skrzynkami
## części pod blatem oraz wózek na złom; `tools/prep_items3d.py`): [model z art/items3d/, przesunięcie x w pikselach świata, głębia z w m].
## Na lewo stoi szafka stołu konserwacji (do ok. −26 px), na prawo filar (ok. +30 px). Narzędzia na ścianie zostają w obu wersjach.
const MODELS := [["gunsmith_bench", 8.0, -1.0], ["scrap_bin", 24.0, -0.7]]
const MODEL_CHECK := "res://art/items3d/gunsmith_bench.glb"
## Tablica z narzędziami nad ławą z modeli: w naturalnej wielkości (ok. 1,1 × 0,95 m — źródło ma 30 × 26 px świata) i wyśrodkowana
## nad ławą, dolną krawędzią ok. 35 cm nad blatem (blat 0,99 m) — [skala, x, y stopy w pikselach świata]
const TOOLS_WALL := [0.45, 8.0, -16.5]

var _hd := false

func _init() -> void:
	mode = "bench"
	group = "workshop"
	reach = Vector2(REACH_X, REACH_Y)
	models = MODELS
	work = {"edge": -9.5, "top": 13.1, "front": 4.3, "lean": 22.0}   # miejsce pracy (R2, station.gd `work`) — zmierzone na modelu
	# I2 (WORKSHOP_HANDS_PLAN.md): najazd prawie z góry na filc ławy (blat 1,07 m) — na końcu karta ARMS wchodzi przenikaniem
	# (workshop_ui.gd `_reveal`), a mata podglądu ma kolor filcu i lampy roboczej (gun_stage.gd BENCH_FELT, LAMP_WORK)
	shot = {"eye_h": 2.55, "eye_z": 0.55, "aim_h": 1.07, "aim_v": 0.0, "fov": 46.0, "top": true,
		# montaż w świecie (SERVICE_WORK_PLAN.md E5): karta zjeżdża, kamera schodzi z góry do 3/4 na broń w imadle i filc obok
		"work": {"eye_h": 1.5, "eye_z": 0.55, "fov": 28.0, "aim_h": 1.1, "aim_v": 0.0, "aim_x": -1.5}}
	model_check = MODEL_CHECK
	key_box = Rect2(-22.0, -26.0, 44.0, 26.0)

func _build_props(has_models: bool) -> void:
	if not (Sprites.newitem and ItemsHd.has("workshop")):
		return
	# HD: ława z imadłem, kowadłem i skrzynką na złom (Tripo) oraz narzędzia na ścianie nad nią (młotek, klucz, piła, lampka)
	_hd = true
	if ItemsHd.has("tools_wall"):
		if has_models:
			var tw := ItemsHd.make("tools_wall", self, float(TOOLS_WALL[0]))
			tw.position = Vector2(float(TOOLS_WALL[1]), float(TOOLS_WALL[2]))
		else:
			var tw := ItemsHd.make("tools_wall", self, 0.8)
			tw.position = Vector2(4.4 * 0.8, -26.0)
	if not has_models:
		ItemsHd.make("workshop", self)

## Podpowiedź paska akcji, gdy warsztat jest celem [E] (hud.gd czyta ją od celu arbitra, INTERACT_PLAN.md I2): tekst, postęp, kolor.
func interact_hint(_me: Node2D) -> Dictionary:
	return {"text": tr("[%s]  Workshop  ·  SCRAP %d") % [Actions.key("interact"), Scrap.bank], "col": UiTheme.ACCENT, "station": true}

extends RefCounted
## Czego karta graficzna jeszcze nie zna, gdy schodzi plansza wczytywania: karty stanowisk, strzelnica, krew, wybuch, gasnące podłoże.
## Kolejka (pipe_queue.gd) kompiluje to w tle, zanim gracz tam dojdzie. Bez tego pierwszy taki widok na nowym komputerze zatrzymywał obraz
## na 0,1–4,5 s (pomiar 1.7.1117).
##
## Wszystko, co stoi na mapie od początku (także niewidoczne), kompiluje się pod planszą i tu nie trafia. Nowy efekt albo karta, które
## powstają dopiero w grze, potrzebują wiersza tutaj; pilnuje tego `--contacttest` (scripts/dev/contact_test.gd), a listę braków z dowolnego
## innego testu daje `--pipeguard` (scripts/dev/pipe_guard.gd).
##
## Wiersz (PipeQueue.feed): treść shadera albo wygląd materiału standardowego — przełączniki różne od domyślnych (PipeWarm.look_one). Wersja
## wygaszana (`transparency` węzła > 0) to osobne zamówienie: [co, true]. Materiał z pliku modelu, który gra zasłania swoim, też ma tu wiersz: nikt
## nim nie rysuje, ale wczytanie modelu w tle czeka na wszystkie jego potoki. Kolejność to kolejność kompilacji: najpierw to, do czego gracz ma
## najbliżej i co kosztuje najwięcej.

const PipeWarm := preload("res://scripts/pipe_warm.gd")
const Front3D := preload("res://scripts/front3d.gd")

## Rzeczy z modeli GLB: łup, zaopatrzenie i części, które pojawiają się w grze.
const ITEM := "std cull_mode=2 roughness_texture_channel=1 normal_enabled=1"
const GUN := ITEM + " ao_enabled=1"                                                    ## broń: na ławie, na ziemi, w dłoniach
const CRATE := "std roughness_texture_channel=1 normal_enabled=1"                      ## skrzynka i pudełko amunicji
const ITEMS := [
	ITEM, GUN,
	"std cull_mode=2",
	CRATE,
	"std",
	"std cull_mode=2 roughness_texture_channel=1 emission_enabled=1 normal_enabled=1",                         # kasetka
	"std cull_mode=2 roughness_texture_channel=1 normal_enabled=1 ao_enabled=1 texture_repeat=0",              # ładunek, granat, kości
	"std roughness_texture_channel=1 emission_enabled=1 emission_operator=1 normal_enabled=1",                 # defibrylator, lampa
	"std cull_mode=2 roughness_texture_channel=1 emission_enabled=1 emission_operator=1 normal_enabled=1",     # skaner, ładowarka
	"std vertex_color_use_as_albedo=1",                                                                        # otwarta apteczka
]
const GLOW := "std transparency=1 blend_mode=1 cull_mode=2 shading_mode=0"             ## poświata bez świateł: tania, ok. 0,1 s
const FX := [
	GLOW + " billboard_mode=1",                                                        # kula ognia i błyski
	GLOW + " vertex_color_use_as_albedo=1",                                            # pierścień postępu przy flarze wezwania, łuki
	"std transparency=1 blend_mode=1 shading_mode=0",                                  # fala uderzeniowa wybuchu
	"std transparency=1 shading_mode=0",
	"std transparency=1 cull_mode=2",                                                  # szyba
	"std blend_mode=3 shading_mode=0 uv1_triplanar=1 uv1_world_triplanar=1",           # osmalony wrak beczki
]

## Zamówienia dla mapy `level` (PipeQueue.feed) w chwili zejścia planszy.
static func after_curtain(level: Node) -> Array:
	return hub() if String(level.get("objective")) == "hub" else mission(level)

static func mission(level: Node) -> Array:
	var view := load("res://scripts/view3d.gd") as GDScript                            # bez preload: view3d.gd woła ten skrypt
	var out := ground()
	out.append_array([view.drop_code(true, true), view.blood_code(), view.drop_code(false, true), view.drop_code(true, false)])
	out.append_array(FX)
	out.append((load("res://scripts/damage_mask.gd") as GDScript).OVERLAY_SHADER)      # plamy po kulach na drzwiach i przegrodach
	out.append("std transparency=2 alpha_antialiasing_mode=1 cull_mode=2 roughness_texture_channel=1 normal_enabled=1 texture_filter=5")      # paprocie pierwszego planu
	if String(level.get("map_id")) == "z1_b1":
		out.append("std transparency=1 blend_mode=1 cull_mode=2 no_depth_test=1 shading_mode=0 vertex_color_use_as_albedo=1")      # znacznik plucia Pijawki
	out.append_array(ITEMS)
	return out

## Podłoże pierwszego planu gaśnie przezroczystością, gdy gracz schodzi pod powierzchnię: 2 s na każdy z trzech materiałów.
static func ground() -> Array:
	var out := []
	for n: GeometryInstance3D in Front3D.ground_fading():
		for m in PipeWarm.materials(n):
			if not out.has([m, true]):
				out.append([m, true])
	return out

## Kryjówka: ława i jej karty, prasa, laboratorium, potem strzelnica.
static func hub() -> Array:
	var shape := load("res://scripts/gun_shape.gd") as GDScript
	var clean := load("res://scripts/clean_job.gd") as GDScript
	var strip := load("res://scripts/strip_view.gd") as GDScript
	var out := [
		GUN, shape.GLOW_SHADER, clean.DIRT_SHADER,                                     # broń w imadle i na płótnie: poświata części, brud
		[ITEM, true], ["std", true], [CRATE, true], [GUN, true],                       # przygaszone, zanim się je zamówi: pudełko na prasie, część w laboratorium
		"std cull_mode=2 vertex_color_use_as_albedo=1",                                # broń rozłożona na części: materiał z pliku modelu, na który czeka wczytanie
		strip.STEEL_SHADER, strip.SOOT_SHADER, strip.SHEET_SHADER, clean.OIL_SHADER,
		(load("res://scripts/strip_blade.gd") as GDScript).SHADER, (load("res://scripts/strip_tip.gd") as GDScript).TIP_SHADER,      # maczeta i kilof
		"std transparency=1 emission_enabled=1",                                       # laboratorium
		"std blend_mode=3 shading_mode=0",
	]
	out.append_array(range3d())
	out.append_array(ITEMS)
	out.append_array(FX)
	return out

## Strzelnica (range3d/range_view.gd): cały tunel powstaje przy wejściu.
static func range3d() -> Array:
	var dress := load("res://scripts/range3d/range_dress.gd") as GDScript
	var fx := load("res://scripts/range3d/range_fx.gd") as GDScript
	return [
		dress.SHELL, dress.STRIP_SHADER,
		"std vertex_color_use_as_albedo=1 roughness_texture_channel=1 normal_enabled=1 ao_enabled=1 texture_filter=5",
		"std roughness_texture_channel=1 normal_enabled=1 ao_enabled=1 uv1_triplanar=1 uv1_world_triplanar=1 texture_filter=5",
		"std vertex_color_use_as_albedo=1 texture_filter=5",
		"std vertex_color_use_as_albedo=1 emission_enabled=1 texture_filter=5",
		"std normal_enabled=1 texture_filter=5",                                       # tarcze
		label_shaded, fx.SMOKE_SHADER, fx.FLAME_SHADER, fx.PUFF_SHADER,
		(load("res://scripts/range3d/range_locker.gd") as GDScript).KEY_SHADER, (load("res://scripts/range3d/range_special.gd") as GDScript).JET_SHADER,
		"std transparency=1 blend_mode=1 shading_mode=0 emission_enabled=1",           # promień, żar rakiety
		"std transparency=1 blend_mode=1 shading_mode=0 billboard_mode=1",             # iskry trafień
		GLOW + " vertex_color_use_as_albedo=1 billboard_mode=3",
	]

## Zamówienia mapy, które są węzłem z funkcji: spis (pipe_book.gd) zna tylko treści shaderów i wyglądy materiałów.
static func nodes(map_id: String) -> Array:
	return [label_shaded] if map_id == "z1_hub" else []

## Napis oświetlany lampami, czytelny pod kątem (range_dress.gd `text`): materiał napisu buduje sam silnik.
static func label_shaded() -> Label3D:
	var l := Label3D.new()
	l.text = "87"
	l.shaded = true
	l.double_sided = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return l

## Shadery interfejsu (2D). Kompilują się dopiero przy pierwszym rysowaniu, więc pod planszą stoją przez chwilę jako kropki 1 × 1 px.
static func canvas(hub_map: bool) -> Array[String]:
	var out: Array[String] = [(load("res://scripts/notify_icons.gd") as GDScript).SHADER]                 # grafika komunikatu
	if hub_map:
		out.append((load("res://scripts/weapon_inspect.gd") as GDScript).BLUR_SHADER)                     # tło oględzin broni
		out.append((load("res://scripts/range3d/range_optic.gd") as GDScript).SHADER)                     # celownik optyczny na strzelnicy
	return out

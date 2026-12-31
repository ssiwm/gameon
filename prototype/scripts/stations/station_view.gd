extends RefCounted
## Podstawa widoków stanowisk (bench_view, supply_view, lab_view, service_view, locker_view, dev_board) i efektów karty (card_fx): `ui` to panel
## stanowisk, który trzyma stan i kontrolki wspólnej karty. Panel woła widok przez `_v_bench`, `_v_supply`…, a widok drugi widok przez `ui._v_…`.
## Typ `ui` pozwala sprawdzić nazwy pól i funkcji panelu bez uruchamiania gry (tools/test_static_names.gd).

const WorkshopUi := preload("res://scripts/workshop_ui.gd")
const WeaponDefinition := preload("res://scripts/weapon_def.gd")

## Broń i opcja pod kursorem kartki broni (bench_view.gd `_pick`): co gracz ma teraz i co będzie miał po zatwierdzeniu opcji.
class GunPick:
	var w := -1
	var key := ""
	var cur: WeaponDefinition            ## broń z moimi częściami i nabojem
	var preview: WeaponDefinition        ## ta sama broń po zatwierdzeniu opcji; null — nic się nie zmienia
	var wc: Node                         ## kontroler broni gracza (weapon_controller.gd) albo null
	var unlocked := false                ## drużyna ma tę broń
	var ops: Array = []                  ## opcje broni na tym stanowisku (`_options`)
	var slot := ""                       ## opcja pod kursorem: gniazdo części, "service" — czynność, "preset" — zestaw, "" — nic nie wybrano
	var id := ""                         ## część ("" — fabryczna), czynność albo zestaw
	var build := -1                      ## zalecany zestaw (`build_index`); -1 — inna opcja
	## Opcja to część do kupienia i zamontowania — nie fabryczna, nie zestaw i nie czynność.
	func is_part() -> bool:
		return id != "" and slot != "preset" and slot != "service"

var ui: WorkshopUi

func _init(panel: WorkshopUi) -> void:
	ui = panel

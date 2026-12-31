extends RefCounted
## Podstawa widoków stanowisk (bench_view, supply_view, lab_view, service_view, locker_view, dev_board) i efektów karty (card_fx): `ui` to panel
## stanowisk, który trzyma stan i kontrolki wspólnej karty. Panel woła widok przez `_v_bench`, `_v_supply`…, a widok drugi widok przez `ui._v_…`.
## Typ `ui` pozwala sprawdzić nazwy pól i funkcji panelu bez uruchamiania gry (tools/test_static_names.gd).

const WorkshopUi := preload("res://scripts/workshop_ui.gd")

var ui: WorkshopUi

func _init(panel: WorkshopUi) -> void:
	ui = panel

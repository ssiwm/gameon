extends RefCounted
## Wiersze listy używane ponownie. Krok kursora na karcie zmieniał kilka napisów, a zwalniał i budował od nowa wszystkie wiersze: kilkadziesiąt
## węzłów z nadpisaniami motywu i pełny układ karty co krok. Lista ma zawsze tyle dzieci, ile pokazuje; wiersz zdjęty z niej czeka poza
## drzewem na następne użycie.
##
## `begin()`, potem `take(rodzaj, budowa)` dla każdego wiersza po kolei, na końcu `end()`. Wołający ustawia w wierszu WSZYSTKO, co zależy od
## danych, bo pokazywał on przed chwilą co innego; sygnały podłącza raz, w `budowa`, i czyta numer z metadanych wiersza.

const KIND := &"row_kind"

var _host: Node
var _spare := {}                             ## rodzaj → wiersze poza drzewem
var _at := 0

func _init(host: Node) -> void:
	_host = host

func begin() -> void:
	_at = 0

## Następny wiersz listy, rodzaju `kind`; nowy z `make` dopiero, gdy nie ma żadnego wolnego.
func take(kind: StringName, make: Callable) -> Control:
	var at := _at
	_at += 1
	for i in range(at, _host.get_child_count()):
		if _host.get_child(i).get_meta(KIND, &"") == kind:
			for j in range(i - 1, at - 1, -1):               # po drodze wiersze, których w tym miejscu już nie ma
				_put_away(_host.get_child(j))
			return _host.get_child(at)
	var free: Array = _spare.get(kind, [])
	var row: Control
	if free.is_empty():
		row = make.call()
		row.set_meta(KIND, kind)
	else:
		row = free.pop_back()
	_host.add_child(row)
	_host.move_child(row, at)
	return row

func end() -> void:
	for i in range(_host.get_child_count() - 1, _at - 1, -1):
		_put_away(_host.get_child(i))

func _put_away(row: Node) -> void:
	_host.remove_child(row)
	var kind: StringName = row.get_meta(KIND, &"")
	if not _spare.has(kind):
		_spare[kind] = []
	_spare[kind].append(row)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:                       # wiersze poza drzewem nie giną razem z kartą
		for rows: Array in _spare.values():
			for row in rows:
				if is_instance_valid(row):
					row.free()

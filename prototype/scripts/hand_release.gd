extends RefCounted
## Przedmiot w dłoni a przedmiot w świecie. Serwer stawia granat, flarę i minę w chwili naciśnięcia klawisza, a postać wypuszcza je z dłoni
## dopiero po zamachu albo pochyleniu. Do tej chwili przedmiot w świecie jest niewidoczny (`held`) — sam obraz: lot, zapalnik i uzbrojenie
## liczą się od razu. Bez tego gracz widziałby dwa naraz.

const THROW := 0.50              ## faza `Char3D.throw_t`, w której dłoń puszcza rzucany przedmiot
const PLACE := 0.68              ## faza `Char3D.place_t`, w której dłoń puszcza podkładany
const WINDUP_S := 0.12           ## s: zamach przed wypuszczeniem — krótki, bo przedmiot już leci
const THROW_S := 0.48            ## s: tempo fazy po wypuszczeniu (cały ruch przy stałym tempie)
const PLACE_S := 0.68            ## s: całe podkładanie
const FLARE_REACH := 80.0        ## px: tak blisko startu flary szukamy rzucającego (flara nie niesie jego numeru)

## Następna faza rzutu (−1 = koniec).
static func throw_step(t: float, delta: float) -> float:
	var n := t + delta * (THROW / WINDUP_S if t < THROW else 1.0 / THROW_S)
	return n if n < 1.0 else -1.0

## Kto trzyma `item`: gracz `shooter`, a dla flary (`shooter` = 0) najbliższy w trakcie zamachu z flarą. Brak → null.
static func thrower(item: Node2D, shooter := 0) -> Node2D:
	var best: Node2D = null
	var best_d := FLARE_REACH
	for p in item.get_tree().get_nodes_in_group("players"):
		var c3 = p.get("c3d")
		if c3 == null or not is_instance_valid(c3):
			continue
		if shooter != 0:
			if int(p.get("player_id")) == shooter:
				return p
			continue
		var d := (p as Node2D).global_position.distance_to(item.global_position)
		if d < best_d and float(c3.throw_t) >= 0.0 and String(c3.throw_prop) == "flare":
			best_d = d
			best = p
	return best

## Czy `who` ma jeszcze rzucany (`place` = false) albo podkładany przedmiot w dłoni.
static func held(who, place := false) -> bool:
	if who == null or not is_instance_valid(who):
		return false
	var c3 = who.get("c3d")
	if c3 == null or not is_instance_valid(c3):
		return false
	var t: float = c3.place_t if place else c3.throw_t
	return t >= 0.0 and t < (PLACE if place else THROW)

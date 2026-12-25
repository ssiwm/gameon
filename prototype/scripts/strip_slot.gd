extends RefCounted
## Wymiana części w gnieździe innym niż lufa w widoku rozłożonej broni (STRIP_VIEW_PLAN.md E5): magazynek, urządzenie wylotowe, kolba, celownik.
## Broń zostaje złożona, kadr stoi przy gnieździe. Stara część luzuje się (`out` — wkręty i to, co ją trzyma), wychodzi z gniazda swoją drogą
## i odkłada się na bok, nowa przyjeżdża obok, przez chwilę widać obie, potem nowa wchodzi tą samą drogą z powrotem.
## Ruch jest funkcją fazy montażu; różnice między broniami są w układzie (`swaps` w `gunstrip_<klucz>.json`):
## - `dir` [mm] — droga wprost z gniazda; `old`, `new` — miejsca odłożenia; `gone`, `come` — dokąd stara schodzi z kadru i skąd wjeżdża nowa;
## - `rock` [x, y, stopnie] — magazynek kołysze się wokół przedniego zaczepu; `turn` — obroty na gwincie wokół osi lufy;
## - `axis` — wysokość osi gwintu, gdy to nie oś lufy;
## - `out` {część: [dx, dy]} — wkręty, stopka i kołki: schodzą przed częścią i wracają po niej;
##   Trzecia liczba to kolejność (pokrywa przed zamkiem, przy składaniu odwrotnie), czwarta — wysunięcie do kamery (bęben granatnika);
## - `row` {część: [dx, dy, kolejność]} — komplet jednakowych sztuk (uzwojenia, granaty): odkładają się w rzędzie od `old` / `new` (tu: środek pierwszej);
## - `over` — łuk do kamery w drodze między gniazdem a odkładem: sztuka mija bęben, zamiast przez niego przejść;
## - `clear` — sztuki nawleczone na rurę zjeżdżają aż do tego x; `yaw`, `tilt` — obrót odłożonej części do kamery;
## - `by` {moduł: układ} — moduły jednego gniazda, które siedzą w różnych miejscach broni; `both` — kadr zmiany jednego na drugi;
## - `inside` — to, co siedzi wewnątrz części w obu wariantach (bateria i lampa noktowizora): niewidoczne przez całą wymianę.

## Kiedy co się rusza: [początek, koniec] fazy montażu.
const T := {"out": [0.02, 0.13], "rock": [0.07, 0.17], "dir": [0.13, 0.27], "side": [0.24, 0.40], "gone": [0.55, 0.69],
	"come": [0.27, 0.45], "back": [0.53, 0.67], "seat": [0.64, 0.79], "shut": [0.76, 0.86], "in": [0.85, 0.96]}
## Broń bez fabrycznej części w tym gnieździe (tłumik P-83): nowa rusza od razu, a sama zdejmowana leży dłużej.
const T_ALONE := {"come": [0.02, 0.20], "back": [0.54, 0.68], "seat": [0.64, 0.80], "gone": [0.66, 0.84]}
## Moduł w środku broni: dłużej się otwiera i zamyka, sama zamiana jest krótsza.
const T_OPEN := {"out": [0.02, 0.21], "dir": [0.19, 0.30], "side": [0.27, 0.39], "gone": [0.56, 0.66], "come": [0.27, 0.41],
	"back": [0.55, 0.64], "seat": [0.62, 0.72], "shut": [0.74, 0.96], "in": [0.74, 0.96]}
## Komplet sztuk: czasy pierwszej, kolejne o ROW_STEP później.
const T_ROW := {"out": [0.02, 0.11], "dir": [0.09, 0.165], "side": [0.15, 0.235], "gone": [0.56, 0.67], "come": [0.36, 0.47],
	"back": [0.525, 0.595], "seat": [0.565, 0.645], "shut": [0.84, 0.97], "in": [0.84, 0.97]}
const ROW_STEP := 0.03
const LIFT := 45.0                            ## mm — odłożona część jest bliżej kamery niż broń, więc jej nie przecina
const KINDS := ["drop", "thread", "draw", "rail", "open", "row"]
## Dźwięki przy fazie montażu (te same klucze co ława, mount_job.gd)
const SOUNDS := {"drop": [[0.05, "mech_mag_release", 2, -8.0], [0.17, "mech_mag_out", 2, -8.0], [0.40, "strip_click", 8, -10.0], [0.85, "mech_mag_in", 3, -5.0]],
	"thread": [[0.03, "thread_turn", 2, -5.0], [0.12, "thread_turn", 2, -5.0], [0.19, "thread_turn", 2, -6.0], [0.40, "strip_click", 8, -9.0], [0.66, "thread_turn", 2, -6.0],
	[0.74, "thread_turn", 2, -5.0], [0.90, "strip_click", 8, -5.0]],
	"draw": [[0.03, "thread_turn", 2, -5.0], [0.09, "thread_turn", 2, -6.0], [0.15, "pin_punch", 3, -5.0], [0.40, "strip_click", 8, -8.0], [0.77, "pin_punch", 3, -4.0],
	[0.86, "thread_turn", 2, -6.0], [0.92, "thread_turn", 2, -5.0]],
	"rail": [[0.03, "lever_clamp", 2, -5.0], [0.40, "strip_click", 8, -9.0], [0.78, "strip_click", 8, -8.0], [0.88, "lever_clamp", 2, -4.0]],
	"open": [[0.03, "pin_punch", 3, -5.0], [0.12, "lever_clamp", 2, -6.0], [0.24, "strip_click", 8, -8.0], [0.40, "strip_click", 8, -10.0], [0.69, "strip_click", 8, -5.0],
	[0.80, "lever_clamp", 2, -5.0], [0.93, "pin_punch", 3, -4.0]],
	"row": [[0.03, "lever_clamp", 2, -5.0], [0.15, "strip_click", 8, -8.0], [0.20, "strip_click", 8, -9.0], [0.25, "strip_click", 8, -9.0], [0.30, "strip_click", 8, -10.0],
	[0.66, "strip_click", 8, -7.0], [0.71, "strip_click", 8, -7.0], [0.76, "strip_click", 8, -7.0], [0.80, "strip_click", 8, -6.0], [0.92, "lever_clamp", 2, -4.0]]}

static func _vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), 0.0)

## Miejsce części w fazie `f`: [środek (mm), odłożenie w kadrze 0..1, obrót, widoczna]. `mm` — miejsce w złożonej broni, `side` — −1 stara, 1 nowa,
## 0 — zostaje w broni; `alone` — nie ma drugiej części; `loose` — jej przesunięcie z `out`; `row` — jej miejsce w komplecie; `ss` — wygładzony odcinek fazy (przy „Ogranicz efekty” skokowy).
static func pose(sw: Dictionary, mm: Vector3, side: int, loose: Array, row: Array, alone: bool, ss: Callable) -> Array:
	var kind := String(sw["kind"])
	var tm: Dictionary = T_OPEN if kind == "open" else T_ROW if kind == "row" else T
	var at := func(k: String, late := 0.0) -> float:
		var t: Array = T_ALONE.get(k, tm[k]) if alone else tm[k]
		return ss.call(float(t[0]) + late, float(t[1]) + late)
	var steps := float(sw.get("steps", 1))
	var first := float(loose[2]) if loose.size() > 2 else 0.0
	var step := func(k: String, i: float) -> float:              # i-ty z kroków, które zachodzą na siebie w połowie
		var one := (float(tm[k][1]) - float(tm[k][0])) / (1.0 + 0.5 * (steps - 1.0))
		var a := float(tm[k][0]) + one * 0.5 * i
		return ss.call(a, a + one)
	var freed := float(step.call("out", first))
	var shut := float(step.call("in", steps - 1.0 - first))
	if side == 0:
		return [mm + _pulled(loose, freed * (1.0 - shut)), freed * (1.0 - shut), Basis.IDENTITY, true]
	var out := _pulled(loose, 1.0)
	var late := ROW_STEP * float(row[2]) if not row.is_empty() else 0.0
	if side > 0 and not row.is_empty() and sw.has("clear"):      # na rurę wraca najpierw ta najbliżej zamka
		late = ROW_STEP * (float(sw["row"].size()) - 1.0) - late
	var along: float                                             # 1 — wyszła z gniazda na całe `dir`
	var away: float                                              # 1 — odłożona na bok
	var rocked: float
	var off: Vector3
	var here: float                                              # 1 — cała w kadrze (podpis znika razem z odjeżdżającą częścią)
	if side < 0:
		along = at.call("dir", late)
		away = at.call("side", late)
		here = 1.0 - float(at.call("gone"))
		rocked = (float(at.call("rock")) if sw.has("rock") else 0.0) * (1.0 - away)
		off = _pulled(loose, freed) + _vec(sw.get("gone", [0.0, -420.0])) * (1.0 - here)
	else:
		along = 1.0 - float(at.call("seat", late))
		away = 1.0 - float(at.call("back", late))
		here = at.call("come")
		rocked = (1.0 - float(at.call("shut"))) * (1.0 - away)
		off = _pulled(loose, 1.0 - shut) + _vec(sw.get("come", [760.0, 0.0])) * (1.0 - here)
	var dir := _vec(sw["dir"])
	if sw.has("clear"):
		dir.x = float(sw["clear"]) - mm.x
	var rest := _vec(sw["old"] if side < 0 else sw["new"])
	if not row.is_empty():
		rest += _vec(row) - mm - Vector3(out.x, out.y, 0.0)
	off += (dir * along).lerp(rest, away) + Vector3(0.0, 0.0, LIFT * away + float(sw.get("over", 0.0)) * smoothstep(0.0, 0.2, away) * (1.0 - smoothstep(0.8, 1.0, away)))
	var q := Basis.IDENTITY
	var arm := Vector3.ZERO
	if sw.has("rock"):
		q = Basis(Vector3.BACK, deg_to_rad(float(sw["rock"][2])) * rocked)
		arm = mm - _vec(sw["rock"])
	elif sw.has("turn"):                                         # gwint: obroty kończą się, zanim część zsunie się z końca lufy
		q = Basis(Vector3.RIGHT, -TAU * float(sw["turn"]) * minf(1.0, along * 1.6))
		arm = Vector3(0.0, mm.y - float(sw.get("axis", 0.0)), mm.z)
	elif sw.has("yaw") or sw.has("tilt"):                        # pierścień i pętla z boku są tylko kreską
		q = Basis(Vector3.UP, deg_to_rad(float(sw.get("yaw", 0.0))) * away) * Basis(Vector3.RIGHT, deg_to_rad(float(sw.get("tilt", 0.0))) * away)
	return [mm + off + q * arm - arm, away * here, q, here > 0.0]

## Przesunięcie z `out` przy odejściu `w` 0..1. Wysuwane do kamery najpierw wychodzi spomiędzy sąsiadów, potem zjeżdża na bok.
static func _pulled(loose: Array, w: float) -> Vector3:
	if loose.size() < 4:
		return _vec(loose) * w
	var v := _vec(loose) * smoothstep(0.35, 1.0, w)
	v.z = float(loose[3]) * smoothstep(0.0, 0.6, w)
	return v

extends RefCounted
## Wymiana części w gnieździe innym niż lufa w widoku rozłożonej broni (STRIP_VIEW_PLAN.md E5): magazynek, urządzenie wylotowe, kolba, celownik.
## Broń zostaje złożona, kadr stoi przy gnieździe. Stara część luzuje się (`out` — wkręty i to, co ją trzyma), wychodzi z gniazda swoją drogą
## i odkłada się na bok, nowa przyjeżdża obok, przez chwilę widać obie, potem nowa wchodzi tą samą drogą z powrotem.
## Ruch jest funkcją fazy montażu; różnice między broniami są w układzie (`swaps` w `gunstrip_<klucz>.json`):
## - `dir` [mm] — droga wprost z gniazda; `old`, `new` — miejsca odłożenia; `gone`, `come` — dokąd stara schodzi z kadru i skąd wjeżdża nowa;
## - `rock` [x, y, stopnie] — magazynek kołysze się wokół przedniego zaczepu; `turn` — obroty na gwincie wokół osi lufy;
## - `out` {część: [dx, dy]} — wkręty, stopka i kołki: schodzą przed częścią i wracają po niej.

## Kiedy co się rusza: [początek, koniec] fazy montażu.
const T := {"out": [0.02, 0.13], "rock": [0.07, 0.17], "dir": [0.13, 0.27], "side": [0.24, 0.40], "gone": [0.55, 0.69],
	"come": [0.27, 0.45], "back": [0.53, 0.67], "seat": [0.64, 0.79], "shut": [0.76, 0.86], "in": [0.85, 0.96]}
const LIFT := 45.0                            ## mm — odłożona część jest bliżej kamery niż broń, więc jej nie przecina
const KINDS := ["drop", "thread", "draw", "rail"]
## Dźwięki przy fazie montażu (te same klucze co ława, mount_job.gd)
const SOUNDS := {"drop": [[0.05, "mech_mag_release", 2, -8.0], [0.17, "mech_mag_out", 2, -8.0], [0.40, "strip_click", 8, -10.0], [0.85, "mech_mag_in", 3, -5.0]],
	"thread": [[0.03, "thread_turn", 2, -5.0], [0.12, "thread_turn", 2, -5.0], [0.19, "thread_turn", 2, -6.0], [0.40, "strip_click", 8, -9.0], [0.66, "thread_turn", 2, -6.0],
	[0.74, "thread_turn", 2, -5.0], [0.90, "strip_click", 8, -5.0]],
	"draw": [[0.03, "thread_turn", 2, -5.0], [0.09, "thread_turn", 2, -6.0], [0.15, "pin_punch", 3, -5.0], [0.40, "strip_click", 8, -8.0], [0.77, "pin_punch", 3, -4.0],
	[0.86, "thread_turn", 2, -6.0], [0.92, "thread_turn", 2, -5.0]],
	"rail": [[0.03, "lever_clamp", 2, -5.0], [0.40, "strip_click", 8, -9.0], [0.78, "strip_click", 8, -8.0], [0.88, "lever_clamp", 2, -4.0]]}

static func _vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), 0.0)

## Miejsce części w fazie `f`: [środek (mm), odłożenie 0..1, obrót, widoczna]. `mm` — miejsce w złożonej broni, `side` — −1 stara, 1 nowa,
## 0 — zostaje w broni; `loose` — jej przesunięcie z `out`; `ss` — wygładzony odcinek fazy (przy „Ogranicz efekty” skokowy).
static func pose(sw: Dictionary, mm: Vector3, side: int, loose: Array, ss: Callable) -> Array:
	var at := func(k: String) -> float: return ss.call(float(T[k][0]), float(T[k][1]))
	var freed := float(at.call("out"))
	var shut := float(at.call("in"))
	var out := _vec(loose)
	if side == 0:
		return [mm + out * freed * (1.0 - shut), 0.0, Basis.IDENTITY, true]
	var along: float                                             # 1 — wyszła z gniazda na całe `dir`
	var away: float                                              # 1 — odłożona na bok
	var rocked: float
	var off: Vector3
	var seen: bool
	if side < 0:
		along = at.call("dir")
		away = at.call("side")
		rocked = float(at.call("rock")) * (1.0 - away)
		off = out * freed + _vec(sw.get("gone", [0.0, -420.0])) * float(at.call("gone"))
		seen = float(at.call("gone")) < 1.0
	else:
		along = 1.0 - float(at.call("seat"))
		away = 1.0 - float(at.call("back"))
		rocked = (1.0 - float(at.call("shut"))) * (1.0 - away)
		off = out * (1.0 - shut) + _vec(sw.get("come", [760.0, 0.0])) * (1.0 - float(at.call("come")))
		seen = float(at.call("come")) > 0.0
	var dir := _vec(sw["dir"])
	var rest := _vec(sw["old"] if side < 0 else sw["new"])
	off += (dir * along).lerp(rest, away) + Vector3(0.0, 0.0, LIFT * away)
	var q := Basis.IDENTITY
	var arm := Vector3.ZERO
	if sw.has("rock"):
		q = Basis(Vector3.BACK, deg_to_rad(float(sw["rock"][2])) * rocked)
		arm = mm - _vec(sw["rock"])
	elif sw.has("turn"):                                         # gwint: obroty kończą się, zanim część zsunie się z końca lufy
		q = Basis(Vector3.RIGHT, -TAU * float(sw["turn"]) * minf(1.0, along * 1.6))
		arm = Vector3(0.0, mm.y, mm.z)
	return [mm + off + q * arm - arm, away, q, seen]

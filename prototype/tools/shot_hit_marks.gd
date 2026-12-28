extends SceneTree
## Arkusz zrzutów znaku kierunku trafienia (hit_marks.gd): prawdziwe trafienia z ośmiu stron, kadr wokół postaci. Dwa górne rzędy to lekki cios
## (pół serca) z bliska przy postaci zwróconej w prawo, dwa dolne — mocny cios (dwa serca) spoza kadru przy postaci zwróconej w lewo. W każdej
## parze rzędów kolejno: z prawej, prawy dół, z dołu, lewy dół, z lewej, lewa góra, z góry, prawa góra.
## Okno, override.cfg z QA (nic nie zapisuje w ustawieniach):
##
##   godot --path prototype --resolution 1600x900 -s tools/shot_hit_marks.gd -- --host --nobot --mission=z1_m1 --out=C:/tmp/hit_marks.png
##
## `--at=X,Y` — miejsce postaci w px mapy (np. jasne tło), `--ui=0..2` — „HUD size”, `--camidx=0..2` — zbliżenie kamery, `--after=0.25` — ile s po
## ciosie zrobić zrzut, `--calm` — „Reduce flashes & shake”, `--marksonly` — sam znak, bez ciosu (bez krwi, błysku i wstrząsu).
const HitDir := preload("res://scripts/hit_dir.gd")
const TILE := 480                          ## px okna: bok kadru
const COLS := 4

var _out := "hit_marks.png"
var _at := Vector2.INF
var _after := 0.25
var _marks_only := false
var _p: Node2D
var _marks: CanvasLayer

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.get_slice("=", 1)
		elif a.begins_with("--at="):
			_at = Vector2(float(a.get_slice("=", 1).get_slice(",", 0)), float(a.get_slice("=", 1).get_slice(",", 1)))
		elif a.begins_with("--after="):
			_after = float(a.get_slice("=", 1))
	_marks_only = "--marksonly" in OS.get_cmdline_user_args()
	var m := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	current_scene = m
	_run()

func _run() -> void:
	var v3: Node
	for i in 120:                                                    # mapa i widok 3D wstają pod planszą: do 60 s
		await create_timer(0.5).timeout
		v3 = current_scene.get_node_or_null("View3D")
		_marks = get_first_node_in_group("hit_marks")
		for q in get_nodes_in_group("players"):
			if not q.is_bot and q.is_multiplayer_authority():
				_p = q
		if v3 != null and _p != null and not bool(v3.call("curtain_visible")):
			break
	if v3 == null or _p == null or _marks == null:
		push_error("[HIT-SHOT] brak widoku 3D, gracza albo warstwy znaków")
		quit(1)
		return
	var st := root.get_node("Settings")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ui="):
			st.set("ui_idx", clampi(int(a.get_slice("=", 1)), 0, 2))
		elif a == "--calm":
			st.set("reduce_fx", true)
	st.emit_signal("changed")
	for e in get_nodes_in_group("enemies"):
		e.queue_free()
	if _at.is_finite():
		_p.global_position = _at
		_p.set("velocity", Vector2.ZERO)
	await create_timer(2.0).timeout                                  # kamera i światło dochodzą do siebie
	var sheet: Image
	for row in 2:
		var side := 1.0 if row == 0 else -1.0
		for i in 8:
			_p.set("aim_dir", Vector2(side, 0.0))
			_p.set("_facing", side)
			_p.set("hp", _p.call("max_hp"))
			_p.set("chip", 0.0)
			_p.set("_invuln", 0.0)
			_marks.call("clear")
			var from := _p.global_position + Vector2.from_angle(TAU * float(i) / 8.0) * (30.0 if row == 0 else 600.0)
			if _marks_only:
				_marks.call("add", HitDir.from_feet(_p, from), 0.17 if row == 0 else 0.67)
			elif row == 0:
				_p.call("deliver_chip", 0.5, from, "boulder")
			else:
				_p.call("deliver_hit", 2, from, "trzosek")
			await create_timer(_after).timeout
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			if sheet == null:
				sheet = Image.create_empty(TILE * COLS, TILE * 4, false, img.get_format())
			var c := (_marks.call("center", _p) as Vector2) / root.get_visible_rect().size * Vector2(img.get_size())
			var cut := Rect2i(Vector2i(c) - Vector2i(TILE, TILE) / 2, Vector2i(TILE, TILE))
			sheet.blit_rect(img, cut, Vector2i(i % COLS, row * 2 + i / COLS) * TILE)
			await create_timer(1.2).timeout                          # wstrząs i krew poprzedniego ciosu
	sheet.save_png(_out)
	print("[HIT-SHOT] %s %s" % [_out, sheet.get_size()])
	root.get_node("Audio").call("quit_game")

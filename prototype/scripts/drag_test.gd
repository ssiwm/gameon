extends "res://scripts/stalker_test.gd"
## Porwanie przez Żercę w obrazie (przegląd animacji 2026-12-08, P4; player.gd `_drag_*`, enemy3d.gd `_dragging`):
##
##   godot --headless --path . -- --host --nobot --mission=z1_m1 --dragtest --autoquit=40
##
## Leżący gracz na płaskim gruncie 1.1, Żerca go porywa (enemy_devourer.gd `_take`) i ciągnie 300 px do legowiska; potem ginie i puszcza.
## 1. Symulacja bez zmian: ofiara w pozycji Żercy −4 px (to rozstrzyga serwer), zabrana.
## 2. Obraz ofiary (`view_pos`): leży za Żercą względem kierunku ciągnięcia (DRAG_GAP_PX), stopami do niego (`_facing`), i jedzie
##    płynnie razem z Żercą — bez skoków co paczkę `deliver_take` (0,05 s).
## 3. Po śmierci Żercy obraz wraca do pozycji z symulacji płynnie, bez skoku.
## W oknie z `--dragshots=KATALOG` (override.cfg QA): zrzuty drag_0..3.png w trakcie ciągnięcia.

const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const Defs := preload("res://scripts/enemy_defs.gd")
const SmoothPos := preload("res://scripts/smooth_pos.gd")

func check(label: String, ok: bool) -> void:
	total += 1
	if not ok:
		failed += 1
	print("[DRAG-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])

func info(label: String) -> void:
	print("[DRAG-TEST] INFO  %s" % label)

func _finish() -> void:
	print("[DRAG-TEST] ==== %s (%d/%d) ====" % ["PASS" if failed == 0 else "FAIL", total - failed, total])
	Audio.quit_game(1 if failed > 0 else 0)

func run(m: Node2D) -> void:
	main = m
	level = m.level
	for _i in 40:
		await get_tree().create_timer(0.1).timeout
		player = m.get_node("Players").get_node_or_null("1")
		if player != null:
			break
	await get_tree().create_timer(0.5).timeout
	check("mapa ma gracza", player != null)
	if player == null:
		_finish()
		return
	stalker = level.get_node_or_null("Stalker")
	_isolate()
	if stalker != null:
		stalker.queue_free()
	var ground := _longest_run(["dirt", "concrete"])
	check("płaski grunt na 1.1 (%d kafli)" % int(ground.get("len", 0)), int(ground.get("len", 0)) >= 30)
	if ground.is_empty():
		_finish()
		return
	await _drag(ground)
	_finish()

func _drag(ground: Dictionary) -> void:
	var a: Vector2 = ground["a"]
	_place_player(a + Vector2(80.0, 0.0))
	await _frames(1.0)
	if _shot_dir() != "":
		await _view_ready()
	player._go_down()
	player.bleed_left = 60.0
	await _frames(1.5)
	var z := ENEMY_SCENE.instantiate() as CharacterBody2D
	z.kind = "zerca"
	level.add_child(z)
	z.global_position = player.global_position + Vector2(-12.0, 0.0)
	z._home = z.global_position
	z._remote_pos = z.global_position
	z._phys_x = z.global_position.x
	z._last_x = z.global_position.x
	await _frames(0.3)
	if _shot_dir() != "":
		await _frames(2.0)                                 # model Żercy wczytuje się w tle
	z.active = true
	z._beh._take(player, Defs.DEFS["zerca"]["devour"])
	z._beh.lair = player.global_position + Vector2(300.0, 0.0)
	var dir := _shot_dir()
	var shots := [0.5, 1.2, 2.0, 2.8]
	var gap_min := INF
	var gap_max := -INF
	var face_ok := true
	var sim_ok := true
	var t := 0.0
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	while t < 3.2:
		await get_tree().process_frame
		var fdt := get_process_delta_time()
		t += fdt
		var v: Vector2 = player.view_pos()
		if t > 0.8:
			var zb := z.get_node("Body") as Node2D                     # model 3D Żercy stoi tam, gdzie go widać: między krokami fizyki
			var gap := (SmoothPos.of(zb).x - v.x) * signf(z._facing)
			gap_min = minf(gap_min, gap)
			gap_max = maxf(gap_max, gap)
			face_ok = face_ok and player.drag_face() == signf(z._facing)
			sim_ok = sim_ok and player.taken and player.global_position.distance_to(z.global_position + Vector2(0.0, -4.0)) < 6.0
		if dir != "" and not shots.is_empty() and t >= float(shots[0]):
			DirAccess.make_dir_recursive_absolute(dir)
			var path := dir.path_join("drag_%d.png" % (4 - shots.size()))
			get_viewport().get_texture().get_image().save_png(path)
			info("zrzut %s" % path)
			shots.pop_front()
	var carry := float(Defs.DEFS["zerca"]["speed"]) * float(Defs.DEFS["zerca"]["devour"]["carry_speed"])
	check("symulacja: ofiara zabrana, w pozycji Żercy −4 px", sim_ok)
	check("obraz: ofiara leży za Żercą względem ciągnięcia (najmniej %.1f px ≥ %.0f)" % [gap_min, player.DRAG_GAP_PX * 0.8], gap_min >= player.DRAG_GAP_PX * 0.8)
	check("obraz: ofiara stopami do Żercy (zwrot jak kierunek ciągnięcia)", face_ok)
	# paczka co 0,05 s przy ok. 57 px/s to ok. 3 px rozjazdu z Żercą; obraz jedzie z jego widoczną pozycją co klatkę
	check("obraz: jedzie razem z Żercą (odstęp %.2f…%.2f px, paczki dawały ok. %.1f px rozrzutu)" % [gap_min, gap_max, carry * 0.05], gap_max - gap_min < 0.3)
	# śmierć Żercy: ofiara puszczona, obraz wraca do pozycji z symulacji bez skoku
	z._die()
	var back_step := 0.0
	var last_view: Vector2 = player.view_pos()
	t = 0.0
	while t < 1.0:
		await get_tree().process_frame
		var fdt := get_process_delta_time()
		t += fdt
		var v: Vector2 = player.view_pos()
		back_step = maxf(back_step, v.distance_to(last_view))
		last_view = v
	check("po śmierci Żercy: puszczony, obraz w pozycji z symulacji (%.2f px), bez skoku (najwięcej %.2f px na klatkę)" % [
		player.view_pos().distance_to(player.global_position), back_step],
		not player.taken and player.view_pos().distance_to(player.global_position) < 0.5 and back_step < 2.0)

## W oknie: czeka, aż zejdzie plansza wczytywania widoku 3D (view3d.gd `_curtain`) — modele Żercy i gracza gotowe.
func _view_ready() -> void:
	var v: Node = null
	for _i in 1200:
		if v == null:
			for n in get_tree().root.find_children("*", "", true, false):
				if n.has_method("_drag_smear"):
					v = n
					break
		if v != null:
			if not bool(v.get("_building")) and int(v.get("_warm_stage")) < 0 and not bool(v.call("curtain_visible")):
				break
		await get_tree().process_frame
	await _frames(0.5)

## Katalog zrzutów z `--dragshots=` albo "" (headless — bez obrazu).
func _shot_dir() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dragshots="):
			return "" if DisplayServer.get_name() == "headless" else a.substr("--dragshots=".length())
	return ""

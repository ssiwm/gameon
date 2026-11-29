extends SceneTree
## Stykówka ruchu wrogów 3D: dla każdego rodzaju trzy wiersze — poza z kodu (enemy3d.gd), surowy klip animacji na tym samym szkielecie
## i to, co widać w grze (klip + postawa i ręce z profilu rodzaju). Służy do oceny, czy klip z biblioteki pasuje do potwora.
##   godot --path prototype --script tools/shot_enemy_clip3d.gd -- --kinds=wolek,slepiec --anim=walk --clip=walk --out=/tmp/enemy.png [--cols=8] [--px=190]
## Ruch w czasie: `--movie=KATALOG [--frames=90] [--sets=human,zombie]` zapisuje klatki PNG (30 kl./s; film składa ffmpeg) — górny wiersz
## poza z kodu, pod nim po wierszu na zestaw klipów (bez --sets: zestaw rodzaju ze SPEC). `--back=M` cofa postać w komórce o M m
## (Rzeźnik v2 w ciosie: `--anim=attackseq --back=0.6`, inaczej tasak wychodzi za kadr).
## --anim: nazwa animacji gry (idle | walk | windup | sleep; w filmie także attackseq = chód → zapowiedź → cios, hitseq = trafienia z HIT_AT), --clip: plik z `art/char3d/anim/` (tools/prep_anim3d.py).
const Enemy3D := preload("res://scripts/enemy3d.gd")
const CharClips := preload("res://scripts/char_clips.gd")
const CELL_W := 4.2                          ## m: szerokość komórki (Stalker ma 4,4 m wysokości, ale jest wąski)
const ROW_H := 5.0                           ## m: wysokość wiersza
## --anim=hitseq (ANIM_QUALITY_PLAN.md A6), pętla 3,2 s: [s, strona świata trafienia (+1 przed wrogiem)] — z przodu, dwa w jednym błysku (0,1 s),
## z tyłu; od 2,2 s zapowiedź ciosu pod serią. Przez `track_hits` jak view3d.gd; starszy enemy3d.gd bez niej — `trigger("hit")` (film „przed”).
const HIT_AT := [[0.3, 1], [1.0, 1], [1.07, 1], [1.7, -1], [2.3, 1], [2.45, 1], [2.6, 1], [2.75, 1]]
var _out := "/tmp/enemy.png"
var _frames := 0
var _size := Vector2i(1600, 900)
var _poses: Array = []                       ## [szkielet, klip, czas]
var _coded: Array = []                       ## [wróg, animacja, czas] — pozy z kodu liczymy po kilku klatkach (drzewo klipów musi być w scenie)
var _movie := ""                             ## katalog klatek filmu (pusty = stykówka)
var _movie_n := 90
var _live: Array = []                        ## [wróg, animacja] — film: poza liczona co klatkę
var _saved := 0
var _sets: Array = [""]                      ## zestawy klipów do porównania w filmie ("" = zestaw rodzaju ze SPEC)
var _vp: SubViewport                         ## własny obraz o zadanym rozmiarze (okno gry bywa większe: ekran 4K)
var _travel := 0.0                           ## --travel=PX: film — w chodzie wróg idzie PX px/s, kamera za nim (wtórny ruch potrzebuje drogi w świecie)
var _cam: Camera3D
var _back := 0.0                             ## --back=M: postać cofnięta o M m w komórce (Rzeźnik v2: tasak w ciosie sięga za krawędź)

func _initialize() -> void:
	var kinds: Array = ["wolek", "slepiec", "podsluchacz", "stalker"]
	var anim := "walk"
	var clip := "walk"
	var cols := 8
	var px := 190.0                              # szerokość komórki w pikselach
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--kinds="):
			kinds = Array(a.substr(8).split(","))
		elif a.begins_with("--anim="):
			anim = a.substr(7)
		elif a.begins_with("--clip="):
			clip = a.substr(7)
		elif a.begins_with("--cols="):
			cols = int(a.substr(7))
		elif a.begins_with("--px="):
			px = float(a.substr(5))
		elif a.begins_with("--movie="):
			_movie = a.substr(8)
		elif a.begins_with("--frames="):
			_movie_n = int(a.substr(9))
		elif a.begins_with("--sets="):
			_sets = Array(a.substr(7).split(","))
		elif a.begins_with("--travel="):
			_travel = float(a.substr(9))
		elif a.begins_with("--back="):
			_back = float(a.substr(7))
		elif a == "--nosprings":
			Enemy3D.Char3D.braid_spring = false        # film „przed” wtórnym ruchem (A6b): łańcuchy bez sprężyn
	if _movie != "":
		cols = kinds.size()
		DirAccess.make_dir_recursive_absolute(_movie)
	var rows := (1 + _sets.size()) if _movie != "" else kinds.size() * 3
	_size = Vector2i(int(px * cols), int(px * ROW_H / CELL_W * rows))
	_vp = SubViewport.new()
	_vp.size = _size
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.17, 0.2, 0.19)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.66)
	env.ambient_light_energy = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var dl := DirectionalLight3D.new()
	dl.rotation_degrees = Vector3(-48, -28, 0)
	dl.light_energy = 1.4
	_vp.add_child(dl)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = ROW_H * rows
	_vp.add_child(cam)
	var cy := -ROW_H * (rows - 1) * 0.5 + ROW_H * 0.42
	cam.look_at_from_position(Vector3(0.0, cy, 30.0), Vector3(0.0, cy, 0.0), Vector3.UP)
	cam.current = true
	_cam = cam
	if _movie != "":
		for r in rows:
			for k in cols:
				var em: Node3D = (Enemy3D as Script).new()
				_vp.add_child(em)
				if r > 0:
					em.set("walk_set", String(_sets[r - 1]))
				if not em.setup(String(kinds[k])):
					push_error("setup nie powiodło się: %s" % kinds[k])
					continue
				em.position = Vector3((k - (cols - 1) * 0.5) * CELL_W - _back, -ROW_H * r, 0.0)
				em.set("clips_on", r > 0)
				_live.append([em, anim])
				var lm := Label.new()
				lm.text = "%s — %s" % [kinds[k], "kod" if r == 0 else ("klip %s + profil" % (_sets[r - 1] if String(_sets[r - 1]) != "" else "ze SPEC"))]
				lm.position = Vector2(px * k + 8.0, float(_size.y) * (r + 1) / float(rows) - 22.0)
				lm.add_theme_font_size_override("font_size", 14)
				_vp.add_child(lm)
		return
	for r in rows:
		var kind := String(kinds[r / 3])
		var use_clip := r % 3 == 1
		for k in cols:
			var e: Node3D = (Enemy3D as Script).new()
			_vp.add_child(e)
			if not e.setup(kind):
				push_error("setup nie powiodło się: %s" % kind)
				continue
			e.position = Vector3((k - (cols - 1) * 0.5) * CELL_W, -ROW_H * r, 0.0)
			var f := float(k) / float(cols)
			if use_clip:
				var sk: Skeleton3D = e.get("_sk")
				var an := CharClips.clip(clip, sk)
				if an == null:
					push_error("brak klipu: %s" % clip)
					continue
				_poses.append([sk, an, an.length * f])
			else:
				e.set("clips_on", r % 3 == 2)
				var cyc := float((Enemy3D.SPEC[kind] as Dictionary).get("cycle", 1.0))
				_coded.append([e, anim, cyc * f if (anim == "walk" or anim == "run") else 2.4 * f])
		var l := Label.new()
		l.text = "%s — %s" % [kind, ["kod: " + anim, "surowy klip " + clip, "w grze: klip + profil"][r % 3]]
		l.position = Vector2(8.0, float(_size.y) * (r + 1) / rows - 22.0)
		l.add_theme_font_size_override("font_size", 14)
		_vp.add_child(l)

func _hit(e: Node3D, side: int) -> void:
	if not e.has_method("track_hits"):
		e.call("trigger", "hit")
		return
	var seq := int(e.get_meta("hit_seq", 0))
	if seq == 0:
		e.call("track_hits", {"hit_seq": 0, "alive": true})       # pierwsza wartość bez reakcji
	e.set_meta("hit_seq", seq + 1)
	e.call("track_hits", {"hit_seq": seq + 1, "hit_from": side, "alive": true})

func _process(_d: float) -> bool:
	_frames += 1
	if _movie != "":
		var seq_t := fposmod(float(_frames) / 60.0, 2.6)              # --anim=attackseq: chód → zapowiedź ciosu → cios → postój, w pętli
		for c in _live:
			var an := String(c[1])
			if an == "hitseq":
				var ht := fposmod(float(_frames) / 60.0, 3.2)
				an = "windup" if ht >= 2.2 else "idle"
				for at in HIT_AT:
					if ht >= float(at[0]) and ht - 1.0 / 60.0 < float(at[0]):
						_hit(c[0] as Node3D, int(at[1]))
			elif an == "attackseq":
				an = "walk" if seq_t < 1.0 else ("windup" if seq_t < 1.6 else "idle")
				if seq_t >= 1.6 and seq_t - 1.0 / 60.0 < 1.6:
					(c[0] as Node3D).call("trigger", "attack")
			if _travel > 0.0 and an == "walk":
				(c[0] as Node3D).position.x += _travel * Enemy3D.PX / 60.0
				(c[0] as Node3D).call("pose", 1.0 / 60.0, an, false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, _travel)
			else:
				(c[0] as Node3D).call("pose", 1.0 / 60.0, an, false, Color.WHITE)
		if _travel > 0.0 and not _live.is_empty():
			var lead := _live[0][0] as Node3D
			if not lead.has_meta("x0"):
				lead.set_meta("x0", lead.position.x - _travel * Enemy3D.PX / 60.0)
			_cam.position.x = lead.position.x - float(lead.get_meta("x0"))     # kamera idzie razem z wrogiem
		if _frames > 40 and _frames % 2 == 0:
			_vp.get_texture().get_image().save_png("%s/f_%03d.png" % [_movie, _saved])
			_saved += 1
			if _saved >= _movie_n:
				print("saved ", _saved, " klatek w ", _movie)
				quit()
		return false
	if _frames == 5:
		for c in _coded:
			(c[0] as Node3D).call("pose", 0.0001, c[1], false, Color.WHITE)
			(c[0] as Node3D).call("pose", 1.0, c[1], false, Color.WHITE)      # przejście wag i udziału klipu do końca
			(c[0] as Node3D).set("_phase", 0.0)
			(c[0] as Node3D).call("pose", float(c[2]), c[1], false, Color.WHITE)
	for e in _poses:                                              # poza ustawiana co klatkę: ustawiona raz przed pierwszą klatką nie trafiała do renderu
		var sk: Skeleton3D = e[0]
		var an: Animation = e[1]
		for tr in an.get_track_count():
			var bi := sk.find_bone(String(an.track_get_path(tr).get_concatenated_subnames()))
			if an.track_get_type(tr) == Animation.TYPE_ROTATION_3D:
				sk.set_bone_pose_rotation(bi, an.rotation_track_interpolate(tr, float(e[2])))
			else:
				sk.set_bone_pose_position(bi, an.position_track_interpolate(tr, float(e[2])))
	if _frames == 30:
		_vp.get_texture().get_image().save_png(_out)
		print("saved ", _out)
		quit()
	return false

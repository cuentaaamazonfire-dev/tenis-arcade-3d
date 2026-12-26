extends SceneTree
# Gesto en carrera en el pase final de pose, escenario controlado: jugador
# cercano corriendo lateral a ~4,5 m/s, drive de derecha y de reves, camara
# de juego real proyectada a 1280x720. Cabeza de raqueta respecto a la
# pelvis en px: derecha cruzada = negativo, reves cruzado = positivo.
# Medido con esta sonda: main derecha rel f12=+6,2 f18=-5,1 (cruza y vuelve
# enseguida, cabeza bajo hombros), reves rel f24=+14,9 f30=+8,9; el gesto
# aislado de golpeo-con-intencion daba derecha f12=-17,7 pero reves con el
# puno izquierdo separado y trayectoria cambiada. Esta version: derecha
# f12=-18,8 f18=-26,9 sobre hombros, reves f12=+49,0 f24=+33,6, agarre
# izquierdo 0,000 m y bola identica a main en f30.
func _initialize(): call_deferred("run")
func proj(cam, p):
	var l = cam.global_transform.affine_inverse() * p
	var t = tan(deg_to_rad(cam.fov) * 0.5)
	return Vector2(((l.x / -l.z) / (t * 1280.0 / 720.0) * 0.5 + 0.5) * 1280.0, (0.5 - (l.y / -l.z) / t * 0.5) * 720.0)
func bone(f, n): return f.skel.global_transform * f._current_global_pose(f.skel.find_bone(n)).origin
func fixture(bx: float, run_dir: float, difficulty) -> Array:
	var m = MatchView.new()
	m.set_meta("surface", "hard"); m.set_meta("quality", 0)
	m.setup({"demo": false, "surface": "hard", "AIP": difficulty, "sets_to_win": 1})
	root.add_child(m); m.set_physics_process(false)
	await process_frame
	seed(42117)
	var s = m.sim; var p = s.pl[0]; var b = s.ball; var f = m.rigs[0]
	p.x = 0.0; p.z = 2.0; p.near = true; p.vx = 4.5 * run_dir; p.vz = 0.0; p.speed = 4.5
	s.pl[1].near = false; s.pl[1].x = 8.0; s.pl[1].z = s.L
	s.state = "play"; s.state_t = 1.0; s.serve_unreturned = false; s.serve_stage = "rally"; s.rally_hits = 3
	b.x = bx; b.z = 2.85; b.y = 1.1; b.vx = 0.0; b.vy = -1.0; b.vz = -12.0
	b.bounces = 1; b.held = false; b.toss = false; b.in_play = true; b.last = 1
	Input.action_press("move_right" if run_dir > 0 else "move_left")
	Input.action_press("hit")
	m._physics_process(1.0 / 60.0)
	Input.action_release("hit")
	var rows = []
	for frame in 40:
		var hand = f._current_global_pose(f.racket_hand_idx)
		var head = f.skel.global_transform * (hand * (f._fist_center_hand + f.grip_basis.y * 0.57 / f.CHAR_SCALE))
		var hp = proj(m.cam, head); var pp = proj(m.cam, bone(f, "Body"))
		var sl = proj(m.cam, bone(f, "UpperArm_L")); var sr = proj(m.cam, bone(f, "UpperArm_R"))
		var sole = INF
		for side in ["L", "R"]:
			var idx = f.skel.find_bone("Foot_" + side)
			var foot = f.skel.global_transform * f._current_global_pose(idx)
			for pt in f._foot_points[idx]: sole = minf(sole, (foot * pt).y)
		var grip = -1.0
		if f._closed_left.visible:
			var rp = f._current_global_pose(f.racket_hand_idx)
			var shaft = (rp.basis * f.grip_basis.y).normalized()
			grip = f._closed_left.position.distance_to(rp * f._fist_center_hand + shaft * 0.095 / f.CHAR_SCALE) * f.CHAR_SCALE
		# Longitudes de segmento brazo/pierna en pose final.
		var seg_err = 0.0
		var seg_pair = ""
		for pair in [["UpperArm_R", "LowerArm_R"], ["LowerArm_R", "Wrist_R"], ["UpperArm_L", "LowerArm_L"]]:
			var a = f.skel.find_bone(pair[0]); var c = f.skel.find_bone(pair[1])
			var now = f._current_global_pose(a).origin.distance_to(f._current_global_pose(c).origin)
			var bind = f._skin_bind[a].origin.distance_to(f._skin_bind[c].origin)
			if absf(now - bind) * f.CHAR_SCALE > seg_err: seg_err = absf(now - bind) * f.CHAR_SCALE; seg_pair = pair[0] + "-" + pair[1]
		rows.append({"rel": hp.x - pp.x, "above_sh": (sl.y + sr.y) * 0.5 - hp.y, "head_y": head.y, "sole": sole, "grip": grip, "seg": seg_err, "seg_pair": seg_pair, "ball": [b.x, b.y, b.z, b.vx, b.vy, b.vz], "side": p.hit_side})
		m._physics_process(1.0 / 60.0)
	Input.action_release("move_right"); Input.action_release("move_left")
	m._amb.stop(); m.queue_free(); await process_frame
	return rows
func run():
	var host = load("res://scripts/main.gd").new(); host._register_inputs()
	var back = await fixture(0.55, 1.0, host.DIFF_PARAMS[1])
	var fore = await fixture(-0.55, -1.0, host.DIFF_PARAMS[1])
	print("RUN_STROKE fore rel12=", snappedf(fore[12].rel, 0.1), " rel18=", snappedf(fore[18].rel, 0.1), " above12=", snappedf(fore[12].above_sh, 0.1), " head12=", snappedf(fore[12].head_y, 0.01))
	print("RUN_STROKE back rel12=", snappedf(back[12].rel, 0.1), " rel24=", snappedf(back[24].rel, 0.1), " rel30=", snappedf(back[30].rel, 0.1))
	assert(fore[0].side == "fore" and back[0].side == "back")
	# Contacto intacto: la capa vale cero en f0, cabeza en la bola.
	assert(absf(fore[0].head_y - 1.1) < 0.02 and absf(back[0].head_y - 1.1) < 0.02, "contacto sincronizado")
	# Derecha: cruzada y alta sostenida, no el cruce fugaz de main.
	assert(fore[12].rel < -12.0, "derecha cruzada a +0,20 s")
	assert(fore[18].rel < -18.0, "derecha sigue cruzada a +0,30 s")
	assert(fore[12].above_sh > 0.0, "cabeza sobre hombros en el seguimiento")
	assert(fore[12].head_y > 1.65 and fore[12].head_y < 1.95, "alto sin teatral")
	# Reves: cruzado sostenido hasta +0,50 s.
	assert(back[12].rel > 35.0, "reves cruzado a +0,20 s")
	assert(back[24].rel > 25.0 and back[30].rel > 18.0, "reves sostenido")
	# Invariantes: agarre izquierdo, suelas y segmentos.
	var grip_max = 0.0
	for r in back: grip_max = maxf(grip_max, r.grip)
	print("RUN_STROKE grip_max=", grip_max)
	assert(grip_max < 0.003, "puno izquierdo anclado al mango")
	var seg_max = 0.0
	for rows in [fore, back]:
		for fr in 31:
			assert(rows[fr].sole > -0.002 and rows[fr].sole < 0.02, "suelas en la pista")
			seg_max = maxf(seg_max, rows[fr].seg)
	print("RUN_STROKE seg_max=", seg_max)
	assert(seg_max < 0.005, "segmentos de brazo intactos")
	# Solo pose: trayectoria identica a main (valores de main en f30).
	var expect_fore = [-0.85816815041361, 0.76949201484218, 17.6456870637885, -0.68481811203024, -6.56446218923961, 32.8793045861966]
	var expect_back = [0.59969377764174, 0.76857087212229, 17.6489471677875, 0.11043061698165, -6.56650917306157, 32.88654926175]
	for i in 6:
		assert(absf(fore[30].ball[i] - expect_fore[i]) < 0.000001, "bola derecha identica a main")
		assert(absf(back[30].ball[i] - expect_back[i]) < 0.000001, "bola reves identica a main")
	print("PASS run_stroke_gesture")
	quit(0)

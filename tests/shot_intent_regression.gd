extends SceneTree
# Golpeo con intención: calidad unificada (timing/colocación/altura/pies),
# profundidad analógica y gesto en carrera con contacto sincronizado.
# Mide el efecto final: trayectoria, error, balance y pantalla con cámara VT.
func _initialize(): call_deferred("run")

var _d = null
func _diff():
	if _d == null: _d = load("res://scripts/main.gd").DIFF_PARAMS[1].duplicate()
	return _d
func shot(px: float, bx: float, by: float, bz: float, spd: float, swing: float, ax: float, ay: float, sd: int = 12345) -> Dictionary:
	var D = _diff()
	var s = TennisSim.new(false, D, {"speed": 7.0, "T": 1.0, "err": 1.0}, "CPU", 1)
	s.state = "play"; s.serve_unreturned = false; s.serve_stage = "rally"; s.rally_hits = 3
	var e = s.pl[0]
	e.near = true; e.x = px; e.z = 0.0; e.speed = spd; e.vx = spd * 0.8
	e.swing = swing; e.aim_lx = ax; e.aim_ly = ay; e.kind_roll = 0.9
	s.pl[1].near = false; s.pl[1].x = 0.0; s.pl[1].z = s.L
	var b = s.ball
	b.x = bx; b.y = by; b.z = bz; b.vx = 0.0; b.vy = -1.0; b.vz = -12.0
	b.bounces = 1; b.held = false; b.toss = false; b.in_play = true; b.last = 1
	s.inp.x = ax; s.inp.y = ay
	seed(sd)
	s.do_hit(e, "drive", false)
	var out_spd = Vector3(b.vx, b.vy, b.vz).length()
	var bounce = Vector3.ZERO
	var t = 0.0
	while t < 3.0 and b.in_play and b.bounces == 0:
		s.step_ball(1.0 / 240.0); t += 1.0 / 240.0
		if b.bounces > 0: bounce = Vector3(b.x, b.y, b.z)
	return {"q": e.shot_q, "spd": out_spd, "bounce": bounce, "follow": e.follow_t, "phase0": e.shot_phase0}

func run():
	# 1) Calidad: limpio alto, pronto/estirado bajo, sin llegar a perfecto ni a cero.
	var clean = shot(0.0, 0.5, 1.1, 0.65, 0.5, 0.16, 0.8, 0.0)
	var early = shot(0.0, 0.5, 1.1, 0.65, 0.5, 0.05, 0.8, 0.0)
	var stretched = shot(-2.5, -0.9, 1.0, 0.65, 6.5, 0.16, 0.8, 0.0)
	var running_set = shot(0.0, 0.5, 1.1, 0.65, 4.0, 0.16, 0.8, 0.0)
	print("q limpio=", snappedf(clean.q, 0.01), " pronto=", snappedf(early.q, 0.01),
		" estirado=", snappedf(stretched.q, 0.01), " carrera_colocado=", snappedf(running_set.q, 0.01))
	assert(clean.q > 0.82 and clean.q < 0.98, "limpio alto sin ser perfecto")
	assert(early.q < 0.58 and stretched.q < 0.58, "pronto/estirado castigados")
	assert(running_set.q > stretched.q + 0.2, "en carrera pero colocado vale mucho más")
	assert(clean.spd > stretched.spd + 6.0, "limpio sale mucho más rápido que forzado")
	assert(clean.follow > stretched.follow + 0.1, "seguimiento sostenido solo en limpio")
	assert(absf(clean.phase0 - 0.16) < 0.001, "contacto visual sincronizado con la salida")

	# 2) Profundidad analógica: abajo corto, neutro medio, arriba profundo.
	var down = shot(0.0, 0.5, 1.1, 0.65, 0.5, 0.16, 0.8, -1.0)
	var up = shot(0.0, 0.5, 1.1, 0.65, 0.5, 0.16, 0.8, 1.0)
	print("bote abajo=", snappedf(down.bounce.z, 0.01), " neutro=", snappedf(clean.bounce.z, 0.01),
		" arriba=", snappedf(up.bounce.z, 0.01))
	assert(down.bounce.z < clean.bounce.z - 1.2, "abajo acorta de verdad")
	assert(up.bounce.z > clean.bounce.z + 0.5, "arriba profundiza")

	# 3) Error al buscar la esquina: limpio entra mucho más, sin ser infalible.
	var clean_in = 0
	var forced_in = 0
	var n = 120
	for i in n:
		var c = shot(0.0, 0.5, 1.1, 0.65, 0.5, 0.16, 1.0, 0.6, 9000 + i)
		if absf(c.bounce.x) <= 4.115 and c.bounce.z > 11.885 and c.bounce.z <= 23.77: clean_in += 1
		var f = shot(-2.5, -0.9, 1.0, 0.65, 6.5, 0.16, 1.0, 0.6, 9000 + i)
		if absf(f.bounce.x) <= 4.115 and f.bounce.z > 11.885 and f.bounce.z <= 23.77: forced_in += 1
	print("esquina dentro limpio=", clean_in, "/", n, " forzado=", forced_in, "/", n)
	assert(clean_in > forced_in + 25, "limpio dirigido entra mucho más")
	assert(clean_in >= int(n * 0.95), "limpio a la esquina es fiable")
	assert(forced_in < int(n * 0.9), "forzado a la esquina falla de verdad")
	assert(forced_in > 0, "forzado no es imposible")

	# 4) Balance CPU contra CPU: ni pared ni puntos eternos.
	var host = load("res://scripts/main.gd")
	var hits = 0
	var points = 0
	for sd in [42117, 777, 20261225, 11, 222]:
		seed(sd)
		var s = TennisSim.new(true, host.DIFF_PARAMS[1], {"speed": 7.0, "T": 1.0, "err": 1.0}, "CPU", 1)
		for i in 3600:
			s.update(1.0 / 60.0)
			for ev in s.events:
				if ev.t == "hit": hits += 1
				if ev.t == "point": points += 1
			s.events.clear()
	print("cpu hits=", hits, " points=", points, " hits/point=", snappedf(float(hits) / maxf(points, 1), 0.01))
	assert(points >= 12, "hay puntos, no peloteo eterno")
	assert(float(hits) / points < 11.0, "la CPU no se vuelve una pared")

	# 5) Animación en partido real (demo): en carrera hay gesto de tronco/brazos
	# y la cabeza de la raqueta recorre pantalla tras el contacto.
	var h2 = load("res://scripts/main.gd").new(); h2._register_inputs(); seed(42117)
	var mv = MatchView.new(); mv.set_meta("surface", "hard")
	mv.setup({"demo": true, "surface": "hard", "AIP": host.DIFF_PARAMS[1], "sets_to_win": 1})
	root.add_child(mv); await process_frame; mv.set_physics_process(false)
	var moving_hits = 0
	var layered = 0
	var max_travel = 0.0
	var track = -1
	var track_frames = 0
	var head0 = Vector2.ZERO
	var last_swing = [0.0, 0.0]
	var back_frames = 0
	var back_closed = 0
	for i in 1200:
		mv._physics_process(1.0 / 60.0)
		for p in 2:
			var e = mv.sim.pl[p]
			var rig = mv.rigs[p]
			if e.swing > last_swing[p] and e.kind in ["drive", "slice", "volley"] and e.speed > 2.5:
				moving_hits += 1
				if track < 0:
					track = p; track_frames = 0
					head0 = mv.cam.unproject_position(rig.racket_node.to_global(Vector3(0, 0.78, 0)))
			if e.swing > 0.0 and e.speed > 2.5 and rig.upper_stroke_weight > 0.4:
				layered += 1
			if e.swing > 0.0 and e.hit_side == "back" and e.kind in ["drive", "slice"]:
				back_frames += 1
				if rig._closed_left != null and rig._closed_left.visible: back_closed += 1
			last_swing[p] = e.swing
		if track >= 0:
			track_frames += 1
			var hp = mv.cam.unproject_position(mv.rigs[track].racket_node.to_global(Vector3(0, 0.78, 0)))
			max_travel = maxf(max_travel, hp.distance_to(head0))
			if track_frames > 36: track = -1
	print("reves_puno_anclado=", back_closed, "/", back_frames, " demo golpes_en_carrera=", moving_hits, " frames_con_gesto=", layered, " recorrido_cabeza_px=", snappedf(max_travel, 0.1))
	assert(moving_hits >= 3, "la demo golpea en carrera")
	assert(layered >= 20, "el gesto en carrera se aplica de verdad")
	assert(back_frames == 0 or float(back_closed) / back_frames > 0.35, "el puño izquierdo se ancla al mango en el revés")
	assert(max_travel > 18.0, "la raqueta recorre pantalla tras el contacto")
	print("PASS shot_intent")
	quit(0)

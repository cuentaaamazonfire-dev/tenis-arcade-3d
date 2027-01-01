extends SceneTree
# v6: cámara estilo Virtua Tennis por defecto (alta, fija, pista entera),
# sin primer plano ni repetición automática tras puntos normales; estela
# de la bola larga y visible; jugador lejano legible con FOV 19.46.
func _initialize(): call_deferred("run")

func _make_mv() -> MatchView:
	var host = load("res://scripts/main.gd").new()
	host._register_inputs()
	var mv = MatchView.new()
	mv.set_meta("surface", "clay")
	mv.setup({"demo": false, "AIP": host.DIFF_PARAMS[1], "sets_to_win": 1})
	root.add_child(mv)
	return mv

func _set_play(mv: MatchView) -> void:
	mv.sim.state = "play"
	mv.sim.ball.in_play = true
	mv.sim.ball.held = false
	mv.sim.ball.serving = false
	mv.sim.ball.x = 0.0
	mv.sim.ball.y = 1.2
	mv.sim.ball.z = 6.0
	mv.sim.ball.vx = 12.0
	mv.sim.ball.vy = 0.0
	mv.sim.ball.vz = 18.0
	# Último golpeador válido (1): sin él, award_point calcula 1 - (-1) = 2
	# y se sale del array de estadísticas.
	mv.sim.ball.last = 1
	mv.sim.pl[0].near = true
	mv.sim.pl[1].near = false
	mv.sim.pl[0].x = 0.0
	mv.sim.pl[0].z = 0.0
	mv.sim.pl[1].x = 0.0
	mv.sim.pl[1].z = TennisSim.L

func _point_event(mv: MatchView, txt: String, rally: int, hot: int) -> void:
	mv.sim.events.clear()
	# "sub" lo lee el banner de JUEGO/SET/PARTIDO en drain_events.
	mv.sim.events.append({"t": "point", "txt": txt, "w": 0, "sub": ""})
	mv.sim.rally_hits = rally
	mv.sim.match_over = false
	mv.point_hot = hot
	mv.replay_pending = false
	mv.drain_events()
	mv.sim.events.clear()

func run():
	var mv = _make_mv()
	await process_frame
	mv.set_physics_process(false)
	# VT es el modo por defecto, con la cámara alta (modo 1).
	assert(mv.vt_cam and mv.cam_mode == 1, "VT por defecto con cam_mode 1")
	print("PASS vt: modo por defecto vt_cam=true cam_mode=1")

	# 1) Pose fija durante un rally: la bola cruza de lado a lado y la
	# cámara no la sigue (posición x = 0, FOV 19.46).
	_set_play(mv)
	var max_trail: int = 0
	var min_alpha: float = 1.0
	for i in 40:
		mv.sim.ball.x = -5.0 if i % 2 == 0 else 5.0
		mv._physics_process(1.0 / 60.0)
		if i >= 10:
			assert(absf(mv.cam.position.x) < 0.05, "cámara VT no panea en x")
			assert(absf(mv.cam.fov - 19.46) < 0.5, "cámara VT mantiene FOV 19.46")
		max_trail = maxi(max_trail, mv.sim.ball.trail.size())
		if mv.sim.ball.trail.size() >= 18:
			min_alpha = minf(min_alpha, float(mv.trail[0]["mat"].albedo_color.a))
	print("PASS vt: pose fija en rally, max_trail=", max_trail, " min_alpha=", snappedf(min_alpha, 0.01))

	# 2) Estela larga y visible: 18 esferas (antes 9) y alfa base 0.28
	# (antes 0.07), para que la trayectoria se lea como línea continua.
	assert(mv.trail.size() == 18, "pool de estela con 18 esferas")
	assert(max_trail > 9, "la estela guarda más de 9 posiciones")
	assert(min_alpha >= 0.25, "alfa base de la estela visible (>= 0.25)")
	print("PASS vt: estela 18 puntos, alfa base visible")

	# 3) Sin primer plano tras un punto de juego normal en VT, y con
	# primer plano conservado en modo cinematográfico.
	_point_event(mv, "JUEGO", 3, 0)
	assert(mv._closeup_ok and not mv._vt_closeup_ok, "JUEGO: closeup cine sí, VT no")
	mv._closeup_delay = 0.0
	mv.sim.state = "point"
	mv.sim.state_t = 0.0
	for i in 20:
		mv._physics_process(1.0 / 60.0)
	assert(mv.cam.fov < 25.0, "VT: sin primer plano tras JUEGO")
	print("PASS vt: sin primer plano tras punto de juego, fov=", snappedf(mv.cam.fov, 0.1))
	mv.vt_cam = false
	mv._closeup_delay = 0.0
	mv.sim.state = "point"
	mv.sim.state_t = 0.0
	for i in 20:
		mv._physics_process(1.0 / 60.0)
	assert(mv.cam.fov > 30.0, "cine: primer plano tras JUEGO")
	print("PASS vt: primer plano conservado en modo cinematográfico, fov=", snappedf(mv.cam.fov, 0.1))
	mv.vt_cam = true

	# 4) Sin repetición automática tras un punto normal con rally largo
	# en VT; sí en modo cinematográfico y sí al final de set en VT.
	_point_event(mv, "PUNTO", 8, 1)
	assert(not mv.replay_pending, "VT: sin repetición automática tras PUNTO")
	mv.vt_cam = false
	_point_event(mv, "PUNTO", 8, 1)
	assert(mv.replay_pending, "cine: repetición automática tras PUNTO")
	mv.vt_cam = true
	_point_event(mv, "SET", 8, 1)
	assert(mv.replay_pending, "VT: repetición al final de set")
	print("PASS vt: repetición solo al final de set/partido en VT")

	# 5) El jugador lejano sigue siendo legible con FOV 19.46: su altura
	# en pantalla supera el 8% de la altura del viewport (en VT3 es ~6%).
	var pose: Dictionary = MatchView.camera_pose(1, true)
	var c = Camera3D.new()
	root.add_child(c)
	c.position = pose["pos"]
	c.fov = pose["fov"]
	c.look_at(Vector3(0, pose["look_y"], TennisSim.L / 2.0))
	var feet: Vector2 = c.unproject_position(Vector3(0, 0, TennisSim.L))
	var head: Vector2 = c.unproject_position(Vector3(0, 1.8, TennisSim.L))
	var vh: float = c.get_viewport().get_visible_rect().size.y
	var frac: float = absf(feet.y - head.y) / vh
	assert(frac > 0.08, "jugador lejano legible con FOV 19.46")
	print("PASS vt: jugador lejano legible, altura en pantalla=", snappedf(frac * 100.0, 1.0), "%")
	c.queue_free()

	mv.queue_free()
	await process_frame
	print("CAMERA_VT_REGRESSION PASS")
	quit()

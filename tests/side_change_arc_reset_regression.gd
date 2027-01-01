extends SceneTree
# Regresion del arco del cambio de lado: el cruce de 2,6 s usa `_reposition_arc`
# para el barrido de camara y la pose del paseo. Al terminar hay que apagarla.
# Si se queda encendida, la condicion `not _reposition_arc` mantiene apagados
# los brazos de carrera el resto del partido (en main la capa de carrera queda
# a 0 tras el primer cambio de lado).
func _initialize(): call_deferred("run")

func run():
	var m = MatchView.new()
	m.set_meta("surface", "hard"); m.set_meta("quality", 0)
	m.setup({"demo": false, "surface": "hard", "AIP": load("res://scripts/main.gd").DIFF_PARAMS[1], "sets_to_win": 1})
	root.add_child(m); m.set_physics_process(false)
	await process_frame
	seed(90210)
	var s = m.sim; var p = s.pl[0]; var b = s.ball; var f = m.rigs[0]
	# Unos fotogramas antes del cambio para que la figura fije su posicion previa.
	for frame in 10:
		m._physics_process(1.0 / 60.0)
	s.ends_swap_pending = true
	s.start_point()
	var arc_on = false
	var off_frame = -1
	for frame in 240:
		m._physics_process(1.0 / 60.0)
		if f._reposition_arc:
			arc_on = true
		elif arc_on and off_frame < 0:
			off_frame = frame
	print("ARC on=", arc_on, " off_frame=", off_frame, " arc=", f._reposition_arc, " dur=", snappedf(f._reposition_duration, 0.01))
	assert(arc_on)
	assert(off_frame > 0)
	assert(not f._reposition_arc)
	# Con la bandera apagada la capa de carrera debe poder armarse al correr.
	s.state = "play"; s.serve_stage = "rally"; s.rally_hits = 3; s.serve_hold = 0.0
	p.wait_serve = false
	b.in_play = true; b.held = false; b.toss = false; b.last = 1; b.bounces = 1
	b.x = 4.0; b.z = p.z; b.y = 1.0; b.vx = 0.0; b.vy = 0.0; b.vz = 0.0
	var k_max = 0.0
	for frame in 60:
		p.vx = 5.0; p.vz = 0.0; p.speed = 5.0
		m._physics_process(1.0 / 60.0)
		k_max = maxf(k_max, f._run_carry_k)
	print("CARRY k_max=", snappedf(k_max, 0.01), " estado=", f.state)
	assert(k_max > 0.3)
	print("PASS side_change_arc_reset off_frame=", off_frame, " k_max=", snappedf(k_max, 0.01))
	m.queue_free(); await process_frame
	quit()

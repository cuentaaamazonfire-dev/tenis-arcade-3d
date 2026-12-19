extends SceneTree
# Física por superficie: mismo golpe y mismo saque en tierra/dura/hierba.
# Mide tiempo de vuelo, altura máxima, velocidad tras el bote y altura del
# segundo arco. La dura es la referencia: debe seguir como siempre.
# La IA (predict_bounce) debe predecir el bote real en cada superficie.

func _initialize() -> void:
	call_deferred("run")

func _sim(surface: String) -> TennisSim:
	var s := TennisSim.new(true, {}, {}, "CPU", 1)
	s.surface = surface
	s.state = "play"
	s.serve_stage = "rally"
	s.pl[0].x = -5.0
	s.pl[1].x = 5.0
	s.ball.held = false
	s.ball.toss = false
	s.ball.serving = false
	return s

func _measure_stroke(surface: String) -> Dictionary:
	var s := _sim(surface)
	s.ball.x = 0.0
	s.ball.y = 1.0
	s.ball.z = 2.0
	s.ball.spin = 0.85
	s.ball.kind = "drive"
	s.ball.last = 0
	s.ball.in_play = true
	s.ball.bounces = 0
	s.launch(1.5, 21.0, 0.85, 1.0, 1.02)
	var launch_speed := Vector3(s.ball.vx, s.ball.vy, s.ball.vz).length()
	var pb := s.predict_bounce()
	var dt := 1.0 / 240.0
	var t := 0.0
	var apex := 0.0
	var bounce_t := -1.0
	var bounce_pos := Vector2.ZERO
	var post_speed := -1.0
	var post_apex := 0.0
	var baseline_t := -1.0
	while t < 3.0:
		s.step_ball(dt)
		t += dt
		if s.ball.bounces == 0:
			apex = maxf(apex, s.ball.y)
		elif bounce_t < 0.0:
			bounce_t = t
			bounce_pos = Vector2(s.ball.x, s.ball.z)
			post_speed = Vector2(s.ball.vx, s.ball.vz).length()
		else:
			post_apex = maxf(post_apex, s.ball.y)
		if bounce_t >= 0.0 and baseline_t < 0.0 and s.ball.z >= s.L:
			baseline_t = t
		if s.ball.bounces >= 2:
			break
	return {
		"launch_speed": launch_speed, "apex": apex, "bounce_t": bounce_t,
		"bounce_pos": bounce_pos, "post_speed": post_speed,
		"post_apex": post_apex, "baseline_t": baseline_t,
		"pred_err": Vector2(pb.x, pb.z).distance_to(bounce_pos),
	}

func _measure_serve(surface: String) -> Dictionary:
	var s := _sim(surface)
	s.serve_unreturned = true
	s.ball.x = 0.5
	s.ball.y = 2.6
	s.ball.z = 1.5
	s.ball.vx = 1.0
	s.ball.vy = -1.0
	s.ball.vz = 36.0
	s.ball.spin = 0.6
	s.ball.kind = "serve"
	s.ball.last = 0
	s.ball.in_play = true
	s.ball.bounces = 0
	var dt := 1.0 / 240.0
	var t := 0.0
	var post_speed := -1.0
	var post_apex := 0.0
	while t < 2.0:
		s.step_ball(dt)
		t += dt
		if s.ball.bounces >= 1 and post_speed < 0.0:
			post_speed = Vector2(s.ball.vx, s.ball.vz).length()
		elif post_speed >= 0.0:
			post_apex = maxf(post_apex, s.ball.y)
		if s.ball.bounces >= 2:
			break
	return {"post_speed": post_speed, "post_apex": post_apex}

func run() -> void:
	var r := {}
	for surface in ["clay", "hard", "grass"]:
		r[surface] = _measure_stroke(surface)
		var m: Dictionary = r[surface]
		print("SURFACE %s golpe: vel_salida=%.2f m/s apex=%.2f m t_bote=%.3f s bote=(%.2f,%.2f) vel_tras_bote=%.2f m/s apex2=%.2f m t_fondo=%.3f s err_pred=%.3f m" % [
			surface, m.launch_speed, m.apex, m.bounce_t, m.bounce_pos.x, m.bounce_pos.y,
			m.post_speed, m.post_apex, m.baseline_t, m.pred_err])
	var sv := {}
	for surface in ["clay", "hard", "grass"]:
		sv[surface] = _measure_serve(surface)
		print("SURFACE %s saque: vel_tras_bote=%.2f m/s apex2=%.2f m" % [
			surface, sv[surface].post_speed, sv[surface].post_apex])

	# El golpe llega al mismo sitio en las tres superficies (solver exacto).
	for surface in ["clay", "grass"]:
		assert(r[surface].bounce_pos.distance_to(r.hard.bounce_pos) < 0.35,
			"el bote se desplaza demasiado en " + surface)
	# Vuelo: tierra más lenta y alta, hierba más rápida y plana.
	assert(r.clay.bounce_t > r.hard.bounce_t + 0.04, "tierra: vuelo no más lento")
	assert(r.grass.bounce_t < r.hard.bounce_t - 0.03, "hierba: vuelo no más rápido")
	assert(r.clay.apex > r.hard.apex + 0.08, "tierra: trayectoria no más alta")
	assert(r.grass.apex < r.hard.apex - 0.05, "hierba: trayectoria no más plana")
	# Bote: hierba conserva velocidad y bota bajo; tierra frena y bota alto.
	assert(r.grass.post_speed > r.hard.post_speed + 0.4, "hierba: no conserva velocidad")
	assert(r.clay.post_speed < r.hard.post_speed - 0.8, "tierra: no frena tras el bote")
	assert(r.clay.post_apex > r.hard.post_apex + 0.25, "tierra: bote no más alto")
	assert(r.grass.post_apex < r.hard.post_apex - 0.15, "hierba: bote no más bajo")
	# Ventana del receptor: la bola tarda más en llegar al fondo en tierra.
	assert(r.clay.baseline_t > r.hard.baseline_t + 0.05, "tierra: no da más tiempo")
	assert(r.grass.baseline_t < r.hard.baseline_t - 0.03, "hierba: no quita tiempo")
	# Saque: tras el bote, hierba más rápido y bajo que tierra.
	assert(sv.grass.post_speed > sv.hard.post_speed + 1.0, "saque hierba no más rápido tras bote")
	assert(sv.clay.post_speed < sv.hard.post_speed - 1.0, "saque tierra no más lento tras bote")
	assert(sv.clay.post_apex > sv.hard.post_apex, "saque tierra no bota más alto")
	assert(sv.grass.post_apex < sv.hard.post_apex, "saque hierba no bota más bajo")
	# La predicción de la IA coincide con el bote real en cada superficie.
	for surface in ["clay", "hard", "grass"]:
		# predict_bounce integra a 0,02 s: el error crece con la velocidad
		# (0,28 m ya en dura antes de este cambio), no es desalineación.
		assert(r[surface].pred_err < 0.40, "predict_bounce desalineado en " + surface)
	# Partido demo completo en cada superficie: se juegan puntos y nadie
	# se queda colgado con la nueva física.
	for surface in ["clay", "hard", "grass"]:
		seed(42117)
		var s := TennisSim.new(true, {}, {}, "CPU", 1)
		s.surface = surface
		var points := 0
		var hits := 0
		for i in 36000:
			s.update(1.0 / 60.0)
			for e in s.events:
				if e.t == "point":
					points += 1
				elif e.t == "hit":
					hits += 1
			s.events.clear()
		print("SURFACE %s demo 10min: puntos=%d golpes=%d juegos=%s" % [
			surface, points, hits, str(s.M.games)])
		assert(points >= 20, "demo sin puntos en " + surface)
		assert(hits >= 100, "demo sin peloteo en " + surface)
	print("PASS surface_physics clay/hard/grass vuelo+bote+saque+prediccion+demo")
	quit(0)

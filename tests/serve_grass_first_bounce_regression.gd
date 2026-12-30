extends SceneTree
# Variante «solo primer bote del saque»: en hierba el saque sin devolver
# patina rápido y bajo tras el primer bote (+7,7 % de velocidad horizontal,
# retención 0,84 frente a 0,78). Tierra y dura quedan idénticas a main
# dígito a dígito, y ni el tiempo de vuelo ni el bote de rally cambian en
# ninguna superficie (la física completa quedó fuera por eso).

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
	var pre_speed := -1.0
	var post_speed := -1.0
	var post_apex := 0.0
	while t < 2.0:
		if s.ball.bounces == 0:
			pre_speed = Vector2(s.ball.vx, s.ball.vz).length()
		s.step_ball(dt)
		t += dt
		if s.ball.bounces >= 1 and post_speed < 0.0:
			post_speed = Vector2(s.ball.vx, s.ball.vz).length()
		elif post_speed >= 0.0:
			post_apex = maxf(post_apex, s.ball.y)
		if s.ball.bounces >= 2:
			break
	return {"pre_speed": pre_speed, "post_speed": post_speed, "post_apex": post_apex}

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
	var dt := 1.0 / 240.0
	var t := 0.0
	var apex := 0.0
	var bounce_t := -1.0
	var bounce_pos := Vector2.ZERO
	var post_speed := -1.0
	var post_apex := 0.0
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
		if s.ball.bounces >= 2:
			break
	return {
		"apex": apex, "bounce_t": bounce_t, "bounce_pos": bounce_pos,
		"post_speed": post_speed, "post_apex": post_apex,
	}

func run() -> void:
	var sv := {}
	for surface in ["clay", "hard", "grass"]:
		sv[surface] = _measure_serve(surface)
		print("SAQUE %s: vel_antes=%.4f vel_tras_bote=%.4f m/s apex2=%.4f m" % [
			surface, sv[surface].pre_speed, sv[surface].post_speed, sv[surface].post_apex])
	# Tierra = dura exacto, dígito a dígito (valores históricos de main).
	assert(sv.clay.pre_speed == sv.hard.pre_speed, "saque tierra: velocidad previa distinta de dura")
	assert(sv.clay.post_speed == sv.hard.post_speed, "saque tierra: velocidad tras bote distinta de dura")
	assert(sv.clay.post_apex == sv.hard.post_apex, "saque tierra: altura tras bote distinta de dura")
	# Referencia de main: retención 0,78 sobre ~36,01 m/s antes del bote.
	assert(absf(sv.hard.post_speed - 28.09) < 0.05, "saque dura: ya no es el de main")
	assert(absf(sv.hard.post_apex - 1.20) < 0.05, "saque dura: altura tras bote ya no es la de main")
	# Hierba: +7,7 % de velocidad horizontal tras el bote y bote más bajo.
	var ratio: float = sv.grass.post_speed / sv.hard.post_speed
	print("SAQUE hierba/dura tras bote: ratio=%.4f (+%.1f %%)" % [ratio, (ratio - 1.0) * 100.0])
	assert(absf(ratio - 0.84 / 0.78) < 0.001, "saque hierba: no acelera un 7,7 % tras el bote")
	assert(absf(sv.grass.post_speed - 30.25) < 0.05, "saque hierba: velocidad tras bote inesperada")
	assert(sv.grass.post_apex < sv.hard.post_apex - 0.1, "saque hierba: no bota más bajo")
	assert(absf(sv.grass.post_apex - 1.04) < 0.05, "saque hierba: altura tras bote inesperada")

	# Rally intacto: el vuelo del mismo golpe es idéntico en las tres
	# superficies (sin escala de tiempo de vuelo) y el bote de rally sigue
	# con los factores de siempre de cada superficie.
	var r := {}
	for surface in ["clay", "hard", "grass"]:
		r[surface] = _measure_stroke(surface)
		print("RALLY %s: apex=%.4f m t_bote=%.4f s bote=(%.4f,%.4f) vel_tras_bote=%.4f m/s apex2=%.4f m" % [
			surface, r[surface].apex, r[surface].bounce_t,
			r[surface].bounce_pos.x, r[surface].bounce_pos.y,
			r[surface].post_speed, r[surface].post_apex])
	for surface in ["clay", "grass"]:
		assert(r[surface].apex == r.hard.apex, "rally " + surface + ": vuelo cambiado")
		assert(r[surface].bounce_t == r.hard.bounce_t, "rally " + surface + ": tiempo de vuelo cambiado")
		assert(r[surface].bounce_pos == r.hard.bounce_pos, "rally " + surface + ": punto de bote cambiado")
	print("PASS serve_grass_first_bounce tierra=dura hierba+7.7% rally_intacto")
	quit(0)

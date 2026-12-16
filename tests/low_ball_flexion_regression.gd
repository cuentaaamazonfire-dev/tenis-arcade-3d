extends SceneTree
# Flexion de rodillas en bolas bajas: manda la altura de CONTACTO.
# Antes la pose miraba ball_y en vivo (la bola ya lanzada), asi que una
# bola golpeada baja perdia la flexion en cuanto salia hacia arriba.
func _initialize(): call_deferred("run")
func _setup():
	var D = load("res://scripts/main.gd").DIFF_PARAMS[1]
	var s = TennisSim.new(false, D, {"speed": 7.0, "T": 1.0, "err": 1.0}, "CPU", 1)
	s.state = "play"
	s.serve_unreturned = false
	s.ball.in_play = true
	s.ball.bounces = 1
	s.ball.last = 1
	return s
func _low_k(by: float) -> float:
	return clampf((0.95 - by) / 0.55, 0.0, 1.0)
func run():
	seed(42117)
	# Contacto bajo (0.45 m): contact_y guarda esa altura aunque la bola
	# salga lanzada hacia arriba, y la flexion es casi maxima.
	var s = _setup()
	var e = s.pl[0]
	e.near = true
	e.x = 0.0
	e.z = TennisSim.NZ - 8.0
	s.ball.x = 0.3
	s.ball.y = 0.45
	s.ball.z = e.z + 0.6
	s.ball.vz = -12.0
	s.do_hit(e, "drive", false)
	assert(absf(e.contact_y - 0.45) < 0.01, "contact_y debe ser la altura de contacto, no la de salida: " + str(e.contact_y))
	assert(_low_k(e.contact_y) > 0.9, "contacto bajo debe dar flexion casi maxima")
	print("PASS contacto bajo contact_y=", e.contact_y, " low_k=", _low_k(e.contact_y))
	# Contacto alto (1.3 m): sin flexion, aunque despues la bola caiga.
	var s2 = _setup()
	var e2 = s2.pl[0]
	e2.near = true
	e2.x = 0.0
	e2.z = TennisSim.NZ - 8.0
	s2.ball.x = 0.3
	s2.ball.y = 1.3
	s2.ball.z = e2.z + 0.6
	s2.ball.vz = -12.0
	s2.do_hit(e2, "drive", false)
	assert(absf(e2.contact_y - 1.3) < 0.01, "contact_y alto: " + str(e2.contact_y))
	assert(_low_k(e2.contact_y) == 0.0, "contacto alto no debe flexionar")
	print("PASS contacto alto sin flexion contact_y=", e2.contact_y)
	# La IA tambien guarda su altura de contacto (pose, sin cambio de juego).
	var s3 = _setup()
	var a = s3.pl[1]
	a.near = false
	a.x = 0.0
	a.z = TennisSim.NZ + 8.0
	s3.ball.last = 0
	s3.ball.x = 0.3
	s3.ball.y = 0.5
	s3.ball.z = a.z - 0.6
	s3.ball.vz = 12.0
	s3.do_hit(a, "drive", true)
	assert(absf(a.contact_y - 0.5) < 0.01, "contact_y IA: " + str(a.contact_y))
	print("PASS contact_y tambien en la IA")
	quit()

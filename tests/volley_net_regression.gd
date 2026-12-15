extends SceneTree
func _initialize(): call_deferred("run")
func _setup():
	var D = load("res://scripts/main.gd").DIFF_PARAMS[1]
	var s = TennisSim.new(false, D, {"speed": 7.0, "T": 1.0, "err": 1.0}, "CPU", 1)
	s.state = "play"
	s.serve_unreturned = false
	s.ball.in_play = true
	s.ball.bounces = 0
	s.ball.last = 1
	return s
func run():
	seed(42117)
	# Volea baja del jugador: bola sin botar a 0.55 m pegado a la red.
	var s = _setup()
	var e = s.pl[0]
	e.near = true
	e.x = 0.0
	e.z = TennisSim.NZ - 2.0
	e.vz = 0.0
	s.ball.x = 0.3
	s.ball.y = 0.55
	s.ball.z = e.z + 0.6
	s.ball.vz = -12.0
	s.do_hit(e, "drive", false)
	assert(e.kind == "volley", "volea baja humana debe ser volley, no " + e.kind)
	assert(absf(e.contact_y - 0.55) < 0.01, "contact_y debe guardar la altura del contacto")
	assert(e.vz > 1.0, "paso adelante: vz hacia la red, vz=" + str(e.vz))
	print("PASS volea baja humana + paso adelante vz=", e.vz)
	# La IA rival no cambia: misma bola baja sigue sin ser volea para ella.
	var s2 = _setup()
	var a = s2.pl[1]
	a.near = false
	a.x = 0.0
	a.z = TennisSim.NZ + 2.0
	s2.ball.last = 0
	s2.ball.x = 0.3
	s2.ball.y = 0.55
	s2.ball.z = a.z - 0.6
	s2.ball.vz = 12.0
	s2.do_hit(a, "drive", true)
	assert(a.kind != "volley", "la IA no debe cambiar: kind=" + a.kind)
	print("PASS IA sin cambio en bola baja kind=", a.kind)
	# Volea alta sigue siendo volea (comportamiento previo intacto).
	var s3 = _setup()
	var e3 = s3.pl[0]
	e3.near = true
	e3.x = 0.0
	e3.z = TennisSim.NZ - 2.0
	s3.ball.x = 0.3
	s3.ball.y = 1.4
	s3.ball.z = e3.z + 0.6
	s3.ball.vz = -12.0
	s3.do_hit(e3, "drive", false)
	assert(e3.kind == "volley")
	print("PASS volea alta intacta")
	# Recuperacion al centro de la red sin input tras volear.
	var s4 = _setup()
	var e4 = s4.pl[0]
	e4.near = true
	e4.x = 2.2
	e4.z = TennisSim.NZ - 3.6
	e4.swing = 0.0
	e4.want_t = 0.0
	e4.getup_t = 0.0
	e4.dive_t = 0.0
	e4.charging = false
	s4.ball.last = 0
	s4.ball.x = 0.0
	s4.inp.x = 0.0
	s4.inp.y = 0.0
	s4.human_control(e4, 1.0 / 60.0)
	assert(e4.tvx < 0.0, "recuperacion lateral al centro, tvx=" + str(e4.tvx))
	assert(e4.tvz > 0.0, "recuperacion en profundidad hacia la red, tvz=" + str(e4.tvz))
	print("PASS recuperacion centro red tvx=", e4.tvx, " tvz=", e4.tvz)
	quit()

extends SceneTree
# El rival te lee el patrón: si el jugador repite drives claros a un lado,
# la CPU se desplaza hacia ahí al recolocarse y arranca antes si repites;
# variar al otro lado la pilla a contrapié (reacción más lenta). Sin patrón
# (control) y en demo no cambia nada. Espejado en ambos extremos, tol. 0,02 m.

func _initialize() -> void:
	call_deferred("run")

func _sim(demo: bool) -> TennisSim:
	var s := TennisSim.new(demo, {"speed": 6.5, "react": 0.3, "err": 0.45, "miss": 0.1, "risk": 0.5, "attack": 0.5, "serve_lo": 40.0, "serve_hi": 46.0}, {"speed": 7.0, "T": 1.0, "err": 0.0}, "CPU", 1)
	s.state = "play"
	s.serve_stage = "rally"
	s.serve_unreturned = false
	return s

func _feed(s: TennisSim, side: float, n: int) -> void:
	# Drives humanos claros hacia `side` (mundo) desde el fondo.
	for i in n:
		var e = s.pl[0]
		e.aim_lx = side
		e.x = 0.0
		e.z = 0.0 if e.near else s.L
		e.speed = 0.0
		e.charge_pow = 1.0
		s.ball.x = 0.0
		s.ball.y = 1.1
		s.ball.z = e.z + (0.6 if e.near else -0.6)
		s.ball.vx = 0.0
		s.ball.vy = 0.0
		s.ball.vz = 0.0
		s.ball.bounces = 1
		s.ball.in_play = true
		s.ball.last = 1
		s.do_hit(e, "drive", false)

func run() -> void:
	seed(12345)
	# Control: sin patrón no hay desplazamiento ni factor de reacción.
	var c := _sim(false)
	assert(c._read_shade(c.pl[1]) == 0.0)
	assert(c._read_react_factor(c.pl[1], 3.0) == 1.0)
	_feed(c, 1.0, 2)
	assert(c._read_shade(c.pl[1]) == 0.0, "2 golpes no son patrón")

	# Patrón a la derecha (mundo +x), CPU al fondo lejano.
	var s := _sim(false)
	_feed(s, 1.0, 8)
	var shade_r: float = s._read_shade(s.pl[1])
	var f_same: float = s._read_react_factor(s.pl[1], 3.0)
	var f_opp: float = s._read_react_factor(s.pl[1], -3.0)
	print("READ shade_r=", shade_r, " f_same=", f_same, " f_opp=", f_opp, " tend=", s.read_tend, " n=", s.read_n)
	assert(shade_r > 0.45 and shade_r <= 0.85, "desplaza hacia el lado repetido, sin pasarse")
	assert(f_same < 0.92, "repetir: arranca antes")
	assert(f_opp > 1.10, "variar: a contrapié")
	assert(s._read_react_factor(s.pl[1], 0.5) == 1.0, "bola central sin lectura")

	# Integración: al recolocarse (bola suya en vuelo) su casa va sombreada.
	var cpu = s.pl[1]
	cpu.x = 0.0
	cpu.z = s.L + 1.0
	cpu.appr_t = 0.0
	s.ball.last = 1
	s.ball.in_play = true
	s.ball.x = 0.0
	s.ball.z = s.NZ
	s.ball.vz = -10.0
	s.ai_control(cpu, 1.0 / 60.0)
	print("READ home tvx=", cpu.tvx)
	assert(cpu.tvx > 0.5, "se recoloca hacia el lado leído")

	# Espejado: patrón a la izquierda desplaza lo mismo al otro lado.
	var s2 := _sim(false)
	_feed(s2, -1.0, 8)
	var shade_l: float = s2._read_shade(s2.pl[1])
	print("READ shade_l=", shade_l)
	assert(absf(shade_l + shade_r) < 0.02, "espejado lateral")

	# Cambio de lado: mismo patrón relativo (a su derecha vista desde su
	# fondo) tras cruzar; el desplazamiento en mundo se invierte igual.
	var s3 := _sim(false)
	s3.pl[0].near = false
	s3.pl[1].near = true
	_feed(s3, -1.0, 8)
	var shade_swap: float = s3._read_shade(s3.pl[1])
	print("READ shade_swap=", shade_swap)
	assert(absf(shade_swap + shade_r) < 0.02, "espejado tras cambio de lado")

	# Adaptación: variar de verdad deshace la lectura en pocos golpes.
	_feed(s, -1.0, 4)
	var shade_after: float = s._read_shade(s.pl[1])
	print("READ shade_after_vary=", shade_after)
	assert(absf(shade_after) < shade_r * 0.65, "variar deshace el patrón leído")

	# Demo: no aprende (CPU contra CPU idéntica a main por construcción).
	var d := _sim(true)
	_feed(d, 1.0, 8)
	assert(d.read_n == 0 and d._read_shade(d.pl[1]) == 0.0)

	# Agregado demo 3 semillas x 60 s: peloteos en banda normal.
	for sd in [11, 22, 33]:
		seed(sd)
		var dm := _sim(true)
		dm.state = "serve"
		dm.serve_stage = "ready"
		dm.cpu_serve_at = 0.1
		var hits := 0
		var pts := 0
		for i in 3600:
			dm.update(1.0 / 60.0)
			for ev in dm.events:
				if ev.get("t") == "hit":
					hits += 1
			dm.events.clear()
		print("READ demo seed=", sd, " hits=", hits)
		assert(hits > 15 and hits < 400)
	print("PASS rival reads pattern")
	quit()

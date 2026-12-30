extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var d = load("res://scripts/main.gd").DIFF_PARAMS[1]
	seed(81520)
	var sim = TennisSim.new(false, d, {"speed": 7.0, "T": 1.0, "err": 1.0}, "CPU", 1)
	var b = sim.ball
	b.held = false
	b.in_play = true
	b.serving = false
	b.last = 1
	b.bounces = 1
	sim.state = "play"
	sim.pl[0].x = 0.0
	sim.pl[0].z = 2.0
	b.x = 0.55
	b.y = 1.20
	b.z = 3.0
	b.vz = -16.0
	b.trail.append(Vector3(1, 1, 5))
	sim.do_hit(sim.pl[0], "drive", false)
	assert(b.last == 0 and b.trail.is_empty())
	sim.step_ball(1.0 / 120.0)
	assert(b.trail.size() == 1)
	print("PASS estela de golpe nuevo")

	for curve in [0.0, 1.8, -1.8]:
		b.x = 0.25
		b.y = 1.2
		b.z = 3.0
		b.vx = 2.0
		b.vy = 5.0
		b.vz = 24.0
		b.curve = curve
		b.bounces = 0
		b.in_play = true
		b.last = 0
		sim.pl[0].z = -3.0
		sim.pl[1].z = 24.0
		sim.events.clear()
		var estimate: Dictionary = sim.predict_bounce(true)
		assert(estimate.ok)
		for i in 160:
			sim.step_ball(1.0 / 120.0)
			if b.bounces > 0 or not b.in_play:
				break
		var error: float = INF
		for ev in sim.events:
			if ev.t == "bounce":
				error = Vector2(ev.x, ev.z).distance_to(Vector2(estimate.x, estimate.z))
				break
		assert(error < 0.001)
		print("PASS marca de bote curva=", curve, " error=", error)
	b.in_play = true
	b.y = 0.7
	b.z = TennisSim.NZ - 0.5
	b.vz = 24.0
	b.vy = 0.0
	b.bounces = 0
	assert(not sim.predict_bounce(true).ok)
	print("PASS sin marca al anticipar choque con la red")
	quit()

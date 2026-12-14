extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var difficulty = load("res://scripts/main.gd").DIFF_PARAMS[1]
	var counts: Array[int] = [0, 0]
	for frame in range(1, 61):
		seed(42117)
		var sim = TennisSim.new(false, difficulty, {"speed": 7.0, "T": 1.0, "err": 1.0}, "CPU", 1)
		sim.toss_ball()
		for substep in frame * 2:
			sim.step_ball(1.0 / 120.0)
		var q: float = 1.0 - clampf(absf(sim.ball.toss_t - 0.5) / 0.45, 0.0, 1.0)
		var contact = MatchView.serve_contact_cue(q, sim.ball.y)
		var expected_perfect = contact and q >= MatchView.SERVE_PERFECT_Q
		sim.inp.hit = true
		sim.human_control(sim.pl[0], 0.0)
		var did_serve: bool = sim.serve_stage == "hit" and sim.ball.in_play
		if contact != did_serve:
			push_error("Medidor y saque discrepan en el fotograma %d" % frame)
			quit(1)
			return
		# Solo en verde (MAX) se saca; fuera, pulsar es falta.
		counts[1 if expected_perfect else 0] += 1
	if counts.min() <= 0:
		quit(1)
		return
	print("PASS medidor: espera=%d, máximo=%d" % counts)
	quit()

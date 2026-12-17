extends SceneTree
# Personaje vivo, prueba controlada sobre la figura:
# - En espera la pelvis bota (sube y baja) con los pies plantados.
# Solo pose: la simulacion no cambia.
func _initialize() -> void:
	call_deferred("run")

func _body_y(f) -> float:
	return (f.skel.global_transform * f._current_global_pose(f.skel.find_bone("Body")).origin).y

func run() -> void:
	var h = load("res://scripts/main.gd").new()
	h._register_inputs()
	seed(42117)
	var m = MatchView.new()
	m.set_meta("surface", "hard")
	m.setup({"demo": true, "surface": "hard", "AIP": h.DIFF_PARAMS[1], "sets_to_win": 1})
	root.add_child(m)
	m.set_physics_process(false)
	await process_frame
	var f = m.rigs[0]
	var e = m.sim.pl[0]
	f.approach_active = false
	f.serve_ready = false
	f.celeb_t = 0.0
	e.near = true
	e.x = 0.0
	e.z = 0.0
	e.vx = 0.0
	e.vz = 0.0
	e.speed = 0.0
	e.swing = 0.0
	e.want_t = 0.0
	e.prep_t = 0.0
	e.split_t = 0.0
	e.dive_t = 0.0
	e.getup_t = 0.0
	e.wait_serve = false
	e.kind = "drive"
	var y_lo: float = INF
	var y_hi: float = -INF
	var foot_lo: float = INF
	for i in 240:
		f.update_from_sim(e, 1.0 / 60.0)
		if i >= 90:
			y_lo = minf(y_lo, _body_y(f))
			y_hi = maxf(y_hi, _body_y(f))
			for bn in ["Foot_L", "Foot_R"]:
				foot_lo = minf(foot_lo, (f.skel.global_transform * f._current_global_pose(f.skel.find_bone(bn)).origin).y)
	print("READY_BOUNCE pelvis_range=", y_hi - y_lo, " foot_low=", foot_lo, " state=", f.state)
	assert(f.state == "Idle_Sword")
	assert(y_hi - y_lo > 0.025)  # base sin bote: ~0,014 m del clip Idle
	assert(foot_lo > -0.05)
	print("PASS ready bounce")
	m._amb.stop()
	m.queue_free()
	await process_frame
	h.free()
	quit()

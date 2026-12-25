extends SceneTree
# Plantada al invertir la carrera en profundidad (dejada -> globo).
# Sim: cruza cero antes y se pasa menos, sin cambiar recta ni arranque.
# Pose final en camara de juego: la inclinacion deja de apuntar al lado
# viejo durante la frenada. Invariantes: pies no bajo la pista,
# longitudes de segmento intactas.
func _initialize() -> void:
	call_deferred("run")

func _sim_case(demo: bool, id: int, v0: float, tv: float) -> Dictionary:
	var s = TennisSim.new(demo, {}, {}, "CPU", 1)
	s.state = "play"
	s.ball.in_play = false
	var e = s.pl[id]
	e.near = true
	e.x = 0.0
	e.z = 5.0
	e.vx = 0.0
	e.vz = v0
	e.speed = absf(v0)
	e.swing = 0.0
	e.want_t = 0.0
	e.recov = 0.0
	e.dive_t = 0.0
	e.getup_t = 0.0
	e.stumble_t = 0.0
	e.idle_t = 0.0
	e.burst = 0.0
	e.split_boost = 0.0
	var cross: float = -1.0
	var zext: float = e.z
	var turned: bool = false
	for i in 60:
		e.tvx = 0.0
		e.tvz = tv
		s.update_player(e, 1.0 / 60.0)
		if v0 > 0.0:
			zext = maxf(zext, e.z)
		elif v0 < 0.0:
			zext = minf(zext, e.z)
		turned = turned or e.turnz_t > 0.0
		if cross < 0.0 and v0 != 0.0 and signf(e.vz) != signf(v0):
			cross = (i + 1) / 60.0
	return {"cross": cross, "overshoot": absf(zext - 5.0), "vz": e.vz, "turned": turned}

func _wp(f, bn: String) -> Vector3:
	return f.skel.global_transform * f._current_global_pose(f.skel.find_bone(bn)).origin

func _pose_pass(m, f, e, with_turn: bool) -> Dictionary:
	e.near = true
	e.x = 0.0
	e.z = 5.0
	e.vx = 0.0
	e.swing = 0.0
	e.want_t = 0.0
	e.prep_t = 0.0
	e.split_t = 0.0
	e.dive_t = 0.0
	e.getup_t = 0.0
	e.wait_serve = false
	e.kind = "drive"
	e.tvx = 0.0
	e.tvz = -6.0
	e.turnz_dir = -1.0
	f.rotation = Vector3.ZERO
	var dy_early: float = 0.0
	var foot_low: float = INF
	var chain_max: float = 0.0
	for i in 37:
		var t: float = i / 60.0
		e.vz = lerpf(6.0, -6.0, clampf(t / 0.6, 0.0, 1.0))
		e.speed = absf(e.vz)
		e.turnz_t = maxf(0.0, 0.28 - t) if with_turn else 0.0
		e.z += e.vz / 60.0
		f.update_from_sim(e, 1.0 / 60.0)
		if i == 12:
			dy_early = f.rotation.x
		for bn in ["Foot_L", "Foot_R"]:
			foot_low = minf(foot_low, _wp(f, bn).y)
		for side in ["L", "R"]:
			for chain in [["UpperArm_", "LowerArm_", "Wrist_"], ["UpperLeg_", "LowerLeg_", "Foot_"]]:
				for pair in 2:
					var a: int = f.skel.find_bone(chain[pair] + side)
					var b: int = f.skel.find_bone(chain[pair + 1] + side)
					chain_max = maxf(chain_max, absf(f._current_global_pose(a).origin.distance_to(f._current_global_pose(b).origin) - f._skin_bind[a].origin.distance_to(f._skin_bind[b].origin)))
	return {"dy": dy_early, "foot_low": foot_low, "chain_max": chain_max}

func run() -> void:
	var human: Dictionary = _sim_case(false, 0, 7.0, -7.0)
	var human_back: Dictionary = _sim_case(false, 0, -7.0, 7.0)
	var cpu: Dictionary = _sim_case(true, 1, 7.0, -7.0)
	var straight: Dictionary = _sim_case(false, 0, 7.0, 7.0)
	var start: Dictionary = _sim_case(false, 0, 0.0, -7.0)
	print("DEPTH_TURN human=", human, " back=", human_back, " cpu=", cpu, " straight=", straight, " start=", start)
	# Main sin plantada: humano cruzaba a 0,117 s pasandose 0,300 m;
	# CPU a 0,133 s y 0,401 m. Banda: ni lo viejo ni giro instantaneo.
	assert(human.turned and human_back.turned and cpu.turned)
	assert(human.cross > 0.05 and human.cross <= 0.10)
	assert(human.overshoot > 0.10 and human.overshoot <= 0.25)
	assert(human_back.cross <= 0.10 and human_back.overshoot <= 0.25)
	assert(cpu.cross > 0.05 and cpu.cross <= 0.117)
	assert(cpu.overshoot <= 0.34)
	assert(not straight.turned and not start.turned)
	# Recta y arranque identicos a main (vz final medido sin la pieza).
	assert(absf(straight.vz - 6.8379923556336) < 0.0001)
	assert(absf(start.vz - -6.86128844606801) < 0.0001)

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
	var control: Dictionary = _pose_pass(m, f, e, false)
	var turned_pose: Dictionary = _pose_pass(m, f, e, true)
	print("DEPTH_TURN screen_dy_020 control=", control.dy, " turned=", turned_pose.dy, " foot_low=", turned_pose.foot_low, " chain_max=", turned_pose.chain_max, " state=", f.state)
	# La inclinacion del nodo deja de apuntar a la red al invertir hacia
	# atras (efecto sutil desde detras; el efecto jugable es el tiempo
	# de cruce y la pasada medidos arriba, no la pose).
	assert(turned_pose.dy < control.dy - 0.05)
	assert(turned_pose.foot_low > -0.05)
	assert(turned_pose.chain_max < 0.001)
	print("PASS depth turn")
	m._amb.stop()
	m.queue_free()
	await process_frame
	h.free()
	quit()

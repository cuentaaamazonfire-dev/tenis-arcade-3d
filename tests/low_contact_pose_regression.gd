extends SceneTree
# Partida real, misma pelota/entrada. El control solo enmascara contact_y
# despues del golpe para medir la contribucion de la pose (no del simulador).
class Probe extends MatchView:
	var mask_contact := false
	var measured_y := -1.0
	func drain_events() -> void:
		for ev in sim.events:
			if ev.t == "hit" and ev.id == 0:
				measured_y = sim.pl[0].contact_y
				if mask_contact: sim.pl[0].contact_y = 1.0
		super.drain_events()

func _initialize() -> void:
	call_deferred("run")

func fixture(y: float, x: float, mask: bool, difficulty: Dictionary) -> Array:
	var m := Probe.new()
	m.mask_contact = mask
	m.set_meta("surface", "clay")
	m.set_meta("tod", 0)
	m.set_meta("quality", 0)
	m.setup({"demo": false, "surface": "clay", "AIP": difficulty, "sets_to_win": 1})
	root.add_child(m)
	m.set_physics_process(false)
	await process_frame
	seed(42117)
	var s = m.sim
	var p = s.pl[0]
	var b = s.ball
	var f = m.rigs[0]
	p.x = 0.0; p.z = 2.0; p.near = true
	s.pl[1].near = false; s.pl[1].x = 8.0
	s.state = "play"; s.state_t = 1.0; s.serve_unreturned = false; s.serve_stage = "rally"
	b.x = x; b.z = 2.85; b.y = y; b.vx = 0.0; b.vy = -1.0; b.vz = -12.0
	b.bounces = 1; b.held = false; b.toss = false; b.in_play = true; b.last = 1
	Input.action_press("hit")
	m._physics_process(1.0 / 60.0)
	Input.action_release("hit")
	assert(absf(m.measured_y - y) < 0.00001, "La altura debe ser la del contacto real")
	var rows: Array = []
	for frame in 16:
		var world: Transform3D = f.skel.global_transform
		var hips: Vector3 = world * f._current_global_pose(f.skel.find_bone("Body")).origin
		var sole_y := INF
		for side in ["L", "R"]:
			var idx: int = f.skel.find_bone("Foot_" + side)
			var foot: Transform3D = world * f._current_global_pose(idx)
			for pt in f._foot_points[idx]: sole_y = minf(sole_y, (foot * pt).y)
		var hand: Transform3D = f._current_global_pose(f.racket_hand_idx)
		var sweet: Vector3 = world * (hand * (f._fist_center_hand + f.grip_basis.y * 0.57 / f.CHAR_SCALE))
		rows.append([hips, sole_y, sweet.distance_to(f.visual_contact), b.x, b.y, b.z, b.vx, b.vy, b.vz])
		m._physics_process(1.0 / 60.0)
	m._amb.stop()
	m.queue_free()
	await process_frame
	return rows

func run() -> void:
	var host = load("res://scripts/main.gd").new()
	host._register_inputs()
	for x in [-0.55, 0.55]:
		for y in [0.45, 1.3]:
			var ctrl := await fixture(y, x, true, host.DIFF_PARAMS[1])
			var pose := await fixture(y, x, false, host.DIFF_PARAMS[1])
			var max_drop := 0.0
			var max_sole_delta := 0.0
			for frame in pose.size():
				var drop: float = ctrl[frame][0].y - pose[frame][0].y
				max_drop = maxf(max_drop, drop)
				max_sole_delta = maxf(max_sole_delta, absf(pose[frame][1] - ctrl[frame][1]))
				assert(pose[frame].slice(3) == ctrl[frame].slice(3), "La pose no puede cambiar la trayectoria")
				if y > 1.0: assert(pose[frame] == ctrl[frame], "El golpe alto debe quedar intacto")
			assert(max_sole_delta < 0.002, "Las plantas deben conservar la altura")
			assert(pose[0][2] < 0.005, "La raqueta debe alcanzar el contacto")
			if y < 0.50:
				assert(ctrl[0][0].y - pose[0][0].y > 0.01)
				assert(max_drop > 0.07 and max_drop <= 0.10)
			print("PASS pose contacto y=", y, " x=", x, " pelvis_bajada_m=", max_drop, " suelo_delta_m=", max_sole_delta, " error_raqueta_m=", pose[0][2])
	host.free()
	quit()

extends SceneTree
# Flexion en bolas bajas, medida en la pose FINAL (tras todos los pases):
# - contact_y guarda la altura de contacto, no la de salida.
# - Con contacto bajo la pelvis baja de verdad (>=5 cm frente a contacto
#   alto, misma pose de golpe) y los pies siguen en el suelo.
# La version anterior solo guardaba el dato: _articulated_ground
# reconstruia la pose desde el clip y _ground_final_pose reasentaba los
# pies, asi que los huesos salian identicos a main.
func _initialize() -> void:
	call_deferred("run")

func _bone_y(f, bn: String) -> float:
	return (f.skel.global_transform * f._current_global_pose(f.skel.find_bone(bn)).origin).y

func _setup_sim():
	var D = load("res://scripts/main.gd").DIFF_PARAMS[1]
	var s = TennisSim.new(false, D, {"speed": 7.0, "T": 1.0, "err": 1.0}, "CPU", 1)
	s.state = "play"
	s.serve_unreturned = false
	s.ball.in_play = true
	s.ball.bounces = 1
	s.ball.last = 1
	return s

func run() -> void:
	seed(42117)
	# contact_y: altura de contacto aunque la bola salga hacia arriba.
	var s = _setup_sim()
	var e0 = s.pl[0]
	e0.near = true
	e0.x = 0.0
	e0.z = TennisSim.NZ - 8.0
	s.ball.x = 0.3
	s.ball.y = 0.45
	s.ball.z = e0.z + 0.6
	s.ball.vz = -12.0
	s.do_hit(e0, "drive", false)
	assert(absf(e0.contact_y - 0.45) < 0.01, "contact_y debe ser la altura de contacto: " + str(e0.contact_y))
	print("PASS contact_y=", e0.contact_y)

	# Pose final: mismo golpe, contacto bajo contra contacto alto.
	var h = load("res://scripts/main.gd").new()
	h._register_inputs()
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
	e.want_t = 0.0
	e.prep_t = 0.0
	e.split_t = 0.0
	e.dive_t = 0.0
	e.getup_t = 0.0
	e.wait_serve = false
	e.kind = "drive"
	e.hit_side = "fore"
	var measured := {}
	for cy in [1.3, 0.45, 1.3]:  # alto otra vez: descarta efecto del orden/edad de la figura
		e.contact_y = cy
		for i in 90:
			e.swing = 0.34 * (1.0 - 0.47)  # kk = CONTACT_K, pico de la flexion
			f.update_from_sim(e, 1.0 / 60.0)
		measured[cy] = {
			"body": _bone_y(f, "Body"),
			"knee_l": _bone_y(f, "LowerLeg_L"),
			"knee_r": _bone_y(f, "LowerLeg_R"),
			"foot_l": _bone_y(f, "Foot_L"),
			"foot_r": _bone_y(f, "Foot_R"),
			"wrist_r": _bone_y(f, "Wrist_R"),
		}
		print("LOW_FLEX contact_y=", cy, " ", measured[cy])
	var drop: float = measured[1.3].body - measured[0.45].body
	print("LOW_FLEX pelvis_drop=", drop)
	if drop <= 0.05:
		push_error("la pelvis debe bajar con contacto bajo, baja " + str(drop))
		quit(1)
		return
	for side in ["foot_l", "foot_r"]:
		if absf(measured[0.45][side] - measured[1.3][side]) >= 0.03:
			push_error("el pie " + side + " debe seguir plantado: " + str(measured[0.45][side]) + " vs " + str(measured[1.3][side]))
			quit(1)
			return
	if absf(measured[0.45].wrist_r - measured[1.3].wrist_r) >= 0.03:
		push_error("la mano de la raqueta no debe bajar con el cuerpo: " + str(measured[0.45].wrist_r) + " vs " + str(measured[1.3].wrist_r))
		quit(1)
		return
	print("PASS low ball flexion visible, pelvis_drop=", drop)
	m._amb.stop()
	m.queue_free()
	await process_frame
	h.free()
	quit()

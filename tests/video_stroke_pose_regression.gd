extends SceneTree
# Pose FINAL tras todos los pases en partida demo determinista (semilla 42117),
# contra los valores medidos en main 9e2ee03 con la misma sonda:
# preparacion derecha sep -29,9 grados y pelvis 0,845 m; seguimiento derecha
# +0,20 s sep +34,8; seguimiento reves +0,20 s sep -25,2.
func _initialize(): call_deferred("run")
func bone(f, n):
	return f.skel.global_transform * f._current_global_pose(f.skel.find_bone(n)).origin
func yaw(v): return rad_to_deg(atan2(v.x, v.z))
func angdiff(a, b):
	var d = a - b
	while d > 180.0: d -= 360.0
	while d < -180.0: d += 360.0
	return d
func sep(f):
	var sl = bone(f, "UpperArm_L"); var sr = bone(f, "UpperArm_R")
	var hl = bone(f, "UpperLeg_L"); var hr = bone(f, "UpperLeg_R")
	return angdiff(yaw(sl - sr), yaw(hl - hr))
func avg(rows):
	var s = 0.0
	for r in rows: s += r
	return s / maxf(1.0, rows.size())
func run():
	var host = load("res://scripts/main.gd").new(); host._register_inputs()
	seed(42117)
	var mv = MatchView.new(); mv.set_meta("surface", "hard")
	mv.setup({"demo": true, "surface": "hard", "AIP": host.DIFF_PARAMS[1], "sets_to_win": 1})
	root.add_child(mv); mv.set_physics_process(false); await process_frame; seed(42117)
	var last = [0.0, 0.0]
	var track = [{}, {}]
	var prep_sep: Array = []
	var prep_pelvis: Array = []
	var fore_follow: Array = []
	var back_follow: Array = []
	var max_contact_err = 0.0
	for i in 3600:
		mv._physics_process(1.0 / 60.0)
		for k in 2:
			var e = mv.sim.pl[k]; var f = mv.rigs[k]
			if e.swing > last[k]:
				track[k] = {"kind": e.kind, "side": e.hit_side, "age": 0}
			if not track[k].is_empty():
				var age = int(track[k].age)
				if age == 0 and f.has_visual_contact and track[k].kind == "drive":
					var hand = f._current_global_pose(f.racket_hand_idx)
					var sweet = f.skel.global_transform * (hand * (f._fist_center_hand + f.grip_basis.y * 0.57 / f.CHAR_SCALE))
					max_contact_err = maxf(max_contact_err, sweet.distance_to(f.visual_contact))
				if age == 12 and track[k].kind == "drive":
					if track[k].side == "fore": fore_follow.append(sep(f))
					else: back_follow.append(sep(f))
				track[k].age = age + 1
				if age > 45: track[k] = {}
			elif f.approach_active and f._prep_side_set and not f._prep_side_back and e.speed < 2.5 \
					and f.approach_time > 0.2 and f.approach_time < 0.3:
				prep_sep.append(sep(f))
				prep_pelvis.append(bone(f, "Body").y)
			last[k] = e.swing
	print("VIDEO_STROKE prep_sep=", avg(prep_sep), " n=", prep_sep.size(),
		" prep_pelvis=", avg(prep_pelvis),
		" fore_follow_sep=", avg(fore_follow), " n=", fore_follow.size(),
		" back_follow_sep=", avg(back_follow), " n=", back_follow.size(),
		" max_contact_err=", max_contact_err)
	assert(prep_sep.size() >= 10 and fore_follow.size() >= 8 and back_follow.size() >= 5)
	assert(avg(prep_sep) < -40.0, "La carga de derecha debe enrollar hombros contra cadera")
	assert(avg(prep_pelvis) < 0.81, "La carga debe bajar la pelvis sobre las piernas")
	assert(avg(fore_follow) > 48.0, "El seguimiento de derecha debe cruzar el cuerpo")
	assert(avg(back_follow) < -40.0, "El seguimiento de reves debe cruzar el cuerpo")
	assert(max_contact_err < 0.005, "La raqueta debe seguir llegando al contacto")
	mv._amb.stop(); mv.queue_free(); host.free(); await process_frame
	print("PASS video stroke pose regression")
	quit()

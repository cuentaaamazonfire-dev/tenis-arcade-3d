extends SceneTree
# Pose FINAL tras todos los pases en partida demo determinista (semilla 42117),
# contra los valores medidos en main 9e2ee03 con la misma sonda: trofeo sep
# -11,9 grados, pelvis 0,890 m, mano del lanzamiento 1,80 m; contacto pelvis
# 1,17 m; seguimiento +0,35 s sep +26,7.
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
	var toss_sep: Array = []
	var toss_pelvis: Array = []
	var toss_hand: Array = []
	var contact_pelvis: Array = []
	var contact_hand: Array = []
	var follow_sep: Array = []
	for i in 3600:
		mv._physics_process(1.0 / 60.0)
		for k in 2:
			var e = mv.sim.pl[k]; var f = mv.rigs[k]
			if e.swing > last[k]:
				track[k] = {"kind": e.kind, "age": 0}
			if not track[k].is_empty():
				var age = int(track[k].age)
				if track[k].kind == "serve" and age == 0:
					contact_pelvis.append(bone(f, "Body").y)
					contact_hand.append(bone(f, "Wrist_R").y)
				if track[k].kind == "serve" and age == 21:
					follow_sep.append(sep(f))
				track[k].age = age + 1
				if age > 45: track[k] = {}
			if f.serve_toss > 0.45 and f.serve_toss < 0.7:
				toss_sep.append(sep(f))
				toss_pelvis.append(bone(f, "Body").y)
				toss_hand.append(bone(f, "Wrist_L").y)
			last[k] = e.swing
	print("VIDEO_OVERHEAD toss_sep=", avg(toss_sep), " n=", toss_sep.size(),
		" toss_pelvis=", avg(toss_pelvis), " toss_hand=", avg(toss_hand),
		" contact_pelvis=", avg(contact_pelvis), " n=", contact_pelvis.size(),
		" contact_hand=", avg(contact_hand),
		" follow_sep=", avg(follow_sep), " n=", follow_sep.size())
	assert(toss_sep.size() >= 30 and contact_pelvis.size() >= 3 and follow_sep.size() >= 3)
	assert(avg(toss_sep) < -20.0, "El trofeo debe enrollar hombros contra cadera")
	assert(avg(toss_pelvis) < 0.86, "El trofeo debe cargar las piernas bajando la pelvis")
	assert(avg(toss_hand) > 1.90, "El brazo del lanzamiento debe apuntar arriba")
	assert(avg(contact_pelvis) > 1.21, "El contacto debe llegar en salto")
	assert(avg(contact_hand) > 2.20, "La mano debe contactar en extension plena")
	assert(avg(follow_sep) > 42.0, "El aterrizaje debe rotar hombros contra cadera")
	mv._amb.stop(); mv.queue_free(); host.free(); await process_frame
	print("PASS video overhead pose regression")
	quit()

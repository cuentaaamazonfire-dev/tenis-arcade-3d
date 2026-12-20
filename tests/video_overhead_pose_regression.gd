extends SceneTree
# Pose FINAL tras todos los pases en partida demo determinista (semilla 42117),
# 7200 frames. Contra main 9e2ee03 con la misma sonda: trofeo sep -11,9 grados,
# pelvis 0,890 m, mano del lanzamiento 1,80 m; contacto de saque pelvis 1,152 m,
# codo 157,0 grados, seguimiento +0,35 s sep +26,7. La rama original del trofeo
# subia la pelvis a 1,234 m pero doblaba el codo a 114,7 grados y estiraba la
# pantorrilla izquierda +8,6 cm al aterrizar (tambien en el remate).
# Codo: angulo en LowerArm_R entre UpperArm_R y Wrist_R en el primer frame de
# swing (contacto), 180 = brazo recto. Pierna: desviacion de los segmentos
# muslo (UpperLeg-LowerLeg) y pantorrilla (LowerLeg-Foot) frente a su longitud
# en reposo (bind * CHAR_SCALE), peor caso barriendo contacto+0..45 frames.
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
func ang_at(a, b, c):
	return rad_to_deg(acos(clampf((a - b).normalized().dot((c - b).normalized()), -1.0, 1.0)))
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
	var contact_elbow: Array = []
	var contact_head_err: Array = []
	var contact_shaft: Array = []
	var follow_sep: Array = []
	var smash_elbow: Array = []
	var smash_pelvis: Array = []
	var leg_dev_max: float = 0.0
	for i in 7200:
		mv._physics_process(1.0 / 60.0)
		for k in 2:
			var e = mv.sim.pl[k]; var f = mv.rigs[k]
			if e.swing > last[k] and e.kind in ["serve", "smash"]:
				track[k] = {"kind": e.kind, "age": 0}
			if not track[k].is_empty():
				var age = int(track[k].age)
				for side in ["L", "R"]:
					var hip = bone(f, "UpperLeg_" + side)
					var knee = bone(f, "LowerLeg_" + side)
					var foot = bone(f, "Foot_" + side)
					var hi = f.skel.find_bone("UpperLeg_" + side)
					var ki = f.skel.find_bone("LowerLeg_" + side)
					var fi = f.skel.find_bone("Foot_" + side)
					var rest_thigh = f._skin_bind[hi].origin.distance_to(f._skin_bind[ki].origin) * f.CHAR_SCALE
					var rest_shin = f._skin_bind[ki].origin.distance_to(f._skin_bind[fi].origin) * f.CHAR_SCALE
					leg_dev_max = maxf(leg_dev_max, absf(hip.distance_to(knee) - rest_thigh))
					leg_dev_max = maxf(leg_dev_max, absf(knee.distance_to(foot) - rest_shin))
				if age == 0:
					var sh = bone(f, "UpperArm_R")
					var el = bone(f, "LowerArm_R")
					var w = bone(f, "Wrist_R")
					var rp = f._current_global_pose(f.racket_hand_idx)
					var head = f.skel.global_transform * (rp * (f._fist_center_hand + f.grip_basis.y * 0.57 / f.CHAR_SCALE))
					if track[k].kind == "serve":
						contact_pelvis.append(bone(f, "Body").y)
						contact_hand.append(w.y)
						contact_elbow.append(ang_at(sh, el, w))
						contact_head_err.append(head.distance_to(f._serve_contact))
						contact_shaft.append(rad_to_deg(acos(clampf((w - el).normalized().dot((head - w).normalized()), -1.0, 1.0))))
					else:
						smash_elbow.append(ang_at(sh, el, w))
						smash_pelvis.append(bone(f, "Body").y)
				if track[k].kind == "serve" and age == 21:
					follow_sep.append(sep(f))
				track[k].age = age + 1
				if age > 45: track[k] = {}
			if f.serve_toss > 0.45 and f.serve_toss < 0.7:
				toss_sep.append(sep(f))
				toss_pelvis.append(bone(f, "Body").y)
				toss_hand.append(bone(f, "Wrist_L").y)
			last[k] = e.swing
	print("VIDEO_OVERHEAD toss_sep=%.2f n=%d toss_pelvis=%.3f toss_hand=%.3f contact_pelvis=%.3f n=%d contact_hand=%.3f contact_elbow=%.2f min=%.2f head_err=%.4f max=%.4f shaft_fore=%.2f follow_sep=%.2f n=%d smash_elbow=%.2f smash_pelvis=%.3f n_smash=%d leg_dev_max=%.5f" % [
		avg(toss_sep), toss_sep.size(), avg(toss_pelvis), avg(toss_hand),
		avg(contact_pelvis), contact_pelvis.size(), avg(contact_hand),
		avg(contact_elbow), contact_elbow.min(), avg(contact_head_err), contact_head_err.max(),
		avg(contact_shaft), avg(follow_sep), follow_sep.size(),
		avg(smash_elbow), avg(smash_pelvis), smash_elbow.size(), leg_dev_max])
	assert(toss_sep.size() >= 30 and contact_pelvis.size() >= 6 and follow_sep.size() >= 6 and smash_elbow.size() >= 2)
	assert(avg(toss_sep) < -20.0, "El trofeo debe enrollar hombros contra cadera")
	assert(avg(toss_pelvis) < 0.86, "El trofeo debe cargar las piernas bajando la pelvis")
	assert(avg(toss_hand) > 1.90, "El brazo del lanzamiento debe apuntar arriba")
	assert(avg(contact_pelvis) > 1.21, "El contacto debe llegar en salto, conservando la ganancia sobre main (1,152)")
	assert(avg(contact_hand) > 2.20, "La mano debe contactar en extension plena")
	assert(avg(contact_elbow) > 145.0 and contact_elbow.min() > 140.0, "El codo no debe doblarse al golpear (main 157, original 116)")
	assert(avg(contact_shaft) < 35.0, "La raqueta debe seguir la linea del antebrazo (main 28, original 49)")
	assert(contact_head_err.max() < 0.008, "La cabeza de la raqueta debe seguir en la bola")
	assert(leg_dev_max < 0.002, "Ningun segmento de pierna debe deformarse al aterrizar (original +8,6 cm)")
	assert(avg(follow_sep) > 42.0, "El aterrizaje debe rotar hombros contra cadera")
	assert(avg(smash_elbow) > 50.0 and avg(smash_elbow) < 75.0, "El contacto del remate queda como en main (62,3)")
	mv._amb.stop(); mv.queue_free(); host.free(); await process_frame
	print("PASS video overhead pose regression")
	quit()

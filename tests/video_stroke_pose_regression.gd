extends SceneTree
# Pose FINAL tras todos los pases en partida demo determinista (semilla 42117),
# capa de golpeo del video rescatada SOLO para la derecha. Valores medidos con
# esta misma sonda en main 9e2ee03 y en la rama original ff76b22:
#   preparacion derecha sep -30,0 grados y pelvis 0,847 m (original: -41,7 / 0,809)
#   seguimiento derecha +0,20 s sep +34,7 (original: +58,8)
#   seguimiento reves +0,20 s sep -25,1 (original: -49,6, fuera: reves intacto)
# Agarre izquierdo = distancia del centro del puno izquierdo cerrado a su
# punto del mango (centro del puno derecho + 0,095 m por el eje), en espacio
# local del esqueleto x CHAR_SCALE. Preparando el reves parado (speed < 2,5,
# bola botada, puno visible, n=34): main max 0,0000004 m, original max
# 0,338 m a approach_time 0,117 s. En swing con puno visible: main max
# 0,00024 m, original 0,293 m (volea de reves 0,092 m). La volea compacta se
# conserva solo de derecha: su agarre derecho es constante (0,030 m de origen
# de raqueta a centro del puno) y el puno izquierdo no aparece en ella.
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
func left_sep_m(f):
	var rp = f._current_global_pose(f.racket_hand_idx)
	var shaft = (rp.basis * f.grip_basis.y).normalized()
	var grip = rp * f._fist_center_hand + shaft * 0.095 / f.CHAR_SCALE
	return f._closed_left.position.distance_to(grip) * f.CHAR_SCALE
func right_grip_m(f):
	var rp = f._current_global_pose(f.racket_hand_idx)
	return (rp * f.racket_node.position).distance_to(rp * f._fist_center_hand) * f.CHAR_SCALE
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
	var back_prep_grip_max = 0.0
	var back_prep_grip_n = 0
	var swing_grip_max = 0.0
	var swing_grip_n = 0
	var volley_prep_grip_max = 0.0
	var volley_fore_prep_n = 0
	var right_grip_max = 0.0
	for i in 3600:
		mv._physics_process(1.0 / 60.0)
		for k in 2:
			var e = mv.sim.pl[k]; var f = mv.rigs[k]
			right_grip_max = maxf(right_grip_max, right_grip_m(f))
			if f._closed_left.visible:
				var d = left_sep_m(f)
				if e.swing > 0.0:
					swing_grip_n += 1
					swing_grip_max = maxf(swing_grip_max, d)
				elif f.approach_active and f._prep_side_set and f._prep_side_back \
						and e.speed < 2.5 and f.approach_bounces >= 1:
					back_prep_grip_n += 1
					back_prep_grip_max = maxf(back_prep_grip_max, d)
			if f.approach_active and f.approach_bounces == 0 \
					and absf(f.approach_contact.z - 11.885) < 3.4 and f.approach_contact.y > 0.5 \
					and e.swing <= 0.0:
				if f._prep_side_set and not f._prep_side_back:
					volley_fore_prep_n += 1
				if f._closed_left.visible:
					volley_prep_grip_max = maxf(volley_prep_grip_max, left_sep_m(f))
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
	print("VIDEO_FOREHAND prep_sep=", avg(prep_sep), " n=", prep_sep.size(),
		" prep_pelvis=", avg(prep_pelvis),
		" fore_follow_sep=", avg(fore_follow), " n=", fore_follow.size(),
		" back_follow_sep=", avg(back_follow), " n=", back_follow.size(),
		" max_contact_err=", max_contact_err)
	print("VIDEO_FOREHAND back_prep_grip_max_m=", back_prep_grip_max, " n=", back_prep_grip_n,
		" swing_grip_max_m=", swing_grip_max, " n=", swing_grip_n,
		" volley_prep_grip_max_m=", volley_prep_grip_max,
		" volley_fore_prep_n=", volley_fore_prep_n,
		" right_grip_max_m=", right_grip_max)
	assert(prep_sep.size() >= 10 and fore_follow.size() >= 8 and back_follow.size() >= 5)
	assert(back_prep_grip_n >= 20 and swing_grip_n >= 100 and volley_fore_prep_n >= 10)
	# Derecha rescatada: coil y seguimiento muy por encima de main
	# (-30,0 / +34,7), con margen declarado de ~10 grados sobre main.
	assert(avg(prep_sep) < -40.0, "La carga de derecha debe enrollar hombros contra cadera")
	assert(avg(prep_pelvis) < 0.81, "La carga debe bajar la pelvis sobre las piernas")
	assert(avg(fore_follow) > 48.0, "El seguimiento de derecha debe cruzar el cuerpo")
	# Reves intacto como en main (-25,1): nada de giro extra.
	assert(avg(back_follow) > -32.0, "El seguimiento de reves debe quedarse como en main")
	# Agarre izquierdo no peor que main (max ~0,0000004 m parado, 0,00024 en
	# swing) con margen de 5 mm; la rama original llegaba a 0,338 m.
	assert(back_prep_grip_max < 0.005, "Preparando el reves la raqueta no debe separarse de la mano izquierda")
	assert(swing_grip_max < 0.005, "En el swing la raqueta no debe separarse de la mano izquierda")
	# Volea: preparacion con puno visible no peor que main (0,0147 m) + margen.
	assert(volley_prep_grip_max < 0.02, "Preparando la volea el agarre no debe empeorar")
	assert(right_grip_max < 0.031, "El agarre derecho debe seguir fijo en el puno")
	assert(max_contact_err < 0.005, "La raqueta debe seguir llegando al contacto")
	mv._amb.stop(); mv.queue_free(); host.free(); await process_frame
	print("PASS video forehand pose regression")
	quit()

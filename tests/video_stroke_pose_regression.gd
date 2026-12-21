extends SceneTree
# Pose FINAL tras todos los pases en partida demo determinista (semilla 42117),
# capa de golpeo del video rescatada SOLO para la derecha. Valores medidos con
# esta misma sonda en main 9e2ee03 y en la rama original ff76b22:
#   preparacion derecha sep -30,0 grados y pelvis 0,847 m (original: -41,7 / 0,809)
#   seguimiento derecha +0,20 s sep +34,7 (original: +58,8)
#   seguimiento reves +0,20 s sep -25,1 (original: -49,6, fuera: reves intacto)
# Lectura en camara de juego (1280x720, camara VT real de match_view,
# proyeccion manual equivalente a unproject_position porque el headless
# fija el viewport a 64x64), derechas de fondo del jugador cercano,
# cabeza de raqueta respecto a la pelvis en px (negativo = cruzada):
#   +0,20 s: main -26,1 px, version rechazada +6,9 (el yaw de tronco
#     desenvolvia la raqueta), esta version -35,7
#   +0,50 s: main -12,9, rechazada -19,9, esta -57,5 (sostenida)
#   altura sobre hombros a +0,20 s: main -8,2 px, rechazada -6,2, esta
#     +10,5; cabeza a 1,74 m (main 1,52, rechazada 1,57)
#   cruzada >10 px: main 0,62 s, rechazada 0,44 s, esta 0,67 s
# Los umbrales de pantalla de abajo NO los pasa la version rechazada.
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
func proj(cam, p):
	var l = cam.global_transform.affine_inverse() * p
	var t = tan(deg_to_rad(cam.fov) * 0.5)
	var nx = (l.x / -l.z) / (t * 1280.0 / 720.0)
	var ny = (l.y / -l.z) / t
	return Vector2((nx * 0.5 + 0.5) * 1280.0, (0.5 - ny * 0.5) * 720.0)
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
	var scr_relx12: Array = []
	var scr_relx30: Array = []
	var scr_alto12: Array = []
	var scr_hwy12: Array = []
	var scr_cruzada: Array = []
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
				track[k] = {"kind": e.kind, "side": e.hit_side, "age": 0,
					"scr": e.kind == "drive" and e.hit_side == "fore" and e.near and absf(e.z - 11.885) > 3.4,
					"cross": 0}
			if not track[k].is_empty():
				var age = int(track[k].age)
				if age == 0 and f.has_visual_contact and track[k].kind == "drive":
					var hand = f._current_global_pose(f.racket_hand_idx)
					var sweet = f.skel.global_transform * (hand * (f._fist_center_hand + f.grip_basis.y * 0.57 / f.CHAR_SCALE))
					max_contact_err = maxf(max_contact_err, sweet.distance_to(f.visual_contact))
				if age == 12 and track[k].kind == "drive":
					if track[k].side == "fore": fore_follow.append(sep(f))
					else: back_follow.append(sep(f))
				if track[k].scr:
					var hand2 = f._current_global_pose(f.racket_hand_idx)
					var head = f.skel.global_transform * (hand2 * (f._fist_center_hand + f.grip_basis.y * 0.57 / f.CHAR_SCALE))
					var hp = proj(mv.cam, head)
					var pp = proj(mv.cam, bone(f, "Body"))
					if pp.x - hp.x > 10.0: track[k].cross = int(track[k].cross) + 1
					if age == 12:
						scr_relx12.append(hp.x - pp.x)
						scr_hwy12.append(head.y)
						var slp = proj(mv.cam, bone(f, "UpperArm_L"))
						var srp = proj(mv.cam, bone(f, "UpperArm_R"))
						scr_alto12.append((slp.y + srp.y) * 0.5 - hp.y)
					if age == 30:
						scr_relx30.append(hp.x - pp.x)
					if age == 60:
						scr_cruzada.append(float(track[k].cross) / 60.0)
				track[k].age = age + 1
				if age > 60: track[k] = {}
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
	print("VIDEO_FOREHAND pantalla relx12=", avg(scr_relx12), " relx30=", avg(scr_relx30),
		" alto_hombros12=", avg(scr_alto12), " hwy12=", avg(scr_hwy12),
		" cruzada_s=", avg(scr_cruzada), " n=", scr_relx12.size())
	print("VIDEO_FOREHAND back_prep_grip_max_m=", back_prep_grip_max, " n=", back_prep_grip_n,
		" swing_grip_max_m=", swing_grip_max, " n=", swing_grip_n,
		" volley_prep_grip_max_m=", volley_prep_grip_max,
		" volley_fore_prep_n=", volley_fore_prep_n,
		" right_grip_max_m=", right_grip_max)
	assert(prep_sep.size() >= 10 and fore_follow.size() >= 8 and back_follow.size() >= 5)
	assert(back_prep_grip_n >= 20 and swing_grip_n >= 100 and volley_fore_prep_n >= 10)
	# Derecha rescatada: coil y seguimiento muy por encima de main
	# (-30,0 / +34,7); esta version da +51,9 de seguimiento.
	assert(avg(prep_sep) < -40.0, "La carga de derecha debe enrollar hombros contra cadera")
	# 0,811 en esta version (0,809 en la rechazada: espejar el
	# desplazamiento de carga para el jugador lejano recorta algo la
	# bajada media); main 0,847.
	assert(avg(prep_pelvis) < 0.82, "La carga debe bajar la pelvis sobre las piernas")
	assert(avg(fore_follow) > 48.0, "El seguimiento de derecha debe cruzar el cuerpo")
	# Reves intacto como en main (-25,1): nada de giro extra.
	assert(avg(back_follow) > -32.0, "El seguimiento de reves debe quedarse como en main")
	# Lectura en camara de juego (1280x720, camara VT real de match_view,
# proyeccion manual equivalente a unproject_position porque el headless
# fija el viewport a 64x64), derechas de fondo del jugador cercano,
# cabeza de raqueta respecto a la pelvis en px (negativo = cruzada):
#   +0,20 s: main -26,1 px, version rechazada +6,9 (el yaw de tronco
#     desenvolvia la raqueta), esta version -35,7
#   +0,50 s: main -12,9, rechazada -19,9, esta -57,5 (sostenida)
#   altura sobre hombros a +0,20 s: main -8,2 px, rechazada -6,2, esta
#     +10,5; cabeza a 1,74 m (main 1,52, rechazada 1,57)
#   cruzada >10 px: main 0,62 s, rechazada 0,44 s, esta 0,67 s
# Los umbrales de pantalla de abajo NO los pasa la version rechazada.
# Agarre izquierdo no peor que main (max ~0,0000004 m parado, 0,00024 en
	# swing) con margen de 5 mm; la rama original llegaba a 0,338 m.
	assert(back_prep_grip_max < 0.005, "Preparando el reves la raqueta no debe separarse de la mano izquierda")
	assert(swing_grip_max < 0.005, "En el swing la raqueta no debe separarse de la mano izquierda")
	# Volea: preparacion con puno visible no peor que main (0,0147 m) + margen.
	assert(volley_prep_grip_max < 0.02, "Preparando la volea el agarre no debe empeorar")
	assert(right_grip_max < 0.031, "El agarre derecho debe seguir fijo en el puno")
	assert(max_contact_err < 0.005, "La raqueta debe seguir llegando al contacto")
	# Lectura en pantalla: cruzada y alta a +0,20 s y aun sostenida a
	# +0,50 s. La version rechazada daba +6,9 / -6,2 / -19,9 px y 0,44 s
	# cruzada: no pasa ninguno de estos umbrales.
	assert(scr_relx12.size() >= 5 and scr_cruzada.size() >= 5)
	assert(avg(scr_relx12) < -30.0, "A +0,20 s la raqueta debe estar cruzada en pantalla")
	assert(avg(scr_alto12) > 4.0, "A +0,20 s la raqueta debe acabar sobre los hombros")
	assert(avg(scr_hwy12) > 1.62 and avg(scr_hwy12) < 1.88, "Acabado alto pero no teatral")
	assert(avg(scr_relx30) < -35.0, "A +0,50 s el seguimiento debe seguir sostenido")
	assert(avg(scr_cruzada) > 0.55, "La raqueta debe pasar mas tiempo cruzada que en la rechazada")
	mv._amb.stop(); mv.queue_free(); host.free(); await process_frame
	print("PASS video forehand pose regression")
	quit()

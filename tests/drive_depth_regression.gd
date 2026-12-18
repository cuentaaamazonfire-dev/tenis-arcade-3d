extends SceneTree
# Profundidad analogica del drive: direccion arriba = a fondo, neutro =
# media profundidad, abajo = corto angulado cerca de la linea de saque.
# Se integra el vuelo real desde el fondo en ambos lados.
func _initialize(): call_deferred("run")
func run():
	var D = load("res://scripts/main.gd").DIFF_PARAMS[1]
	var failures := []
	var depths := {}
	for side in [true, false]:
		for ay in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			seed(42117)
			var s = TennisSim.new(false, D, {"speed": 7.0, "T": 1.0, "err": 0.0}, "CPU", 1)
			s.state = "play"
			s.serve_unreturned = false
			s.serve_stage = "rally"
			var e = s.pl[0]
			var b = s.ball
			e.near = side
			s.pl[1].near = not side
			e.x = 0.0
			e.z = 1.0 if side else s.L - 1.0
			s.pl[1].x = 0.0
			s.pl[1].z = s.L - 1.0 if side else 1.0
			e.speed = 0.0
			e.swing = 0.3
			e.aim_lx = 0.8
			s.inp.x = 0.8
			s.inp.y = ay
			b.x = 0.4
			b.z = e.z + (0.55 if side else -0.55)
			b.y = 1.6
			b.vx = 0.0
			b.vy = -1.0
			b.vz = -12.0 if side else 12.0
			b.bounces = 1
			b.held = false
			b.toss = false
			b.in_play = true
			b.last = 1
			s.do_hit(e, "drive", false)
			var cross_y := -1.0
			for i in 600:
				var oldz: float = b.z
				s.events.clear()
				s.step_ball(1.0 / 120.0)
				if (oldz - s.NZ) * (b.z - s.NZ) <= 0.0 and cross_y < 0.0:
					cross_y = b.y
				if b.bounces >= 1 or not b.in_play:
					break
			var depth: float = absf(b.z - s.NZ)
			depths[ay] = depth
			var legal: bool = b.bounces >= 1 and absf(b.x) <= 4.115 + s.BR and b.z >= -s.BR and b.z <= s.L + s.BR and cross_y >= 1.0
			print("DRIVE_DEPTH side=", side, " ay=", ay, " bounce=(", snappedf(b.x, 0.01), ",", snappedf(b.z, 0.01), ") depth_from_net=", snappedf(depth, 0.01), " net_y=", snappedf(cross_y, 0.01), " legal=", legal)
			if not legal:
				failures.append([side, ay, "ilegal"])
			if ay == -1.0 and not (depth > 4.5 and depth < 7.0):
				failures.append([side, ay, "corto fuera de rango"])
			if ay == 0.0 and not (depth > 7.0 and depth < 9.5):
				failures.append([side, ay, "neutro fuera de rango"])
			if ay == 1.0 and depth <= 9.5:
				failures.append([side, ay, "fondo fuera de rango"])
	if not (depths[-1.0] < depths[-0.5] and depths[-0.5] < depths[0.0] and depths[0.0] < depths[0.5] and depths[0.5] < depths[1.0]):
		failures.append(["orden", depths])
	print("DRIVE_DEPTH failures=", failures)
	quit(1 if not failures.is_empty() else 0)

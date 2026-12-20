extends SceneTree
# Regresión 2026-12-20: la B desde el fondo (cortado) cruzaba la red
# 0,74 m por encima, más alto que un drive: salía globo, no cortado.
# Tiene que pasar baja rozando la red (0,10-0,35 m sobre ella con
# contacto limpio), botar profunda y no comerse la red desde media
# pista. La dejada cerca de la red no cambia.
func _initialize(): call_deferred("run")

func shot(kind: String, z: float, y: float) -> Dictionary:
	seed(42)
	var D = load("res://scripts/main.gd").DIFF_PARAMS[1].duplicate()
	var s = TennisSim.new(false, D, {"speed": 7.0, "T": 1.0, "err": 0.0}, "CPU", 1)
	s.state = "play"; s.serve_unreturned = false; s.serve_stage = "rally"; s.M.server = 1
	var me = s.pl[0]
	s.pl[1].x = 8.0
	me.x = 0.0; me.z = z; me.speed = 0.0; me.swing = 0.2; me.aim_lx = 0.0
	var b = s.ball
	b.x = 0.0; b.z = z + 0.55; b.y = y; b.vx = 0; b.vy = -1; b.vz = -12
	b.bounces = 1; b.held = false; b.toss = false; b.in_play = true; b.last = 1
	s.do_hit(me, kind, false)
	var spd: float = Vector3(b.vx, b.vy, b.vz).length()
	var net_y := -1.0
	var apex: float = y
	var bz := -1.0
	for i in 600:
		var oldz: float = b.z
		s.events.clear()
		s.step_ball(1.0 / 120.0)
		apex = maxf(apex, b.y)
		if net_y < 0.0 and (oldz - s.NZ) * (b.z - s.NZ) <= 0.0 and b.z > oldz:
			net_y = b.y
		if b.bounces > 0 or not b.in_play:
			bz = b.z
			break
	return {"spd": spd, "net_y": net_y, "apex": apex, "bz": bz, "nz": s.NZ}

func run():
	var failures: Array = []
	for z in [0.0, 2.0, 4.0, 5.4]:
		var r: Dictionary = shot("slice", z, 1.0)
		var sobre: float = r.net_y - 0.95
		print("SLICE z=", z, " vel=", snappedf(r.spd, 0.1),
			" sobre_red=", snappedf(sobre, 0.02), " apex=", snappedf(r.apex, 0.02),
			" bote_z=", snappedf(r.bz, 0.01))
		if sobre < 0.10 or sobre > 0.35:
			failures.append("slice z=" + str(z) + " sobre_red=" + str(sobre))
		if r.bz < 19.5 or r.bz > 21.5:
			failures.append("slice z=" + str(z) + " bote_z=" + str(r.bz))
	# Contacto bajo desde el fondo: flota algo más, pero ya no es globo.
	var low: Dictionary = shot("slice", 0.0, 0.6)
	print("SLICE bajo z=0 sobre_red=", snappedf(low.net_y - 0.95, 0.02), " bote_z=", snappedf(low.bz, 0.01))
	if low.net_y - 0.95 > 0.55 or low.bz < 19.5:
		failures.append("slice bajo sigue globo o corto: " + str(low))
	# La dejada cerca de la red sigue siendo dejada: bota a ~3 m de la red.
	var drop: Dictionary = shot("drop", 8.0, 1.0)
	print("DROP z=8 bote_tras_red=", snappedf(drop.bz - drop.nz, 0.01))
	if drop.bz - drop.nz < 2.4 or drop.bz - drop.nz > 3.6:
		failures.append("dejada cambiada: bote_tras_red=" + str(drop.bz - drop.nz))
	if not failures.is_empty():
		print("FAIL slice_net_clearance ", failures)
		quit(1)
		return
	print("PASS slice_net_clearance_regression")
	quit()

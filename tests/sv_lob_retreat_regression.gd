extends SceneTree
# Regresión 2026-12-20: contra un saque-volea en la red, cada globo del
# jugador era punto porque la IA se quedaba clavada en NZ+1,2 (la orden
# de subir a la red pisaba la predicción del globo). Ahora tiene que
# retroceder a buscarlo; ante un drive, en cambio, sigue en la red.
func _initialize(): call_deferred("run")

func scenario(kind: String, sd: int) -> Dictionary:
	seed(sd)
	var D = load("res://scripts/main.gd").DIFF_PARAMS[1].duplicate()
	D["style"] = "sv"
	D["risk"] = minf(1.0, D["risk"] + 0.1)
	var s = TennisSim.new(false, D, {"speed": 7.0, "T": 1.0, "err": 0.0}, "CPU", 1)
	s.state = "play"; s.serve_unreturned = false; s.serve_stage = "rally"; s.M.server = 1
	var cpu = s.pl[1]; var me = s.pl[0]
	cpu.x = 0.0; cpu.z = s.NZ + 1.35; cpu.appr_t = 2.0; cpu.pred_for = -1
	s.rally_hits = 2
	me.x = 0.0; me.z = 0.0; me.speed = 0.0; me.swing = 0.2; me.aim_lx = 0.0
	var b = s.ball
	b.x = 0.0; b.z = 0.55; b.y = 1.0; b.vx = 0; b.vy = -1; b.vz = -12
	b.bounces = 1; b.held = false; b.toss = false; b.in_play = true; b.last = 1
	s.do_hit(me, kind, false)
	var cpu_hit := false
	var z_max: float = cpu.z
	for i in 60 * 6:
		s.update(1.0 / 60.0)
		z_max = maxf(z_max, cpu.z)
		for ev in s.events:
			if ev.get("t", "") == "hit" and ev.get("id", -1) == 1:
				cpu_hit = true
		s.events.clear()
		if cpu_hit or s.state == "point":
			break
	return {"hit": cpu_hit, "z_max": z_max, "nz": s.NZ}

func run():
	var failures: Array = []
	for kind in ["lob", "toplob"]:
		var hits := 0
		var z_seen := 0.0
		for sd in range(20):
			var r: Dictionary = scenario(kind, 1000 + sd)
			if r.hit: hits += 1
			z_seen = maxf(z_seen, r.z_max)
		print("SV_LOB ", kind, " cpu_golpea=", hits, "/20 cpu_z_max=", snappedf(z_seen, 0.01))
		if hits < 18:
			failures.append(kind + " solo golpea " + str(hits) + "/20")
		if z_seen < 23.77 / 2.0 + 4.0:
			failures.append(kind + " no retrocede: z_max=" + str(z_seen))
	# Control: ante un drive el saque-volea no debe irse al fondo.
	var drive_z := 0.0
	var drive_hits := 0
	for sd in range(20):
		var r: Dictionary = scenario("drive", 1000 + sd)
		if r.hit: drive_hits += 1
		drive_z = maxf(drive_z, r.z_max)
	print("SV_LOB drive(control) cpu_golpea=", drive_hits, "/20 cpu_z_max=", snappedf(drive_z, 0.01))
	if drive_z > 23.77 / 2.0 + 4.5:
		failures.append("ante drive se va al fondo: z_max=" + str(drive_z))
	if not failures.is_empty():
		print("FAIL sv_lob_retreat ", failures)
		quit(1)
		return
	print("PASS sv_lob_retreat_regression")
	quit()

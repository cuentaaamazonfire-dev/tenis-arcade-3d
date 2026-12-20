extends SceneTree
# Regresión 2026-12-20: contra un saque-volea en la red, cada globo del
# jugador era punto porque la IA se quedaba clavada en NZ+1,2 (la orden
# de subir a la red pisaba la predicción del globo). Al eximir el globo
# retrocedía, pero en normal devolvía 485/486: demasiado perfecta.
# Ahora retrocede leyendo mal la profundidad según dificultad.
# Métrica final: la CPU golpea el globo (evento hit id=1) antes de que
# acabe el punto, en globos variados (posición y dirección del jugador
# y posición de la CPU), 120 por dificultad. Bandas con margen sobre lo
# medido (fácil 66, normal 96, difícil 114 de 120).
func _initialize(): call_deferred("run")

func scenario(kind: String, diff: int, i: int) -> Dictionary:
	seed(1000 + i)
	var D = load("res://scripts/main.gd").DIFF_PARAMS[diff].duplicate()
	D["style"] = "sv"
	D["risk"] = minf(1.0, D["risk"] + 0.1)
	var s = TennisSim.new(false, D, {"speed": 7.0, "T": 1.0, "err": 0.0}, "CPU", 1)
	s.state = "play"; s.serve_unreturned = false; s.serve_stage = "rally"; s.M.server = 1
	var cpu = s.pl[1]; var me = s.pl[0]
	var me_xs = [-3.0, -1.5, 0.0, 1.5, 3.0]
	var aims = [-1.0, -0.5, 0.0, 0.5, 1.0]
	var cpu_xs = [-1.5, 0.0, 1.5]
	cpu.x = cpu_xs[(i / 25) % 3]; cpu.z = s.NZ + 1.35; cpu.appr_t = 2.0; cpu.pred_for = -1
	s.rally_hits = 2
	me.x = me_xs[i % 5]; me.z = 0.0; me.speed = 0.0; me.swing = 0.2
	me.aim_lx = aims[(i / 5) % 5]
	var b = s.ball
	b.x = me.x; b.z = 0.55; b.y = 1.0; b.vx = 0; b.vy = -1; b.vz = -12
	b.bounces = 1; b.held = false; b.toss = false; b.in_play = true; b.last = 1
	s.do_hit(me, kind, false)
	var cpu_hit := false
	var z_max: float = cpu.z
	for f in 60 * 8:
		s.update(1.0 / 60.0)
		z_max = maxf(z_max, cpu.z)
		for ev in s.events:
			if ev.get("t", "") == "hit" and ev.get("id", -1) == 1:
				cpu_hit = true
		s.events.clear()
		if cpu_hit or s.state == "point":
			break
	return {"hit": cpu_hit, "z_max": z_max}

func run():
	var failures: Array = []
	# Globo normal por dificultad: ni exploit (0) ni perfección (120).
	var bands = [[40, 92], [72, 112], [96, 120]]
	for diff in 3:
		var hits := 0
		var z_seen := 0.0
		for i in 120:
			var r: Dictionary = scenario("lob", diff, i)
			if r.hit: hits += 1
			z_seen = maxf(z_seen, r.z_max)
		print("SV_LOB diff=", diff, " lob cpu_golpea=", hits, "/120 cpu_z_max=", snappedf(z_seen, 0.01))
		if hits < bands[diff][0] or hits > bands[diff][1]:
			failures.append("diff " + str(diff) + " golpea " + str(hits) + "/120 fuera de banda " + str(bands[diff]))
		if z_seen < 23.77 / 2.0 + 4.0:
			failures.append("diff " + str(diff) + " no retrocede: z_max=" + str(z_seen))
	# Toplob en normal: también retrocede y a veces le gana.
	var top_hits := 0
	for i in 60:
		if scenario("toplob", 1, i).hit: top_hits += 1
	print("SV_LOB diff=1 toplob cpu_golpea=", top_hits, "/60")
	if top_hits < 30 or top_hits > 58:
		failures.append("toplob normal golpea " + str(top_hits) + "/60 fuera de banda [30, 58]")
	# Control: ante un drive el saque-volea no debe irse al fondo.
	var drive_z := 0.0
	var drive_hits := 0
	for i in 60:
		var r: Dictionary = scenario("drive", 1, i)
		if r.hit: drive_hits += 1
		drive_z = maxf(drive_z, r.z_max)
	print("SV_LOB drive(control) cpu_golpea=", drive_hits, "/60 cpu_z_max=", snappedf(drive_z, 0.01))
	if drive_z > 23.77 / 2.0 + 4.5:
		failures.append("ante drive se va al fondo: z_max=" + str(drive_z))
	if not failures.is_empty():
		print("FAIL sv_lob_retreat ", failures)
		quit(1)
		return
	print("PASS sv_lob_retreat_regression")
	quit()

extends SceneTree
# Inercia de carrera en el golpe: mismo drive espejado cerca/lejos.
# Hacia la red da peso, retroceder sale defensivo, lateral arrastra.
# Parado (y paso corto bajo la zona muerta) identico a main; el drive
# normal retrocediendo queda lejos del corto E+Espacio en ambos lados.
func shot(near: bool, vx: float, vz: float, short_drive: bool = false, sd: int = 42117, err: float = 0.0) -> Dictionary:
	seed(sd)
	var D = load("res://scripts/main.gd").DIFF_PARAMS[1]
	var s = TennisSim.new(false, D, {"speed": 7.0, "T": 1.0, "err": err}, "CPU", 1)
	s.state = "play"; s.serve_unreturned = false; s.serve_stage = "rally"; s.rally_hits = 2
	var e = s.pl[0]; var b = s.ball
	e.near = near; s.pl[1].near = not near
	e.x = 0.0; e.z = 0.0 if near else s.L
	s.pl[1].x = 0.0; s.pl[1].z = s.L if near else 0.0
	e.vx = vx; e.vz = vz; e.speed = Vector2(vx, vz).length()
	e.swing = 0.3; e.aim_lx = 0.0; e.charge_pow = 1.0
	b.x = 0.9 * (1.0 if near else -1.0); b.z = e.z + (0.55 if near else -0.55); b.y = 1.2
	b.vx = 0.0; b.vy = -1.0; b.vz = -12.0 if near else 12.0
	b.bounces = 1; b.held = false; b.toss = false; b.in_play = true; b.last = 1
	s.inp.x = 0.0; s.inp.y = 0.0
	s.do_hit(e, "drive", false, short_drive)
	var spd = Vector3(b.vx, b.vy, b.vz).length()
	var apex = b.y; var cross = -1.0; var t = 0.0
	for i in 600:
		var oz = b.z
		s.events.clear(); s.step_ball(1.0 / 120.0); t += 1.0 / 120.0
		apex = maxf(apex, b.y)
		if (oz - s.NZ) * (b.z - s.NZ) <= 0.0 and cross < 0.0: cross = b.y
		if b.bounces >= 1 or not b.in_play: break
	var depth = (b.z - s.NZ) if near else (s.NZ - b.z)
	var mx = b.x if near else -b.x
	return {"depth": depth, "mx": mx, "spd": spd, "apex": apex, "cross": cross, "t": t,
		"in": b.in_play and absf(b.x) <= 4.115 and depth <= s.L / 2.0 and depth > 0.0}
func mean_shot(near: bool, vx: float, vz: float, short_drive: bool = false, err: float = 0.0, n: int = 40) -> Dictionary:
	var acc = {"depth": 0.0, "mx": 0.0, "spd": 0.0, "cross": 0.0, "t": 0.0, "in": 0.0, "mx2": 0.0}
	for i in n:
		var r = shot(near, vx, vz, short_drive, 1000 + i * 37 if err == 0.0 else 5000 + i * 13, err)
		for k in ["depth", "mx", "spd", "cross", "t"]: acc[k] += r[k]
		acc["mx2"] += r.mx * r.mx
		acc["in"] += 1.0 if r["in"] else 0.0
	for k in ["depth", "mx", "spd", "cross", "t", "in"]: acc[k] /= n
	acc["sd_mx"] = sqrt(maxf(acc.mx2 / n - acc.mx * acc.mx, 0.0))
	return acc
func _initialize(): call_deferred("run")
func run():
	var fails: Array = []
	var res = {}
	for near in [true, false]:
		var dir = 1.0 if near else -1.0
		var tag = "near" if near else "far"
		res[tag] = {
			"parado": mean_shot(near, 0, 0),
			"paso": mean_shot(near, 0, 1.0 * dir),
			"adelante": mean_shot(near, 0, 5.0 * dir),
			"atras": mean_shot(near, 0, -5.0 * dir),
			"lateral": mean_shot(near, 5.0 * dir, 0),
			"corto_atras": mean_shot(near, 0, -5.0 * dir, true),
		}
		var r = res[tag]
		print(tag, " parado depth=", snappedf(r.parado.depth, 0.001), " spd=", snappedf(r.parado.spd, 0.01),
			" adelante depth=", snappedf(r.adelante.depth, 0.001), " spd=", snappedf(r.adelante.spd, 0.01), " t=", snappedf(r.adelante.t, 0.001),
			" atras depth=", snappedf(r.atras.depth, 0.001), " spd=", snappedf(r.atras.spd, 0.01), " t=", snappedf(r.atras.t, 0.001),
			" lateral mx=", snappedf(r.lateral.mx, 0.001), " corto_atras depth=", snappedf(r.corto_atras.depth, 0.001))
		# Control: parado como en main y paso corto identico (zona muerta).
		if absf(r.parado.depth - 7.258) > 0.05 or absf(r.parado.spd - 37.48) > 0.1: fails.append(tag + " parado no es main")
		if absf(r.paso.depth - r.parado.depth) > 0.001 or absf(r.paso.spd - r.parado.spd) > 0.001: fails.append(tag + " paso corto cambia")
		# Peso hacia la red frente a defensivo retrocediendo.
		if r.adelante.spd - r.atras.spd < 4.0: fails.append(tag + " sin peso adelante")
		if r.atras.t - r.adelante.t < 0.06: fails.append(tag + " vuelo no se abre atras")
		if r.adelante.depth - r.atras.depth < 0.25: fails.append(tag + " profundidad no manda")
		if r.atras.cross - r.adelante.cross < 0.15: fails.append(tag + " arco no sube atras")
		if r.adelante["in"] < 0.98 or r.atras["in"] < 0.98: fails.append(tag + " inercia saca la bola")
		# Arrastre lateral en el sentido de la carrera.
		if r.lateral.mx - r.parado.mx < 0.2: fails.append(tag + " sin arrastre lateral")
		# El normal retrocediendo no colapsa en el corto E+Espacio.
		if r.atras.depth - r.corto_atras.depth < 1.8: fails.append(tag + " normal cae donde el corto")
		if r.atras.depth < 6.5: fails.append(tag + " normal retrocediendo demasiado corto")
	# Espejo: mismo gesto al otro extremo, mismo golpe (tolerancia 0,02 m).
	for name in ["parado", "adelante", "atras", "lateral", "corto_atras"]:
		var a = res.near[name]; var b = res.far[name]
		if absf(a.depth - b.depth) > 0.02 or absf(a.mx - b.mx) > 0.02 or absf(a.spd - b.spd) > 0.05:
			fails.append("espejo " + name + " depth " + str(a.depth) + "/" + str(b.depth))
	# Dispersion con error real: retroceder dispersa, entrar casi como parado.
	for near in [true, false]:
		var dir = 1.0 if near else -1.0
		var tag = "near" if near else "far"
		var fwd = mean_shot(near, 0, 5.0 * dir, false, 1.0, 200)
		var back = mean_shot(near, 0, -5.0 * dir, false, 1.0, 200)
		print("err1 ", tag, " sd_mx adelante=", snappedf(fwd.sd_mx, 0.001), " atras=", snappedf(back.sd_mx, 0.001),
			" in adelante=", fwd["in"], " atras=", back["in"])
		if back.sd_mx < 1.5 * fwd.sd_mx: fails.append(tag + " retroceder no dispersa")
		if fwd["in"] < 0.98 or back["in"] < 0.98: fails.append(tag + " dispersion saca la bola")
	# Balance CPU contra CPU: ni pared ni puntos eternos.
	var D = load("res://scripts/main.gd").DIFF_PARAMS[1]
	var th = 0; var tp = 0
	for sd in [42117, 8853, 1337, 42, 777, 2026, 99, 12345, 555, 31337]:
		seed(sd)
		var s = TennisSim.new(true, D, {}, "CPU", 1)
		for i in 3600:
			s.update(1.0 / 60.0)
			for ev in s.events:
				if ev.t == "hit": th += 1
				if ev.t == "point": tp += 1
			s.events.clear()
	var hpp = float(th) / maxf(tp, 1)
	print("demo 10x60s hits=", th, " points=", tp, " hits_per_point=", snappedf(hpp, 0.01))
	if tp < 40 or hpp > 7.0 or hpp < 3.0: fails.append("balance demo fuera de banda")
	if not fails.is_empty():
		print("FAIL run_inertia ", fails)
		quit(1); return
	print("PASS run_inertia espejo+separacion E+Espacio+control parado")
	quit()

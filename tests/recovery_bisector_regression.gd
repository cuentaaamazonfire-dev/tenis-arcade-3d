extends SceneTree
# Recuperación tras el propio golpe: profunda entra, corta cede, abierta
# sombrea el lado contrario. Espejado en ambos extremos; neutro = base.
func _initialize() -> void:
	call_deferred("run")

func _target(near: bool, land_x: float, depth_frac: float, kind: String = "drive") -> Vector2:
	var s = TennisSim.new(true, {}, {"speed": 7.0, "T": 1.0, "err": 0.0}, "CPU", 1)
	s.state = "play"
	s.serve_unreturned = false
	var e = s.pl[0] if near else s.pl[1]
	e.near = near
	e.x = 0.0
	e.z = -0.8 if near else s.L + 0.8
	var b = s.ball
	b.x = 0.0
	b.y = 1.0
	b.z = 0.5 if near else s.L - 0.5
	b.in_play = true
	b.held = false
	b.bounces = 0
	b.last = e.id
	b.kind = kind
	var tz: float = s.NZ + depth_frac * s.L * 0.5 if near else s.NZ - depth_frac * s.L * 0.5
	s.launch(land_x, tz, 0.72, 1.0)
	return s.recovery_target(e)

func run() -> void:
	var deep = _target(true, 0.0, 0.95)
	var short = _target(true, 0.0, 0.30)
	var neutral = _target(true, 0.0, 0.62)
	var wide_r = _target(true, 3.6, 0.85)
	var wide_l = _target(true, -3.6, 0.85)
	var drop = _target(true, 0.0, 0.15, "drop")
	print("RECOV deep=", deep, " short=", short, " neutral=", neutral, " wide_r=", wide_r, " wide_l=", wide_l, " drop=", drop)
	# Profunda: pisa dentro (z mayor, hacia la red); corta: cede fondo.
	assert(deep.y > -0.25)
	assert(short.y < -1.3)
	assert(deep.y - short.y > 1.2)
	# Neutro central: base histórica, sin sombra lateral.
	assert(absf(neutral.x) < 0.05 and absf(neutral.y + 0.8) < 0.25)
	# Abierta a la derecha: sombrea la izquierda, y al revés.
	assert(wide_r.x < -0.7 and wide_l.x > 0.7)
	# Dejada propia: no hay avance automático a la red.
	assert(drop.y < -0.8)
	# Espejo exacto en el otro extremo (tolerancia 0,02 m).
	for c in [[0.0, 0.95], [0.0, 0.30], [3.6, 0.85], [-3.6, 0.85]]:
		var a = _target(true, c[0], c[1])
		var b = _target(false, c[0], c[1])
		assert(absf(a.x - b.x) < 0.02)
		assert(absf((s_l() - a.y) - b.y) < 0.02)
	print("PASS recovery bisector")
	quit()

func s_l() -> float:
	return TennisSim.L

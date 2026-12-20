extends SceneTree
# Densidad del público: en BAJA (0.5) los asientos ocupados deben alternar
# con los vacíos, sin pares de huecos seguidos; en MEDIA (0.75) se salta
# 1 de cada 4. El número de personas no cambia respecto a la fracción.
func _initialize(): call_deferred("run")

func _pattern(density: float, total: int) -> Array:
	var out: Array = []
	for i in range(1, total + 1):
		out.append(CrowdFX.density_keeps(i, density))
	return out

func run():
	# BAJA: alterna salta/queda, nunca dos huecos seguidos.
	var baja: Array = _pattern(0.5, 200)
	var kept_baja: int = 0
	for i in baja.size():
		if baja[i]:
			kept_baja += 1
		if i > 0:
			assert(baja[i] != baja[i - 1])
	assert(kept_baja == 100)
	# MEDIA: 3 de cada 4, un solo hueco cada cuatro asientos.
	var media: Array = _pattern(0.75, 200)
	var kept_media: int = 0
	for i in media.size():
		if media[i]:
			kept_media += 1
		if i > 0:
			assert(media[i] or media[i - 1])
	assert(kept_media == 150)
	# ALTA: nadie se salta.
	for kept in _pattern(1.0, 50):
		assert(kept)
	# Integrado: construir en BAJA da aproximadamente la mitad de personas
	# que en ALTA (los pasillos y la fila vacía ya van en ambas).
	var full = CrowdFX.new()
	root.add_child(full)
	full.build(1.0)
	var low = CrowdFX.new()
	root.add_child(low)
	low.build(0.5)
	assert(low.n > 0 and low.n < full.n)
	assert(absf(float(low.n) / float(full.n) - 0.5) < 0.03)
	print("PASS crowd density alta=", full.n, " baja=", low.n)
	full.queue_free()
	low.queue_free()
	await process_frame
	quit()

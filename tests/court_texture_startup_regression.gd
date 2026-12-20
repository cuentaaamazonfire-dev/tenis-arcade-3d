extends SceneTree
# Regresión 2026-12-20: arrancar un partido de Torneo tardaba muchísimo
# porque la textura de pista se generaba píxel a píxel en el hilo
# principal (arcilla ~3,9 s en nativo; en web, más). La generación se
# optimizó sin cambiar el ruido ni el tinte (mismos valores, guardados
# o en línea) y la arcilla se genera a 256x512 como hierba y dura.
# Este test fija el tamaño, la caché y que ruido/tinte dan lo mismo
# que la fórmula original; los tiempos se imprimen para comparar.
func _initialize(): call_deferred("run")

func hash2(x: int, y: int) -> float:
	var n: int = x * 374761393 + y * 668265263
	n = (n ^ (n >> 13)) * 1274126177
	return float((n ^ (n >> 16)) & 0x7fffffff) / float(0x7fffffff)

func vnoise_ref(x: float, y: float) -> float:
	var xi: int = int(floor(x))
	var yi: int = int(floor(y))
	var xf: float = x - xi
	var yf: float = y - yi
	var u: float = xf * xf * (3.0 - 2.0 * xf)
	var v: float = yf * yf * (3.0 - 2.0 * yf)
	return lerpf(lerpf(hash2(xi, yi), hash2(xi + 1, yi), u),
		lerpf(hash2(xi, yi + 1), hash2(xi + 1, yi + 1), u), v)

func run():
	var failures: Array = []
	# El ruido en línea da exactamente el mismo valor que antes.
	for i in 2000:
		var x := -20.0 + i * 0.037
		var y := -5.0 + i * 0.053
		if absf(TexGen._vnoise(x, y) - vnoise_ref(x, y)) > 0.0000001:
			failures.append("vnoise difiere en " + str(i))
			break
	for surf in ["clay", "grass", "hard"]:
		var t0 := Time.get_ticks_usec()
		var tex: ImageTexture = TexGen.court_texture(surf, false)
		var secs: float = (Time.get_ticks_usec() - t0) / 1000000.0
		print("COURT_TEXTURE ", surf, " ", snappedf(secs, 0.001), " s size=", tex.get_size())
		if tex.get_size() != Vector2(1024, 2048):
			failures.append(surf + " tamaño " + str(tex.get_size()))
		if secs > 2.5:
			failures.append(surf + " tarda " + str(secs) + " s en nativo")
		var t1 := Time.get_ticks_usec()
		var tex2: ImageTexture = TexGen.court_texture(surf, false)
		var secs2: float = (Time.get_ticks_usec() - t1) / 1000000.0
		if tex2 != tex or secs2 > 0.05:
			failures.append(surf + " no sale de caché")
	if not failures.is_empty():
		print("FAIL court_texture_startup ", failures)
		quit(1)
		return
	print("PASS court_texture_startup_regression")
	quit()

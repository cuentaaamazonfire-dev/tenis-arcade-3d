extends SceneTree
# Regresión 2026-12-20: arrancar un partido de Torneo en arcilla tardaba
# muchísimo porque la textura de pista se generaba píxel a píxel en el
# hilo principal. La variante anterior (muse/arranque-torneo-texturas)
# lo aceleraba generando la arcilla a 256x512, con el grano más suave;
# Jose Manuel pidió probarla sin cambiar la pista. Esta versión genera
# la arcilla a 512x1024 como main, con las mismas fórmulas, y solo
# precalcula lo que depende de la columna/fila, cachea los factores de
# tinte en float64 y escribe los píxeles en un buffer de bytes.
# Este test fija la identidad: el MD5 de los píxeles (con mipmaps) de
# pista y suelo, en las tres superficies de día y de noche, tiene que
# ser el de main 4022723. También imprime los tiempos y pone un tope
# holgado a la arcilla en nativo (main: ~5,3 s en la máquina de Muse;
# esta versión: ~1,2 s; en web/Firefox falta medirlo).
const EXPECTED: = {
	"court_clay_day": "baea826ea27cab01334ce978430a6c74",
	"court_clay_night": "71c6ae0d4fad8e5c05da4b8c375fd000",
	"court_grass_day": "d111bb521151d6b0a7721ddda6aa91d9",
	"court_grass_night": "d111bb521151d6b0a7721ddda6aa91d9",
	"court_hard_day": "843eff7aaa42f215eb42ea50c343b9b3",
	"court_hard_night": "c754a9e703fe830d10fc5c59c0acfa68",
	"ground_clay_day": "bad5f024fcec347990d22d9897675d80",
	"ground_clay_night": "d08948f64c1dd63088d546a63b195bad",
	"ground_grass_day": "e14b0f19f07372c127f726855d49e96c",
	"ground_grass_night": "e14b0f19f07372c127f726855d49e96c",
	"ground_hard_day": "20a127a841fb2ea21751041f36568cb8",
	"ground_hard_night": "b0bca69f6732af6df5381f8d57569a53",
}

func _initialize(): call_deferred("run")

func md5_of(tex: Texture2D) -> String:
	var ctx: = HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(tex.get_image().get_data())
	return ctx.finish().hex_encode()

func hash2_ref(x: int, y: int) -> float:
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
	return lerpf(lerpf(hash2_ref(xi, yi), hash2_ref(xi + 1, yi), u),
		lerpf(hash2_ref(xi, yi + 1), hash2_ref(xi + 1, yi + 1), u), v)

func run():
	var failures: Array = []
	# El ruido con el hash en línea da exactamente el mismo valor.
	for i in 2000:
		var x: = -20.0 + i * 0.037
		var y: = -5.0 + i * 0.053
		if TexGen._vnoise(x, y) != vnoise_ref(x, y):
			failures.append("vnoise difiere en " + str(i))
			break
	for surf in ["clay", "grass", "hard"]:
		for night in [false, true]:
			var tag: String = surf + ("_night" if night else "_day")
			var t0: = Time.get_ticks_usec()
			var tex: ImageTexture = TexGen.court_texture(surf, night)
			var secs: float = (Time.get_ticks_usec() - t0) / 1000000.0
			print("COURT_TEXTURE ", tag, " ", snappedf(secs, 0.001), " s size=", tex.get_size())
			if tex.get_size() != Vector2(1024, 2048):
				failures.append(tag + " tamaño " + str(tex.get_size()))
			if md5_of(tex) != EXPECTED["court_" + tag]:
				failures.append(tag + " pista no idéntica a main: " + md5_of(tex))
			if surf == "clay" and secs > 2.5:
				failures.append(tag + " tarda " + str(secs) + " s en nativo")
			var g: ImageTexture = TexGen.ground_texture(surf, night)
			if md5_of(g) != EXPECTED["ground_" + tag]:
				failures.append(tag + " suelo no idéntico a main: " + md5_of(g))
			# La segunda llamada sale de caché y es el mismo objeto.
			if TexGen.court_texture(surf, night) != tex:
				failures.append(tag + " no sale de caché")
	if not failures.is_empty():
		print("FAIL court_texture_identical ", failures)
		quit(1)
		return
	print("PASS court_texture_identical_regression")
	quit()

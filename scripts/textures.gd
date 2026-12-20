class_name TexGen
extends RefCounted


const LINE_W_BASE: = 0.095
const LINE_W_SIDE: = 0.06

const THEMES: = {
	"clay": {"court": Color("#77431d"), "court2": Color("#6f3d1a"), "surround": Color("#5c3315"), "out": Color("#522e13"), "out2": Color("#422410"), "line": Color("#f6f1e6")},
	"hard": {"court": Color("#0a3a85"), "court2": Color("#093478"), "surround": Color("#1c5424"), "out": Color("#184a20"), "out2": Color("#123a18"), "line": Color("#f4f6fa")},
	"grass": {"court": Color("#2b4f22"), "court2": Color("#23421c"), "surround": Color("#152b17"), "out": Color("#183118"), "out2": Color("#11220f"), "line": Color("#f6f8f2")},
}
const NIGHT_THEMES: = {
	"hard": {"court": Color("#173a5e"), "court2": Color("#143352"), "surround": Color("#2c5d32"), "out": Color("#28542d"), "out2": Color("#1f4325"), "line": Color("#f4f6fa")},
	"clay": {"court": Color("#64411a"), "court2": Color("#5e3c18"), "surround": Color("#543614"), "out": Color("#3d2917"), "out2": Color("#2e1f10"), "line": Color("#f6f1e6")},
}
const L: = 23.77
const NZ: = L / 2.0

# Texturas reales (Poly Haven CC0) teñidas al tono de cada superficie.
# Cada baldosa cubre tile_m metros en la pista; rug_base es su rugosidad media.
const BASES_REALES: = {
	"clay": {"albedo": "res://assets/art/arcilla_albedo.jpg", "normal": "res://assets/art/arcilla_normal.jpg", "rugosidad": "res://assets/art/arcilla_rugosidad.jpg", "tile_m": 4.8, "rug_base": 0.9},
	"grass": {"albedo": "res://assets/art/cesped_albedo.jpg", "normal": "res://assets/art/cesped_normal.jpg", "rugosidad": "res://assets/art/cesped_rugosidad.jpg", "tile_m": 3.2, "rug_base": 0.92},
	"hard": {"albedo": "res://assets/art/dura_albedo.jpg", "normal": "res://assets/art/dura_normal.jpg", "rugosidad": "res://assets/art/dura_rugosidad.jpg", "tile_m": 4.0, "rug_base": 0.72},
}
static var _base_cache: = {}
static var _mapas_cache: = {}
# Factores de tinte por píxel de la base real (256x256), precalculados una
# vez por superficie: _tinte_real se llama por cada píxel de la pista y
# antes hacía get_pixel + luminancia + dos búsquedas de diccionario en
# cada llamada. El factor es el mismo número de antes, solo se guarda.
static var _tinte_cache: = {}
# Caché de texturas generadas por partido. court_texture / ground_texture /
# sky_panorama son deterministas (semilla fija) y se regeneraban píxel a
# píxel en cada partido, en el hilo principal y sin hilos en web: ese era el
# tirón al empezar. La clave es superficie + día/noche, así que cambiar de
# superficie o de hora sigue regenerando solo lo necesario. Las texturas se
# comparten entre materiales solo como lectura, nunca se mutan.
static var _court_cache: = {}
static var _ground_cache: = {}
static var _surface_maps_cache: = {}
static var _sky_cache: Texture2D = null
static var _night_sky_cache: Texture2D = null
# Texturas pequeñas deterministas (semilla fija) que se regeneraban en cada
# partido, igual que pasaba con la pista en v1: tier (1536x384, ~768
# figuritas), net, glow, shadow, ring, ball, string y crowd. Se comparten
# solo como lectura, nunca se mutan.
static var _tier_cache: Texture2D = null
static var _net_cache: Texture2D = null
static var _glow_cache: Texture2D = null
static var _shadow_cache: Texture2D = null
static var _ring_cache: Texture2D = null
static var _ball_cache: Texture2D = null
static var _string_cache: Texture2D = null
static var _crowd_cache: Texture2D = null

static func _base_real(surface: String) -> Array:
	if _base_cache.has(surface):
		return _base_cache[surface]
	var tex: Texture2D = load(BASES_REALES[surface].albedo)
	if tex == null:
		return []
	var img: = tex.get_image()
	img.resize(256, 256, Image.INTERPOLATE_BILINEAR)
	var acc: = 0.0
	for y in 256:
		for x in 256:
			var c: = img.get_pixel(x, y)
			acc += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
	_base_cache[surface] = [img, acc / (256.0 * 256.0)]
	return _base_cache[surface]

static func _tinte_real(surface: String, x: float, z: float, objetivo: Color) -> Color:
	var entry: Array = _tinte_cache.get(surface, [])
	if entry.is_empty():
		var base: = _base_real(surface)
		if base.is_empty():
			return objetivo
		var img: Image = base[0]
		var iw0: = img.get_width()
		var ih0: = img.get_height()
		var mean: float = maxf(base[1], 0.05)
		var factors: = PackedFloat32Array()
		factors.resize(iw0 * ih0)
		for py in ih0:
			for px in iw0:
				var c: = img.get_pixel(px, py)
				factors[py * iw0 + px] = (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b) / mean
		entry = [factors, iw0, ih0, float(BASES_REALES[surface].tile_m)]
		_tinte_cache[surface] = entry
	var iw: int = entry[1]
	var tm: float = entry[3]
	var u: = int(fposmod(x / tm * iw, iw))
	var v: = int(fposmod((z + 4.0) / tm * iw, int(entry[2])))
	var f: float = entry[0][v * iw + u]
	return Color(minf(objetivo.r * f, 1.0), minf(objetivo.g * f, 1.0), minf(objetivo.b * f, 1.0))

static func _mapas_reales(surface: String) -> Array:
	if _mapas_cache.has(surface):
		return _mapas_cache[surface]
	var B: Dictionary = BASES_REALES[surface]
	var nt: Texture2D = load(B.normal)
	var rt: Texture2D = load(B.rugosidad)
	if nt == null or rt == null:
		return []
	var nim: = nt.get_image()
	var rim: = rt.get_image()
	nim.resize(256, 256, Image.INTERPOLATE_BILINEAR)
	rim.resize(256, 256, Image.INTERPOLATE_BILINEAR)
	var acc: = 0.0
	for y in 256:
		for x in 256:
			acc += rim.get_pixel(x, y).r
	var r_media: = acc / (256.0 * 256.0)
	var tm: float = B.tile_m
	var w: = 128
	var h: = 256
	var nimg: = Image.create(w, h, false, Image.FORMAT_RGB8)
	var rimg: = Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		var v: float = float(y) / h * 31.37
		for x in w:
			var u: float = float(x) / w * 14.4
			var tu: = int(fposmod(u / tm * 256.0, 256.0))
			var tv: = int(fposmod(v / tm * 256.0, 256.0))
			nimg.set_pixel(x, y, nim.get_pixel(tu, tv))
			var r: = clampf(B.rug_base + (rim.get_pixel(tu, tv).r - r_media), 0.05, 1.0)
			rimg.set_pixel(x, y, Color(r, r, r))
	nimg.generate_mipmaps()
	rimg.generate_mipmaps()
	_mapas_cache[surface] = [ImageTexture.create_from_image(nimg), ImageTexture.create_from_image(rimg)]
	return _mapas_cache[surface]

static var _hdr_cache: Texture2D = null

static func cielo_dia() -> Texture2D:
	# El HDR (2 MB) se cargaba en cada partido: load() lo libera si nadie
	# guarda la referencia, igual que pasaba con tennis_anims.tres.
	if _hdr_cache != null:
		return _hdr_cache
	_hdr_cache = load("res://assets/art/dia_despejado.hdr")
	return _hdr_cache


static func court_texture(surface: String, night: bool = false) -> ImageTexture:
	var cache_key: String = surface + ("_noche" if night else "_dia")
	if _court_cache.has(cache_key):
		return _court_cache[cache_key]
	var T: Dictionary = NIGHT_THEMES[surface] if night and NIGHT_THEMES.has(surface) else THEMES[surface]
	var w: = 1024
	var h: = 2048
	var img: = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(T.surround)
	var pxm_x: = w / 14.4
	var pxm_z: = h / 31.37
	var z_of: = func(py: float) -> float: return -4.0 + py / pxm_z
	var py_of: = func(z: float) -> float: return (z + 4.0) * pxm_z
	var px_of: = func(x: float) -> float: return (x + 7.2) * pxm_x

	var ix0: = int(px_of.call(-5.6))
	var ix1: = int(px_of.call(5.6))
	var iy0: = int(py_of.call(-0.15))
	var iy1: = int(py_of.call(L + 0.15))
	img.fill_rect(Rect2i(ix0, iy0, ix1 - ix0, iy1 - iy0), T.court)

	if surface == "grass":
		var k: = 0
		var z: = -4.0
		while z < L + 3.6:
			if k % 2 == 1:
				var y0: = int(py_of.call(max(z, -0.05)))
				var y1: = int(py_of.call(min(z + 3.0, L + 0.05)))
				if y1 > y0:
					img.fill_rect(Rect2i(ix0, y0, ix1 - ix0, y1 - y0), T.court2)
			z += 6.0
			k += 1

	if surface == "grass":
		var gpatch: = Image.create(256, 512, false, Image.FORMAT_RGBA8)
		for sy2 in 512:
			var zz2: float = -4.0 + float(sy2) / 512.0 * 31.37
			for sx2 in 256:
				var xx2: float = -7.2 + float(sx2) / 256.0 * 14.4
				var inside2: bool = absf(xx2) < 5.6 and zz2 > -0.15 and zz2 < L + 0.15
				var bcol: Color = img.get_pixel(int(px_of.call(xx2)), int(py_of.call(zz2))) if inside2 else T.surround
				bcol = _tinte_real("grass", xx2, zz2, bcol)
				var gn: float = 0.45 * _vnoise(xx2 * 4.2 + 30.0, zz2 * 4.2) + 0.55 * _vnoise(xx2 * 18.0, zz2 * 18.0 + 17.0)
				var t2: Color = bcol.lerp(Color("#6a7a3a"), maxf(0.0, gn - 0.45) * 0.10)
				t2 = t2.lerp(Color("#1e3818"), maxf(0.0, 0.48 - gn) * 0.09)
				gpatch.set_pixel(sx2, sy2, t2)
		gpatch.resize(w, h, Image.INTERPOLATE_BILINEAR)
		img = gpatch

	var rng: = RandomNumberGenerator.new()
	rng.seed = 7
	if surface == "clay":
		# Base de tierra real teñida; el ruido mineral queda solo como variación
		# suave de tono y el desgaste de las calles. Se genera a 256x512
		# como hierba y dura (antes 512x1024: cuatro veces más píxeles y
		# la pista de tierra tardaba ~3,9 s en generarse en nativo, el
		# grueso de la espera al arrancar un partido de Torneo en arcilla).
		# Luego se escala a 1024x2048 y las líneas se dibujan a tamaño
		# completo, así que solo el grano mineral queda algo más suave.
		var sw: = 256
		var sh: = 512
		var soil: = Image.create(sw, sh, false, Image.FORMAT_RGBA8)
		for sy in sh:
			var zz: float = -4.0 + float(sy) / sh * 31.37
			for sx in sw:
				var xx: float = -7.2 + float(sx) / sw * 14.4
				var inside: bool = absf(xx) < 5.6 and zz > -0.15 and zz < L + 0.15
				var base: Color = _tinte_real("clay", xx, zz, T.court if inside else T.surround)
				var grain: float = 0.57 * _vnoise(xx * 1.2 + 12.0, zz * 1.2) + 0.28 * _vnoise(xx * 4.8, zz * 4.8) + 0.15 * _vnoise(xx * 15.0, zz * 15.0)
				var tone: Color = base.lerp(Color("#c08a4e"), maxf(0.0, grain - 0.42) * 0.10)
				tone = tone.lerp(Color("#3c2410"), maxf(0.0, 0.50 - grain) * 0.08)
				var baseline: float = exp(-pow(minf(absf(zz - 0.4), absf(zz - L + 0.4)), 2.0) / 1.4)
				var lateral: float = 1.0 - smoothstep(2.4, 5.3, absf(xx))
				tone = tone.lerp(Color("#8a5c2c"), baseline * lateral * grain * 0.14)
				soil.set_pixel(sx, sy, tone)
		soil.resize(w, h, Image.INTERPOLATE_BILINEAR)
		img = soil

	elif surface == "hard":
		var paint: = Image.create(256, 512, false, Image.FORMAT_RGBA8)
		for sy3 in 512:
			var zz3: float = -4.0 + float(sy3) / 512.0 * 31.37
			for sx3 in 256:
				var xx3: float = -7.2 + float(sx3) / 256.0 * 14.4
				var inside3: bool = absf(xx3) < 5.6 and zz3 > -0.15 and zz3 < L + 0.15
				var base3: Color = _tinte_real("hard", xx3, zz3, T.court if inside3 else T.surround)
				var grain3: float = 0.14 * _vnoise(xx3 * 6.0 + 5.0, zz3 * 6.0) + 0.30 * _vnoise(xx3 * 12.0, zz3 * 12.0 + 9.0) + 0.56 * _vnoise(xx3 * 30.0, zz3 * 30.0)
				var tone3: Color = base3.lerp(Color("#2f6f9e"), maxf(0.0, grain3 - 0.50) * 0.10)
				tone3 = tone3.lerp(Color("#06264f"), maxf(0.0, 0.50 - grain3) * 0.12)
				var baseline3: float = exp(-pow(minf(absf(zz3 - 0.55), absf(zz3 - L + 0.55)), 2.0) / 2.6)
				var lateral3: float = 1.0 - smoothstep(2.2, 5.2, absf(xx3))
				tone3 = tone3.lerp(Color("#3a7196"), baseline3 * lateral3 * grain3 * 0.08)
				paint.set_pixel(sx3, sy3, tone3)
		paint.resize(w, h, Image.INTERPOLATE_BILINEAR)
		img = paint

	elif surface == "grass":
		var wear_c: = Color(0.42, 0.40, 0.20)
		for zc in [0.7, L - 0.7]:
			var px0: int = int(px_of.call(-4.6))
			var px1: int = int(px_of.call(4.6))
			var py0: int = int(py_of.call(zc - 1.2))
			var py1: int = int(py_of.call(zc + 1.2))
			for yy in range(py0, py1):
				var zz: float = z_of.call(yy)
				var dep: float = exp(-pow(zz - zc, 2.0) / (2.0 * 0.45 * 0.45))
				for xx in range(px0, px1):
					var wx: float = xx / pxm_x - 7.2
					var lat: float = 1.0 - smoothstep(2.0, 4.2, absf(wx))
					if lat <= 0.0:
						continue
					var nse: float = 0.65 * _vnoise(wx * 1.7, zz * 1.7) + 0.35 * _vnoise(wx * 5.1 + 40.0, zz * 5.1)
					var a: float = clampf(lat * dep * (0.30 + 0.70 * nse), 0.0, 1.0) * 0.30
					if a > 0.004:
						img.set_pixel(xx, yy, img.get_pixel(xx, yy).lerp(wear_c, a))
	var _ss: float = 0.075 if surface == "clay" else (0.045 if surface == "hard" else 0.03)
	var speckles: int = 22000 if surface != "grass" else 13000
	for n in speckles:
		var x: = rng.randi() % (w - 2)
		var y: = rng.randi() % (h - 2)
		var c: = Color(1, 1, 1, rng.randf_range(_ss * 0.3, _ss)) if rng.randf() < 0.5 else Color(0, 0, 0, rng.randf_range(_ss * 0.3, _ss))
		for dy in 2:
			for dx in 2:
				img.set_pixel(x + dx, y + dy, img.get_pixel(x + dx, y + dy).blend(c))

	for n in 2400:
		var zx: float = [0.6, L - 0.6, NZ - 1.2, NZ + 1.2][rng.randi() % 4]
		var x: = int(px_of.call(rng.randf_range(-3.4, 3.4)))
		var y: = int(py_of.call(zx + rng.randf_range(-0.5, 0.5)))
		if x >= 0 and x < w and y >= 0 and y < h:
			img.set_pixel(x, y, img.get_pixel(x, y).blend(Color(1, 1, 1, rng.randf_range(0.04, 0.1))))


	if surface == "grass":
		var dry: = Color("#5d6b3c")
		for zone in [[0.0, 0.05, 2.9, 1.1], [0.0, L - 0.05, 2.9, 1.1], [0.0, NZ - 6.4, 2.2, 0.8], [0.0, NZ + 6.4, 2.2, 0.8]]:
			for n2 in 3000:
				var a: = rng.randf() * TAU
				var rr: = sqrt(rng.randf())
				var zx2: float = zone[1] + sin(a) * rr * zone[3]
				var xx2: float = zone[0] + cos(a) * rr * zone[2]
				var x2: = int(px_of.call(xx2))
				var y2: = int(py_of.call(zx2))
				if x2 >= 0 and x2 < w and y2 >= 0 and y2 < h:
					img.set_pixel(x2, y2, img.get_pixel(x2, y2).lerp(dry, rng.randf_range(0.03, 0.07)))

	var line_c: Color = T.line
	var line: = func(x1: float, z1: float, x2: float, z2: float, w_m: float) -> void :
		var cx1: = int(px_of.call(x1))
		var cx2: = int(px_of.call(x2))
		var cy1: = int(py_of.call(z1))
		var cy2: = int(py_of.call(z2))
		var dx: int = cx2 - cx1
		var dy: int = cy2 - cy1
		var steps: int = max(abs(dx), abs(dy), 1)
		var hw: int = max(1, int(w_m * pxm_x / 2.0))
		for i in steps + 1:
			var t: = float(i) / steps
			var px: = int(cx1 + dx * t)
			var py: = int(cy1 + dy * t)
			img.fill_rect(Rect2i(px - hw, py - hw, hw * 2, hw * 2), line_c)
	line.call(-5.485, 0, 5.485, 0, LINE_W_BASE)
	line.call(-5.485, L, 5.485, L, LINE_W_BASE)
	line.call(-4.115, 0, -4.115, L, LINE_W_SIDE)
	line.call(4.115, 0, 4.115, L, LINE_W_SIDE)
	line.call(-5.485, 0, -5.485, L, LINE_W_SIDE)
	line.call(5.485, 0, 5.485, L, LINE_W_SIDE)
	line.call(-4.115, NZ - 6.4, 4.115, NZ - 6.4, LINE_W_SIDE)
	line.call(-4.115, NZ + 6.4, 4.115, NZ + 6.4, LINE_W_SIDE)
	line.call(0, NZ - 6.4, 0, NZ + 6.4, LINE_W_SIDE)
	line.call(0, 0, 0, 0.1, LINE_W_SIDE)
	line.call(0, L, 0, L - 0.1, LINE_W_SIDE)
	var wear_col: Color = T.court
	for n in 1800:
		var which: int = rng.randi() % 4
		var lx: float = 0.0
		var lz: float = 0.0
		if which == 0:
			lx = rng.randf_range(-5.485, 5.485)
			lz = [0.0, L][rng.randi() % 2]
		elif which == 1:
			lx = [-4.115, 4.115, -5.485, 5.485][rng.randi() % 4]
			lz = rng.randf_range(0.0, L)
		elif which == 2:
			lx = rng.randf_range(-4.115, 4.115)
			lz = [NZ - 6.4, NZ + 6.4][rng.randi() % 2]
		else:
			lx = 0.0
			lz = rng.randf_range(NZ - 6.4, NZ + 6.4)
		var wx: int = int(px_of.call(lx + rng.randf_range(-0.06, 0.06)))
		var wy: int = int(py_of.call(lz + rng.randf_range(-0.06, 0.06)))
		if wx >= 0 and wx < w and wy >= 0 and wy < h:
			img.set_pixel(wx, wy, img.get_pixel(wx, wy).lerp(wear_col, rng.randf_range(0.25, 0.6)))
	img.generate_mipmaps()
	var court_tex: ImageTexture = ImageTexture.create_from_image(img)
	_court_cache[cache_key] = court_tex
	return court_tex

static func surface_maps(surface: String) -> Array:
	if _surface_maps_cache.has(surface):
		return _surface_maps_cache[surface]
	if BASES_REALES.has(surface):
		var reales: = _mapas_reales(surface)
		if reales.size() == 2:
			_surface_maps_cache[surface] = reales
			return reales
	var w: = 128
	var h: = 256
	var heights: = PackedFloat32Array()
	heights.resize(w * h)
	var freq: float = 26.0 if surface == "grass" else (20.0 if surface == "clay" else 16.0)
	for y in h:
		var v: float = float(y) / h * 31.37 * 0.45
		for x in w:
			var u: float = float(x) / w * 14.4 * 0.45
			heights[y * w + x] = 0.62 * _vnoise(u * freq, v * freq) + 0.38 * _vnoise(u * freq * 3.3 + 7.0, v * freq * 3.3)
	var strength: float = 2.2 if surface == "clay" else (0.8 if surface == "hard" else 1.8)
	var rough_base: float = 0.9 if surface == "clay" else (0.76 if surface == "hard" else 0.92)
	var nimg: = Image.create(w, h, false, Image.FORMAT_RGB8)
	var rimg: = Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		var yd: int = (y - 1 + h) % h
		var yu: int = (y + 1) % h
		for x in w:
			var xl: int = (x - 1 + w) % w
			var xr: int = (x + 1) % w
			var hl: float = heights[y * w + xl]
			var hr: float = heights[y * w + xr]
			var hu: float = heights[yu * w + x]
			var hd: float = heights[yd * w + x]
			var n: = Vector3((hl - hr) * strength, (hu - hd) * strength, 1.0).normalized()
			nimg.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
			var rough: float = clampf(rough_base + (heights[y * w + x] - 0.5) * 0.16, 0.05, 1.0)
			rimg.set_pixel(x, y, Color(rough, rough, rough))
	nimg.generate_mipmaps()
	rimg.generate_mipmaps()
	var fallback_maps: Array = [ImageTexture.create_from_image(nimg), ImageTexture.create_from_image(rimg)]
	_surface_maps_cache[surface] = fallback_maps
	return fallback_maps

static func _hash2(x: int, y: int) -> float:
	var n: int = x * 374761393 + y * 668265263
	n = (n ^ (n >> 13)) * 1274126177
	return float((n ^ (n >> 16)) & 0x7fffffff) / float(0x7fffffff)

static func _vnoise(x: float, y: float) -> float:
	# Mismo ruido de siempre, con el hash en línea: se llama tres veces
	# por píxel al generar la pista y las cuatro llamadas a _hash2 por
	# muestra eran buena parte del tiempo de arranque del partido.
	var xi: int = int(floor(x))
	var yi: int = int(floor(y))
	var xf: float = x - xi
	var yf: float = y - yi
	var u: float = xf * xf * (3.0 - 2.0 * xf)
	var v: float = yf * yf * (3.0 - 2.0 * yf)
	var n1: int = xi * 374761393 + yi * 668265263
	n1 = (n1 ^ (n1 >> 13)) * 1274126177
	var a: float = float((n1 ^ (n1 >> 16)) & 0x7fffffff) / float(0x7fffffff)
	var n2: int = (xi + 1) * 374761393 + yi * 668265263
	n2 = (n2 ^ (n2 >> 13)) * 1274126177
	var b: float = float((n2 ^ (n2 >> 16)) & 0x7fffffff) / float(0x7fffffff)
	var n3: int = xi * 374761393 + (yi + 1) * 668265263
	n3 = (n3 ^ (n3 >> 13)) * 1274126177
	var c: float = float((n3 ^ (n3 >> 16)) & 0x7fffffff) / float(0x7fffffff)
	var n4: int = (xi + 1) * 374761393 + (yi + 1) * 668265263
	n4 = (n4 ^ (n4 >> 13)) * 1274126177
	var d: float = float((n4 ^ (n4 >> 16)) & 0x7fffffff) / float(0x7fffffff)
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)

static func ground_texture(surface: String, night: bool = false) -> ImageTexture:
	var ground_key: String = surface + ("_noche" if night else "_dia")
	if _ground_cache.has(ground_key):
		return _ground_cache[ground_key]
	var T: Dictionary = NIGHT_THEMES[surface] if night and NIGHT_THEMES.has(surface) else THEMES[surface]
	var s: = 256
	var small: = Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		var t: = float(y) / s
		var base_g: Color = T.out2.lerp(T.out, t)
		for x in s:
			var gx: float = float(x) / s * 12.0
			var gy: float = float(y) / s * 12.0
			var base: Color = _tinte_real(surface, gx, gy, base_g) if BASES_REALES.has(surface) else base_g
			var grain: float = 0.62 * _vnoise(gx * 2.0, gy * 2.0) + 0.38 * _vnoise(gx * 9.0 + 3.0, gy * 9.0)
			var col: Color = base.lerp(base.lightened(0.14), maxf(0.0, grain - 0.5) * 0.55)
			col = col.lerp(base.darkened(0.14), maxf(0.0, 0.5 - grain) * 0.55)
			small.set_pixel(x, y, col)
	var img: = small.duplicate()
	img.resize(512, 512, Image.INTERPOLATE_BILINEAR)
	var rng: = RandomNumberGenerator.new()
	rng.seed = 3
	for n in 3200:
		var x: = rng.randi() % 512
		var y: = rng.randi() % 512
		var c: = Color(1, 1, 1, rng.randf_range(0.015, 0.04)) if rng.randf() < 0.5 else Color(0, 0, 0, rng.randf_range(0.015, 0.045))
		img.set_pixel(x, y, img.get_pixel(x, y).blend(c))
	img.generate_mipmaps()
	var ground_tex: ImageTexture = ImageTexture.create_from_image(img)
	_ground_cache[ground_key] = ground_tex
	return ground_tex

static func net_texture() -> ImageTexture:
	if _net_cache != null:
		return _net_cache
	var w: = 1024
	var h: = 96
	var img: = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cord: = Color(0.05, 0.06, 0.08, 0.62)
	for x in range(0, w, 4):
		img.fill_rect(Rect2i(x, 10, 1, h - 10), cord)
	for y in range(10, h, 4):
		img.fill_rect(Rect2i(0, y, w, 1), cord)

	img.fill_rect(Rect2i(0, 0, w, 9), Color("#f2f2f2"))
	img.fill_rect(Rect2i(0, 9, w, 2), Color(0.75, 0.75, 0.78, 1.0))
	img.generate_mipmaps()
	_net_cache = ImageTexture.create_from_image(img)
	return _net_cache

static func string_texture() -> ImageTexture:
	if _string_cache != null:
		return _string_cache
	var w: = 256
	var h: = 320
	var img: = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var main_c: = Color(0.96, 0.95, 0.9, 0.75)
	var cross_c: = Color(0.88, 0.87, 0.82, 0.6)

	var cx: = w / 2.0
	var cy: = h / 2.0
	var rx: = w * 0.465
	var ry: = h * 0.475
	for x in range(6, w - 4, 13):
		var dxn: = (x + 1.0 - cx) / rx
		var hy: = ry * sqrt(maxf(0.0, 1.0 - dxn * dxn))
		img.fill_rect(Rect2i(x, int(cy - hy), 2, int(hy * 2.0)), main_c)
	for y in range(6, h - 4, 15):
		var dyn: = (y + 1.0 - cy) / ry
		var hx: = rx * sqrt(maxf(0.0, 1.0 - dyn * dyn))
		img.fill_rect(Rect2i(int(cx - hx), y, int(hx * 2.0), 3), cross_c)
	img.generate_mipmaps()
	_string_cache = ImageTexture.create_from_image(img)
	return _string_cache

static func crowd_texture() -> ImageTexture:
	if _crowd_cache != null:
		return _crowd_cache
	var w: = 512
	var h: = 256
	var img: = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color("#18203a"))
	var pal: = [Color("#c94b4b"), Color("#e8d7a8"), Color("#4b78c9"), Color("#e0a13a"), Color("#7b5fc2"), Color("#d9d9e6"), Color("#3f9e7a"), Color("#2a2f55")]
	var rng: = RandomNumberGenerator.new()
	rng.seed = 11
	for row in range(20, h, 12):
		var depth: = 1.0 - float(row) / h
		for x in range(0, w, 5):
			if rng.randf() < 0.82:
				var c: Color = pal[rng.randi() % pal.size()]
				c.a = 0.25 + rng.randf() * 0.6 * depth
				img.fill_rect(Rect2i(x + rng.randi() % 2, row + rng.randi() % 4, 3, 4), img.get_pixel(x, row).blend(c))
	img.generate_mipmaps()
	_crowd_cache = ImageTexture.create_from_image(img)
	return _crowd_cache

static func tier_texture() -> ImageTexture:
	if _tier_cache != null:
		return _tier_cache
	var w: = 1536
	var h: = 384
	var img: = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color("#151c2c"))
	var rng: = RandomNumberGenerator.new()
	rng.seed = 23
	var shirts: = [Color("#d94b3f"), Color("#e8b53a"), Color("#3f7fd9"), Color("#45a36b"), Color("#e8e4da"), Color("#d97f3a"), Color("#b45ad9"), Color("#3fb8b8"), Color("#e06a8a"), Color("#4a5f9e"), Color("#c9c04a"), Color("#35b8e0"), Color("#f07a3c"), Color("#7fd14a"), Color("#8a4f2e"), Color("#5d6472")]
	var skins: = [Color("#f2c79b"), Color("#d9a06b"), Color("#a06b3f"), Color("#7a4a28"), Color("#f5d7b5"), Color("#8a5a35")]
	var hairs: = [Color("#241a12"), Color("#3a2a18"), Color("#141414"), Color("#7a4a1e"), Color("#8a8078"), Color("#c9a25e")]
	var pants: = [Color("#1c2230"), Color("#222a3a"), Color("#2b3345"), Color("#3a4250"), Color("#141a24"), Color("#d9d4c8")]
	var muted: = [Color("#2a3242"), Color("#3a4250"), Color("#4a5262"), Color("#5d6472"), Color("#8a8078"), Color("#6b5a4a"), Color("#1c2230"), Color("#735f4f")]
	var rows: = 12
	var row_h: = h / rows
	var cols: = 64
	var col_w: = w / cols
	for r in rows:
		var base_y: = h - (r + 1) * row_h
		var depth: = float(r) / float(rows - 1)
		var dim: = lerpf(1.05, 0.60, depth)
		img.fill_rect(Rect2i(0, base_y + row_h - 6, w, 6), Color("#1d2536"))
		img.fill_rect(Rect2i(0, base_y + row_h - 8, w, 2), Color("#323c52"))
		for c in cols:
			if c % 11 == 5:
				continue
			if rng.randf() < 0.03:
				continue
			var x: = int(c * col_w + col_w * 0.5 + rng.randf_range(-4.0, 4.0))
			var y: = base_y + 7 + int(rng.randf_range(0.0, 3.0))
			var col: Color = shirts[rng.randi() % shirts.size()]
			if rng.randf() < 0.4:
				col = muted[rng.randi() % muted.size()]
			col = col.lerp(Color(0.2, 0.19, 0.2), rng.randf_range(0.06, 0.24)) * dim
			var skin: Color = skins[rng.randi() % skins.size()] * dim
			var hair: Color = hairs[rng.randi() % hairs.size()] * dim
			var pc: Color = pants[rng.randi() % pants.size()] * dim
			var bw: = 11
			var bh: = 17
			img.fill_rect(Rect2i(x - bw, y - 2, bw * 2, 3), pc)
			for by in range(0, bh):
				var k: float = float(by) / float(bh)
				var hw: int = int(bw * (1.0 - 0.2 * absf(k * 2.0 - 1.0)))
				img.fill_rect(Rect2i(x - hw, y + by, hw * 2, 1), col)
			img.fill_rect(Rect2i(x - bw, y + 2, 2, 10), col.lightened(0.18))
			img.fill_rect(Rect2i(x + bw - 2, y + 2, 2, 10), col.darkened(0.28))
			img.fill_rect(Rect2i(x - 2, y - 4, 4, 5), skin)
			for hy in range( -8, 5):
				var hw: int = int(sqrt(maxf(0.0, 64.0 - hy * hy)))
				if hy < -2:
					img.fill_rect(Rect2i(x - hw, y - 10 + hy, hw * 2, 1), hair)
				else:
					img.fill_rect(Rect2i(x - hw, y - 10 + hy, hw * 2, 1), skin)
			if rng.randf() < 0.22:
				img.fill_rect(Rect2i(x - 8, y - 14, 16, 3), Color("#e8e4da") * dim)
	for ax in [10, 30, 51]:
		img.fill_rect(Rect2i(int(ax * col_w) - 4, 0, 8, h), Color("#0a0f19"))
		img.fill_rect(Rect2i(int(ax * col_w) + 4, 0, 2, h), Color("#252d40"))
	img.fill_rect(Rect2i(0, int(h * 0.44), w, 11), Color("#111826"))
	img.fill_rect(Rect2i(0, int(h * 0.44), w, 2), Color("#5b6a86"))
	img.generate_mipmaps()
	_tier_cache = ImageTexture.create_from_image(img)
	return _tier_cache


static func night_sky_panorama() -> ImageTexture:
	if _night_sky_cache != null:
		return _night_sky_cache
	var w: = 512
	var h: = 256
	var img: = Image.create(w, h, false, Image.FORMAT_RGBA8)
	var top: = Color("#010b1c")
	var mid: = Color("#021024")
	var hor: = Color("#071a38")
	var rng: = RandomNumberGenerator.new()
	rng.seed = 91
	for y in h:
		var t: = float(y) / h
		var c: Color
		if t < 0.52:
			c = top.lerp(mid, pow(t / 0.52, 1.4))
			c = c.lerp(hor, pow(maxf(0.0, (t - 0.34) / 0.18), 1.6))
		else:
			c = hor.lerp(Color("#030814"), minf(1.0, (t - 0.52) / 0.12))
		img.fill_rect(Rect2i(0, y, w, 1), c)
		for k in 96:
			var x: = rng.randi() % w
			var d: = rng.randf_range(-0.004, 0.004)
			img.set_pixel(x, y, Color(clampf(c.r + d, 0.0, 1.0), clampf(c.g + d, 0.0, 1.0), clampf(c.b + d, 0.0, 1.0), 1.0))
	img.generate_mipmaps()
	_night_sky_cache = ImageTexture.create_from_image(img)
	return _night_sky_cache

static func glow_texture() -> ImageTexture:
	if _glow_cache != null:
		return _glow_cache
	var s: = 128
	var img: = Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c: = s / 2.0
	for y in s:
		for x in s:
			var d: = Vector2(x - c, y - c).length() / c
			if d < 1.0:
				var a: float = pow(1.0 - d, 2.2)
				img.set_pixel(x, y, Color(1, 0.97, 0.86, a * 0.85))
	img.generate_mipmaps()
	_glow_cache = ImageTexture.create_from_image(img)
	return _glow_cache

static func ball_texture() -> ImageTexture:
	if _ball_cache != null:
		return _ball_cache

	var w: = 64
	var h: = 64
	var img: = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color("#e6ff4d"))
	for x in w:
		var t: = float(x) / w * TAU
		var y1: = h * 0.5 + sin(t) * h * 0.22
		var y2: = h * 0.5 + sin(t + PI) * h * 0.22
		for dy in [-1, 0, 1]:
			img.set_pixel(x, (int(y1) + dy + h) % h, Color("#f7ffe0"))
			img.set_pixel(x, (int(y2) + dy + h) % h, Color("#f7ffe0"))
	img.generate_mipmaps()
	_ball_cache = ImageTexture.create_from_image(img)
	return _ball_cache

static func shadow_texture() -> ImageTexture:
	if _shadow_cache != null:
		return _shadow_cache
	var s: = 128
	var img: = Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c: = s / 2.0
	for y in s:
		for x in s:
			var d: = Vector2(x - c, y - c).length() / c
			if d < 1.0:
				var a: float = clamp(1.0 - d, 0.0, 1.0)
				img.set_pixel(x, y, Color(0, 0, 0, a * a * 0.85))
	img.generate_mipmaps()
	_shadow_cache = ImageTexture.create_from_image(img)
	return _shadow_cache

static func ring_texture() -> ImageTexture:
	if _ring_cache != null:
		return _ring_cache
	var s: = 128
	var img: = Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c: = s / 2.0
	for y in s:
		for x in s:
			var d: = Vector2(x - c, y - c).length() / c

			var ring: float = clampf(1.0 - absf(d - 0.7) / 0.16, 0.0, 1.0)
			var halo: float = clampf(1.0 - absf(d - 0.9) / 0.1, 0.0, 1.0)
			var fill: float = clampf(1.0 - d / 0.52, 0.0, 1.0) * 0.18
			var dot: float = clampf(1.0 - d / 0.12, 0.0, 1.0)
			var a: float = maxf(ring, maxf(halo * 0.75, maxf(fill, dot)))
			if a <= 0.0:
				continue
			var shade: float = 0.85 if halo > ring else 1.0
			img.set_pixel(x, y, Color(shade, shade, shade, clampf(a, 0.0, 1.0)))
	img.generate_mipmaps()
	_ring_cache = ImageTexture.create_from_image(img)
	return _ring_cache

static func sky_panorama() -> ImageTexture:
	if _sky_cache != null:
		return _sky_cache
	# Antes 2048x1024: el cielo es un degradado con nubes suaves, no necesita
	# 2 Mpx. A 1024x512 se generan 4 veces menos píxeles (y las nubes, con
	# radios en función de w, se escalan solas). La proporción 2:1 se mantiene,
	# así que PanoramaSkyMaterial lo recibe igual.
	var w: = 1024
	var h: = 512
	var img: = Image.create(w, h, false, Image.FORMAT_RGBA8)
	var top: = Color("#2f6fc4")
	var hor: = Color("#9ec0e8")
	var gnd: = Color("#7aa06a")
	for y in h:
		var t: = float(y) / h
		var c: Color
		if t < 0.5:
			c = top.lerp(hor, pow(t * 2.0, 1.6))
		else:
			c = hor.lerp(gnd, (t - 0.5) * 2.0)
		img.fill_rect(Rect2i(0, y, w, 1), c)
	var rng: = RandomNumberGenerator.new()
	rng.seed = 7
	for b in 34:
		var rx: = 110.0 + rng.randf() * 220.0
		var ry: = rx * (0.1 + rng.randf() * 0.1)
		var cx: = int(rx + rng.randf() * (w - 2.0 * rx))
		var cy: = int(h * (0.36 + rng.randf() * 0.13))
		var base_a: = 0.3 + rng.randf() * 0.3
		for py in range(maxi(cy - int(ry), 0), mini(cy + int(ry), h / 2)):
			for px in range(cx - int(rx), cx + int(rx)):
				var dx: = float(px - cx) / rx
				var dy: = float(py - cy) / ry
				var d: = dx * dx + dy * dy
				if d < 1.0:
					var a: = (1.0 - d) * (1.0 - d) * base_a
					var old: = img.get_pixel(px, py)
					img.set_pixel(px, py, old.lerp(Color(1, 1, 1, 1), a))
	img.generate_mipmaps()
	_sky_cache = ImageTexture.create_from_image(img)
	return _sky_cache

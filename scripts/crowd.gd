class_name CrowdFX
extends Node3D




var mm_body: MultiMeshInstance3D
var mm_head: MultiMeshInstance3D
var mm_legs: MultiMeshInstance3D
var base_pos: Array[Vector3] = []
var face_rot: Array[Basis] = []
var head_yaw: Array[float] = []
var body_seated_basis: Array[Basis] = []
var body_standing_basis: Array[Basis] = []
var leg_basis: Array[Basis] = []
var ball_pos: = Vector3(0, 1.0, 11.885)
var phases: Array[float] = []
var jitters: Array[float] = []
var shirt_cols: Array[Color] = []
var skin_cols: Array[Color] = []
var pants_cols: Array[Color] = []
var empty: Array[bool] = []
var cam_z: = -8.3
var cam_hidden: Array[bool] = []
var mm_cap: MultiMeshInstance3D
var cap_ok: Array[bool] = []
var cap_cols: Array[Color] = []
var stand_up: Array[bool] = []
var builds: Array[Vector2] = []
var ova_t: = 0.0
var sil_t: = 0.0
var time: = 0.0
var exc: = 0.0
var force_ovation: = false
var vis_acc: = 0.0
var n: = 0
var night: = false
# Optimización de público (ver update()):
# - density: 1.0 = comportamiento actual; 0.5 genera 1 de cada 2 personas.
#   Es un parámetro de build(), con valor por defecto, para no romper la API.
# - low_power: en modo bajo los cuerpos se actualizan cada ~100 ms en vez de
#   cada ~66 ms (15 Hz).
# - body_updated_this_tick: true solo en los ticks en que se reescriben
#   cuerpo/piernas. Los tests deben comprobar la transformada del cuerpo
#   solo cuando es true; la cabeza se actualiza en mitades alternas por
#   tick (~15 Hz efectivo, 30 Hz en ovación, cuando se nota el gesto).
var density: float = 1.0
var low_power: bool = false
var body_updated_this_tick: bool = false
var _body_acc: float = 0.0
var _person_counter: int = 0
var _bodies_frozen_written: bool = false
var _head_half: int = 0

const SHIRTS: = ["#e2413a", "#f2c230", "#2f7fe0", "#3fb05c", "#f2f2f0", "#e06a2f", "#b45ad9", "#2fc4c4", "#ff8fb1", "#1f4fa8", "#d9d04a", "#e8e8e8", "#d93f7f", "#35b8e0", "#f07a3c", "#7fd14a"]

const MUTED: = ["#4a5262", "#5d6472", "#737b88", "#8f95a0", "#a8a294", "#3f4756", "#857a6a", "#626a78"]
const SKINS: = ["#f2c79b", "#d9a06b", "#a06b3f", "#7a4a28", "#f5d7b5", "#8a5a35"]
const PANTS: = ["#1c2230", "#222a3a", "#2b3345", "#3a4250", "#141a24", "#d9d4c8", "#4a3b32", "#1f334d"]

func _mat() -> StandardMaterial3D:
	var m: = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.68, 0.69, 0.74) if night else Color(0.78, 0.76, 0.74)
	return m

func build(density: float = 1.0) -> void :
	self.density = clampf(density, 0.05, 1.0)
	_person_counter = 0
	var rng: = RandomNumberGenerator.new()
	rng.seed = 20261011

	var stands: Array = []

	stands.append([Vector3(-21.0, 1.45, 29.4), Vector3(1, 0, 0), Vector3(0, 0.56, 0.42), 43, 12, Basis(Vector3.UP, PI), Vector3(0, 0, 1), [13, 26]])

	stands.append([Vector3(14.3, 1.45, -2.0), Vector3(0, 0, 1), Vector3(0.42, 0.56, 0), 31, 12, Basis(Vector3.UP, - PI * 0.5), Vector3(1, 0, 0), [14]])
	stands.append([Vector3(-14.3, 1.45, -2.0), Vector3(0, 0, 1), Vector3(-0.42, 0.56, 0), 31, 12, Basis(Vector3.UP, PI * 0.5), Vector3(-1, 0, 0), [14]])
	stands.append([Vector3(-21.0, 1.45, -10.0), Vector3(1, 0, 0), Vector3(0, 0.56, -0.42), 43, 5, Basis(), Vector3(0, 0, -1), [13, 26]])

	var step_mat: = StandardMaterial3D.new()
	step_mat.albedo_color = Color("#2e3749")
	step_mat.roughness = 1.0
	var aisle_mat: = StandardMaterial3D.new()
	aisle_mat.albedo_color = Color("#38425a")
	aisle_mat.roughness = 1.0
	for st in stands:
		var org: Vector3 = st[0]
		var dc: Vector3 = st[1]
		var dr: Vector3 = st[2]
		var back: Vector3 = st[6]
		var aisles: Array = st[7]
		for r in st[4]:
			var rc: Vector3 = org + dc * (st[3] - 1) * 0.5 + dr * r
			var along: = dc.abs()
			var step_sz: Vector3 = Vector3.ONE * 0.95 + along * (float(st[3]) + 1.0 - 0.95)
			step_sz.y = 0.55
			var step: = MeshInstance3D.new()
			var sb: = BoxMesh.new()
			sb.size = step_sz
			sb.material = step_mat
			step.mesh = sb
			step.position = rc + Vector3(0, -0.295, 0) + back * 0.22
			step.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(step)

			for ax in aisles:
				var ac: Vector3 = org + dc * ax + dr * r
				var strip: = MeshInstance3D.new()
				var ab: = BoxMesh.new()
				ab.size = Vector3.ONE * 0.97 + along * 0.5 as Vector3
				ab.size.y = 0.58
				ab.material = aisle_mat
				strip.mesh = ab
				strip.position = ac + Vector3(0, -0.29, 0) + back * 0.22
				strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(strip)
			for c in st[3]:
				if c in aisles:
					continue
				# Primera fila de los fondos libre para no tapar al jugador cercano.
				if r == 0 and dc.x != 0.0:
					continue
				_add_person(org + dc * c + dr * r, st[5], r, c, org, rng)
	for st in stands:
		var eorg: Vector3 = st[0]
		var edc: Vector3 = st[1]
		var edr: Vector3 = st[2]
		for r in st[4]:
			if r == 0 and edc.x != 0.0:
				continue
			for c in st[3] - 1:
				_add_person(eorg + edc * (c + 0.5) + edr * r, st[5], r, c, eorg, rng, true)
	n = base_pos.size()
	cam_hidden.resize(n)


	for st in stands:
		var org2: Vector3 = st[0]
		var dc2: Vector3 = st[1]
		var dr2: Vector3 = st[2]
		var back2: Vector3 = st[6]
		var along2: = dc2.abs()
		var top: Vector3 = org2 + dc2 * (st[3] - 1) * 0.5 + dr2 * (st[4] - 1)
		var width2: float = float(st[3]) + 1.0

		var walk: = MeshInstance3D.new()
		var wb: = BoxMesh.new()
		var wsz: Vector3 = Vector3.ONE * 4.2 + along2 * (width2 - 4.2)
		wsz.y = 0.5
		wb.size = wsz
		wb.material = step_mat
		walk.mesh = wb
		walk.position = top + Vector3(0, -0.27, 0) + back2 * (0.22 + 2.1)
		walk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(walk)

		var rim: = MeshInstance3D.new()
		var rb: = BoxMesh.new()
		var rsz: Vector3 = Vector3.ONE * 0.35 + along2 * (width2 - 0.35)
		rsz.y = 1.15
		rb.size = rsz
		rb.material = step_mat
		rim.mesh = rb
		rim.position = top + Vector3(0, 0.52, 0) + back2 * 4.15
		rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rim)

		var skirt: = MeshInstance3D.new()
		var kb: = BoxMesh.new()
		var ksz: Vector3 = Vector3.ONE * 0.8 + along2 * (width2 - 0.8)
		ksz.y = 0.75
		kb.size = ksz
		kb.material = step_mat
		skirt.mesh = kb
		skirt.position = org2 + dc2 * (st[3] - 1) * 0.5 + Vector3(0, -0.42, 0) + back2 * 0.35
		skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(skirt)

	var body_mesh: = CapsuleMesh.new()
	body_mesh.radius = 0.15
	body_mesh.height = 0.46
	body_mesh.radial_segments = 6
	body_mesh.rings = 2
	var head_mesh: = SphereMesh.new()
	head_mesh.radius = 0.105
	head_mesh.height = 0.21
	head_mesh.radial_segments = 6
	head_mesh.rings = 2
	var legs_mesh: = BoxMesh.new()
	legs_mesh.size = Vector3(0.32, 0.28, 0.18)

	var mmb: = MultiMesh.new()
	mmb.transform_format = MultiMesh.TRANSFORM_3D
	mmb.use_colors = true
	mmb.mesh = body_mesh
	mmb.instance_count = n
	var mmh: = MultiMesh.new()
	mmh.transform_format = MultiMesh.TRANSFORM_3D
	mmh.use_colors = true
	mmh.mesh = head_mesh
	mmh.instance_count = n
	var mml: = MultiMesh.new()
	mml.transform_format = MultiMesh.TRANSFORM_3D
	mml.use_colors = true
	mml.mesh = legs_mesh
	mml.instance_count = n
	for i in n:
		mmb.set_instance_color(i, shirt_cols[i])
		mmh.set_instance_color(i, skin_cols[i])
		mml.set_instance_color(i, pants_cols[i])
	mm_body = MultiMeshInstance3D.new()
	mm_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mm_body.multimesh = mmb
	mm_body.material_override = _mat()
	add_child(mm_body)
	mm_head = MultiMeshInstance3D.new()
	mm_head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mm_head.multimesh = mmh
	mm_head.material_override = _mat()
	add_child(mm_head)
	mm_legs = MultiMeshInstance3D.new()
	mm_legs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mm_legs.multimesh = mml
	mm_legs.material_override = _mat()
	add_child(mm_legs)

	var cap_mesh: = CylinderMesh.new()
	cap_mesh.top_radius = 0.128
	cap_mesh.bottom_radius = 0.13
	cap_mesh.height = 0.1
	cap_mesh.radial_segments = 6
	var mmc: = MultiMesh.new()
	mmc.transform_format = MultiMesh.TRANSFORM_3D
	mmc.use_colors = true
	mmc.mesh = cap_mesh
	mmc.instance_count = n
	for i in n:
		mmc.set_instance_color(i, cap_cols[i])
	mm_cap = MultiMeshInstance3D.new()
	mm_cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mm_cap.multimesh = mmc
	mm_cap.material_override = _mat()
	add_child(mm_cap)
	for i in n:
		body_seated_basis.append(face_rot[i].scaled(Vector3(1.18 * builds[i].x, 0.9 * builds[i].y, 1.05 * builds[i].x)))
		body_standing_basis.append(face_rot[i].scaled(Vector3(1.18 * builds[i].x, 1.14 * builds[i].y, 1.05 * builds[i].x)))
		leg_basis.append(face_rot[i].scaled(Vector3(1.0, 0.9, 0.9)))
	var zero_t: = Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO)
	for i in n:
		if empty[i]:
			mmb.set_instance_transform(i, zero_t)
			mmh.set_instance_transform(i, zero_t)
			mml.set_instance_transform(i, zero_t)
			mmc.set_instance_transform(i, zero_t)
		elif not cap_ok[i]:
			mmc.set_instance_transform(i, zero_t)
	CourtBuilder.merge_static_boxes(self)

# Reparto uniforme de asientos para una densidad dada: la persona número
# counter (desde 1) se queda si al pasar de counter-1 a counter el total
# esperado cruza un entero. Con 0.5 alterna queda/salta (antes el patrón
# %4 dejaba pares de huecos seguidos en BAJA) y con 0.75 salta 1 de cada 4,
# siempre con el mismo número de personas que la fracción pedida.
static func density_keeps(counter: int, density: float) -> bool:
	if density >= 1.0:
		return true
	return floorf(float(counter) * density) > floorf(float(counter - 1) * density)

func _add_person(p0: Vector3, rot: Basis, r: int, c: int, org: Vector3, rng: RandomNumberGenerator, extra: bool = false) -> void :
	# Densidad: con density < 1.0 se salta una fracción determinista de
	# personas (p. ej. 1 de cada 2 con 0.5) antes de tocar ningún array, así
	# que todos los arrays paralelos siguen alineados.
	_person_counter += 1
	if not density_keeps(_person_counter, density):
		return
	var p: Vector3 = p0
	p.x += rng.randf_range(-0.16, 0.16)
	p.z += rng.randf_range(-0.16, 0.16)
	base_pos.append(p)
	face_rot.append(rot)
	head_yaw.append(atan2(p.x - ball_pos.x, p.z - ball_pos.z) + PI)
	phases.append(rng.randf_range(0.0, TAU))
	jitters.append(rng.randf_range(0.7, 1.3))
	var blk: = int(c / 7) + int(r / 2) * 8
	var brng: = RandomNumberGenerator.new()
	brng.seed = 991 + blk * 37 + int(org.x * 3.0) + int(org.z)
	var block_col: = Color(MUTED[brng.randi_range(0, MUTED.size() - 1)])
	if brng.randf() < 0.6:
		block_col = Color(SHIRTS[brng.randi_range(0, SHIRTS.size() - 1)])
	var prng: = RandomNumberGenerator.new()
	prng.seed = 5003 + blk * 131 + c * 17 + r * 7 + (97 if extra else 0)
	var col: = block_col
	if prng.randf() < 0.35:
		col = Color(SHIRTS[prng.randi_range(0, SHIRTS.size() - 1)])
	elif prng.randf() < 0.08:
		col = Color(MUTED[prng.randi_range(0, MUTED.size() - 1)])
	col = col.lerp(Color(0.24, 0.22, 0.21), prng.randf_range(0.36, 0.56))
	# Profundidad por fila: las filas traseras (r hasta 11) se oscurecen
	# hasta un 35 %, para que la grada no sea un mosaico plano de un solo tono.
	col *= lerpf(1.0, 0.65, clampf(float(r) / 11.0, 0.0, 1.0))
	var skin: Color = Color(SKINS[prng.randi_range(0, SKINS.size() - 1)])
	var pants: Color = Color(PANTS[prng.randi_range(0, PANTS.size() - 1)]).lerp(Color(0.18, 0.18, 0.22), prng.randf_range(0.0, 0.2))
	if night:
		# Penumbra de grada nocturna: baja saturación y valores oscuros para
		# que los bloques de colores no canten en los cambios de lado.
		col = col.lerp(Color(0.13, 0.15, 0.19), 0.25).darkened(0.05)
		skin = skin.darkened(0.18)
		pants = pants.darkened(0.15)
	shirt_cols.append(col)
	skin_cols.append(skin)
	pants_cols.append(pants)
	empty.append(r == 6 or prng.randf() < 0.09)
	var CAPS: = ["#e8e4da", "#d94f3d", "#3f7fd9", "#2f3644", "#e8b53a"]
	cap_ok.append(prng.randf() < 0.32 and not empty[empty.size() - 1])
	cap_cols.append(Color(CAPS[prng.randi_range(0, CAPS.size() - 1)]))
	stand_up.append(prng.randf() < 0.45)
	builds.append(Vector2(prng.randf_range(0.82, 1.2), prng.randf_range(0.86, 1.14)))

func react(is_error: bool) -> void :
	if is_error:
		sil_t = 2.2
	else:
		ova_t = 2.8


const FLASH_SITES: = 60
var flash_t: = 0.0
var flash_mm: MultiMeshInstance3D = null
var flash_seats: Array[int] = []


static func flash_pulse(t: float, phase: float, period: float) -> float:
	var x: float = fposmod(t + phase, period)
	return 1.0 if x < 0.11 else 0.0

func start_flashes(dur: float) -> void :
	if n == 0:
		return
	if flash_mm == null:
		var sm: = SphereMesh.new()
		sm.radius = 0.3
		sm.height = 0.6
		sm.radial_segments = 8
		sm.rings = 4
		var fmat: = StandardMaterial3D.new()
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fmat.albedo_color = Color(1.0, 1.0, 0.92)
		sm.material = fmat
		var mm: = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = sm
		mm.instance_count = FLASH_SITES
		flash_mm = MultiMeshInstance3D.new()
		flash_mm.name = "CameraFlashes"
		flash_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flash_mm.multimesh = mm
		add_child(flash_mm)

		var far: Array[int] = []
		for i in n:
			if not empty[i] and base_pos[i].z > 20.0:
				far.append(i)
		var step: int = maxi(1, far.size() / FLASH_SITES)
		var i: = 0
		while flash_seats.size() < FLASH_SITES and i < far.size():
			flash_seats.append(far[i])
			i += step
		while flash_seats.size() < FLASH_SITES:
			flash_seats.append(0)
	flash_mm.visible = true
	flash_t = dur

func _update_flashes(dt: float) -> void :
	if flash_mm == null:
		return
	if flash_t > 0.0:
		flash_t -= dt
	for k in FLASH_SITES:
		var on: float = 0.0
		if flash_t > 0.0:
			on = flash_pulse(time, float(k) * 0.37, 0.9 + float(k % 5) * 0.13)
		var p: Vector3 = base_pos[flash_seats[k]] + Vector3(0, 1.0, 0)
		flash_mm.multimesh.set_instance_transform(k, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * on), p))

func _hide_for_cam(pz: float) -> bool:
	# Esconde el publico sentado entre la camara y la pista (banda cercana
	# bajo la camara), para que no tape al jugador cercano en el fondo.
	if cam_z > 14.885:
		return pz > 24.5 and pz < cam_z + 0.6
	if cam_z < 8.885:
		return pz < -0.7 and pz > cam_z - 0.6
	return false

func update(dt: float, rally_exc: float) -> void :
	time += dt
	_update_flashes(dt)
	vis_acc += dt
	if vis_acc < 0.033:
		body_updated_this_tick = false
		return
	dt = vis_acc
	vis_acc = 0.0
	# Mitad del público por tick: las cabezas se reparten en dos mitades
	# alternas (~15 Hz efectivo en vez de 30 Hz). En ovación van todas,
	# porque ahí el gesto es lo que se nota.
	_head_half = 1 - _head_half
	exc = lerpf(exc, rally_exc, clampf(dt * 4.0, 0.0, 1.0))
	if ova_t > 0.0:
		ova_t -= dt
	if sil_t > 0.0:
		sil_t -= dt
	var ova: = force_ovation or ova_t > 0.0
	var frozen: = sil_t > 0.0 and not ova
	# Cadencia de cuerpos: la cabeza sigue a la pelota en mitades alternas
	# por tick (~15 Hz efectivo, 30 Hz en ovación) porque es lo que se nota
	# al seguir la bola, pero cuerpo y piernas se reescriben a ~15 Hz
	# (cada ~100 ms en modo bajo). En ovación el salto es el gesto visible,
	# así que ahí el cuerpo va a cada tick.
	# En silencio (frozen) el cuerpo es constante (y = -0.05, sentado), así
	# que se escribe una sola vez y luego se congela.
	_body_acc += dt
	# Intervalos con margen frente al redondeo de 1/30 s: 0.06 s se alcanza
	# en 2 ticks visuales (~15 Hz) y 0.09 s en 3 ticks (~100 ms en modo bajo).
	var body_interval: float = 0.09 if low_power else 0.06
	# En silencio el cuerpo es constante (y = -0.05, sentado): no se
	# reescribe, salvo la primera vez (frozen_first, abajo).
	var do_body: bool = (ova or _body_acc >= body_interval) and not frozen
	if do_body:
		_body_acc = 0.0
	if not frozen:
		_bodies_frozen_written = false
	var frozen_first: bool = frozen and not _bodies_frozen_written
	body_updated_this_tick = do_body or frozen_first
	var bodies: MultiMesh = mm_body.multimesh
	var legs: MultiMesh = mm_legs.multimesh
	var heads: MultiMesh = mm_head.multimesh
	var caps: MultiMesh = mm_cap.multimesh
	var zero_t: = Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO)
	for i in n:
		if empty[i]:
			continue
		var zh: = _hide_for_cam(base_pos[i].z)
		var cam_changed: bool = zh != cam_hidden[i]
		if cam_changed:
			cam_hidden[i] = zh
			if zh:
				bodies.set_instance_transform(i, zero_t)
				legs.set_instance_transform(i, zero_t)
				heads.set_instance_transform(i, zero_t)
				caps.set_instance_transform(i, zero_t)
		if zh:
			continue
		var p: Vector3 = base_pos[i] + Vector3(0, 0.13, 0)
		var ph: float = phases[i]
		var y: = 0.0
		if frozen:
			y = -0.05
		elif ova:


			var boost: = 2.0 if stand_up[i] else 1.0
			y = absf(sin(time * 7.5 * jitters[i] - (p.x + p.z) * 0.35 + ph)) * 0.22 * boost
		else:
			var amp: float = 0.055 + 0.12 * exc
			var frq: float = 1.9 + 4.5 * exc
			y = sin(time * frq * jitters[i] + ph) * amp

		# Cuerpo/piernas solo en su cadencia (o al reaparecer tras la cámara,
		# o la primera vez en silencio). La cabeza se escribe siempre abajo.
		var write_body: bool = do_body or cam_changed or frozen_first
		if write_body:
			var body_basis: Basis = body_standing_basis[i] if ova and stand_up[i] else body_seated_basis[i]
			var t: = Transform3D(body_basis, p + Vector3(0, y + 0.42, 0))
			bodies.set_instance_transform(i, t)
			legs.set_instance_transform(i, Transform3D(leg_basis[i], p + Vector3(0, y + 0.16, 0)))

		# Cabeza y gorra: solo la mitad que toca este tick, salvo en ovación.
		if ova or (i % 2) == _head_half:
			var ty: float = atan2(p.x - ball_pos.x, p.z - ball_pos.z) + PI
			head_yaw[i] = lerp_angle(head_yaw[i], ty, minf(1.0, dt * 4.5))
			var sy: = 1.0
			var bt: float = fmod(time * 0.31 * jitters[i] + phases[i] * 3.0, 6.5)
			if bt < 0.1:
				sy = 0.35
			var head_base: = y + 0.42 + 0.34 * builds[i].y
			if ova and stand_up[i]:
				head_base += 0.16
			var t: = Transform3D(Basis(Vector3.UP, head_yaw[i]).scaled(Vector3(1.05, sy * 1.05, 1.05)), p + Vector3(0, head_base, 0))
			heads.set_instance_transform(i, t)

			if cap_ok[i]:
				caps.set_instance_transform(i, Transform3D(Basis.IDENTITY, p + Vector3(0, head_base + 0.14, 0)))
	if frozen:
		_bodies_frozen_written = true

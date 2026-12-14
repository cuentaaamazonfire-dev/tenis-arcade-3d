class_name MatchView
extends Node3D



class PauseGuard extends Node:
	var mv: Node

	func _unhandled_input(event: InputEvent) -> void :
		mv._on_pause_input(event)

signal match_finished(win: bool)
signal quit_to_menu

const L: = 23.77
const NZ: = L / 2.0

# Densidad de público por calidad (0 Baja, 1 Media, 2 Alta). Es la pieza que
# faltaba para que la optimización del público tuviera efecto en el juego.
static func crowd_density_for_quality(q: int) -> float:
	return [0.5, 0.75, 1.0][clampi(q, 0, 2)]

# En Baja y Media los cuerpos del público van a ~100 ms en vez de ~15 Hz.
static func crowd_low_power_for_quality(q: int) -> bool:
	return clampi(q, 0, 2) <= 1

# MSAA 2x solo en Alta; en Baja/Media se desactiva al entrar al partido
# porque es coste por píxel en toda la escena.
static func msaa_for_quality(q: int) -> int:
	return Viewport.MSAA_DISABLED if clampi(q, 0, 2) < 2 else Viewport.MSAA_2X
var sim: TennisSim
var court: Node3D
var crowd: CrowdFX
var rigs: = []
var fx_rng := RandomNumberGenerator.new()
var hit_fx: Array = []
var spark_fx: Array = []
var ball_mesh: MeshInstance3D
var ball_mat: StandardMaterial3D
var seam_mat: StandardMaterial3D
var clay_tint: = 0.0
var leg_dust: = 0.0
var _prev_p0_spd: = 0.0
var _brake_cool: = 0.0
var ball_shadow: MeshInstance3D
var ball_seam: MeshInstance3D
var shadows: = []
var shadow_heads: = []
var shadow_rackets: = []
var ball_shadow_mat: StandardMaterial3D
const BOUNCE_RING_Y: float = 0.075
var bounce_ring: MeshInstance3D
var bounce_ring_mat: StandardMaterial3D
var trail: = []
var flashes: = []
var flash_t: = 0.0
var sweat_v: = 0.0
var _fatigue: = 0.0
var cam: Camera3D
var fill_light: DirectionalLight3D
var night_mode: bool = false

const CAM_MODES: = [
	# Encuadre anterior a Arreglosv1 (restaurado a petición de José): más alto y lejano,
	# con plano cercano grande en la mitad lejana para no ver dentro de la grada.
	{"pos": Vector3(0, 3.3, -8.3), "fov": 40.0, "look_y": -0.5},
	{"pos": Vector3(0, 10.5, -21.4), "fov": 19.46, "look_y": -0.78},
]
var cam_mode: = 1

# Cámara VT (v6, por defecto): pose alta fija detrás de la línea de fondo
# durante el peloteo, sin paneo, sin empujón y sin repetición automática;
# el primer plano solo sale al final de set/partido. La tecla C (o el
# botón de cámara táctil) alterna al modo cinematográfico actual.
var vt_cam: = true
var _vt_closeup_ok: = false

func _vt_active() -> bool:
	return vt_cam and cam_mode == 1

static func camera_pose(mode: int, near: bool) -> Dictionary:
	# Misma altura, distancia y FOV en los dos lados: solo se refleja Z sobre
	# la red. Es la única fuente de verdad para cámara, también en tests.
	var cc: Dictionary = CAM_MODES[mode]
	var z: float = float(cc["pos"].z) if near else 2.0 * NZ - float(cc["pos"].z)
	return {"pos": Vector3(cc["pos"].x, cc["pos"].y, z), "fov": cc["fov"], "look_y": cc["look_y"]}
var hud: MatchHUD
var sfx: SoundKit
var dust_pool: = []
var ring_pool: = []

static func ring_params(spd: float) -> Vector2:

	var f: = clampf(spd / 45.0, 0.0, 1.0)
	return Vector2(minf(0.6 + 1.0 * f, 1.25), 0.8 + 0.2 * f)

static var _mini_ring_cache: ImageTexture = null

func _make_ring_tex() -> ImageTexture:
	# Anillo pequeño (64x64) determinista: se regeneraba en cada partido.
	if _mini_ring_cache != null:
		return _mini_ring_cache
	var img: = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var r: = Vector2(x - 31.5, y - 31.5).length() / 31.5
			var a: = clampf(1.0 - absf(r - 0.75) / 0.24, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_mini_ring_cache = ImageTexture.create_from_image(img)
	return _mini_ring_cache

func _set_char_layers(n: Node) -> void:
	if n is VisualInstance3D:
		n.layers = 3
	for c in n.get_children():
		_set_char_layers(c)

func _build_char_rim() -> void:
	# Luz de contorno fría solo para los personajes (capa 2). Los focos de
	# pista siguen iluminando la escena; esto separa al jugador del fondo.
	var rim: = DirectionalLight3D.new()
	rim.light_color = Color("#9fd4ff")
	rim.light_energy = 0.55
	rim.light_cull_mask = 2
	rim.shadow_enabled = false
	rim.rotation_degrees = Vector3(-18, 200, 0)
	add_child(rim)

func _build_hit_fx() -> void :
	var glow: = TexGen.glow_texture()
	for i in 4:
		var m: = MeshInstance3D.new()
		var q: = QuadMesh.new()
		q.size = Vector2.ONE
		var mat: = StandardMaterial3D.new()
		mat.albedo_texture = glow
		mat.albedo_color = Color(1, 1, 0.55, 0)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.no_depth_test = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		q.material = mat
		m.mesh = q
		m.visible = false
		add_child(m)
		hit_fx.append({"m": m, "mat": mat, "life": 0.0, "max": 0.12, "base": 1.0})
	for i in 28:
		var s: = MeshInstance3D.new()
		var sm: = SphereMesh.new()
		sm.radius = 0.032
		sm.height = 0.064
		sm.radial_segments = 6
		sm.rings = 3
		var smat: = StandardMaterial3D.new()
		smat.albedo_color = Color(1, 0.9, 0.4, 0)
		smat.emission_enabled = true
		smat.emission = Color(1, 0.85, 0.3)
		smat.emission_energy_multiplier = 2.0
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.material = smat
		s.mesh = sm
		s.visible = false
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(s)
		spark_fx.append({"m": s, "mat": smat, "life": 0.0, "max": 0.22, "v": Vector3.ZERO})

func spawn_hit_fx(pos: Vector3, spd: float, kind: String, charge: float = 1.0) -> void :
	var p: float = clampf((spd - 27.0) / 22.0, 0.0, 1.0) * clampf(charge, 0.8, 1.5)
	if p <= 0.0:
		return
	var col: = Color(1.0, 0.92, 0.55)
	if kind == "smash":
		col = Color(1.0, 0.55, 0.28)
	elif kind == "serve":
		col = Color(0.72, 0.95, 1.0)
	elif kind == "perfect":
		col = Color(1.0, 0.78, 0.18)
	for f in hit_fx:
		if f.life <= 0.0:
			f.life = f.max * lerpf(0.8, 1.15, clampf(p, 0.0, 1.0))
			f.base = lerpf(0.55, 1.5, clampf(p, 0.0, 1.0))
			f.m.position = pos
			f.m.scale = Vector3.ONE * f.base
			f.m.visible = true
			f.mat.albedo_color = Color(col.r, col.g, col.b, 0.9)
			break
	var n: int = int(lerpf(4.0, 11.0, clampf(p, 0.0, 1.0)))
	for i in n:
		for s in spark_fx:
			if s.life <= 0.0:
				s.life = s.max * fx_rng.randf_range(0.55, 1.15)
				s.m.position = pos
				s.m.visible = true
				var dir: = Vector3(fx_rng.randf_range(-1.0, 1.0), fx_rng.randf_range(0.05, 1.0), fx_rng.randf_range(-1.0, 1.0)).normalized()
				s.v = dir * fx_rng.randf_range(1.6, 4.8) * lerpf(0.6, 1.3, clampf(p, 0.0, 1.0))
				s.mat.albedo_color = Color(col.r, col.g, col.b, 1.0)
				break

func _tick_hit_fx(dt: float) -> void :
	for f in hit_fx:
		if f.life > 0.0:
			f.life -= dt
			var k: float = clampf(f.life / f.max, 0.0, 1.0)
			f.mat.albedo_color.a = k * 0.9
			f.m.scale = Vector3.ONE * f.base * (1.0 + (1.0 - k) * 0.8)
			if f.life <= 0.0:
				f.m.visible = false
	for s in spark_fx:
		if s.life > 0.0:
			s.life -= dt
			s.v.y -= 9.0 * dt
			s.m.position += s.v * dt
			s.mat.albedo_color.a = clampf(s.life / s.max, 0.0, 1.0)
			if s.life <= 0.0:
				s.m.visible = false

func spawn_ring(pos: Vector3, spd: float) -> void :
	if sim.state == "point" or sim.state == "over":
		return
	var rp: = ring_params(spd)
	for r in ring_pool:
		if r.life <= 0.0:
			r.life = RING_LIFE
			r.max = RING_LIFE
			r.rad = rp.x
			r.a0 = rp.y
			r.m.position = pos
			r.m.visible = true
			r.m.scale = Vector3.ONE * 0.1
			return

func _tick_rings(dt: float) -> void :
	for ri in rigs.size():
		var rg = rigs[ri]
		if rg.hop_landed:
			rg.hop_landed = false
			spawn_dust(Vector3(rg.position.x, 0.0, rg.position.z), 4, dust_color(0.45), 1.8)
		if rg.whoosh_pending > 0.0:
			var wv: float = PlayerFig.whoosh_vol(rg.whoosh_pending)
			sfx.play("whoosh", wv * (1.0 if ri == 0 else 0.6), clampf(0.85 + rg.whoosh_pending * 0.008, 0.9, 1.2))
			rg.whoosh_pending = 0.0
	for r in ring_pool:
		if sim.state == "point" or sim.state == "over":
			r.life = 0.0
			r.m.visible = false
			continue
		if r.life > 0.0:
			r.life -= dt
			if r.life <= 0.0:
				r.m.visible = false
			else:
				var f: float = 1.0 - r.life / r.max
				var sc: float = minf((r.rad * 2.0) * (0.25 + 0.75 * sqrt(f)), 2.5)
				r.m.scale = Vector3(sc, sc, sc)
				var c: Color = Color(1.0, 0.97, 0.8, r.a0 * (1.0 - f))
				r.mat.albedo_color = c
var dust_trail: = 0.0
var net_shake: = 0.0
var net_node: MeshInstance3D = null
var _amb: AudioStreamPlayer = null
var slide_t: = [0.0, 0.0]
var skid_pool: = []
const DECAL_Y: = 0.062
var _swing_prev: = [0.0, 0.0]

var surface: = "clay"
var brake_cd: = [0.0, 0.0]
var step_t: = [0.0, 0.0]
var burst_prev: = [0.0, 0.0]
var rally_label: PanelContainer
var rally_prefix: Label
var rally_value: Label
var rally_best: = 0
var rally_shown: = 0
var rally_hold_t: = 0.0
var _last_rally_live: = 0
var serve_speed_hold: = 0.0
var _meter_hold: = 0.0
var rally_change_t: = 0.0
var mark_pool: = []
var ball_vis_scale: = 1.0

var _pb_active: = false
var _pb_pos: = Vector3.ZERO
var _pb_vel: = Vector3.ZERO
var _pb_fark: = 1.0
var banner_t: = 0.0
const SERVE_KMH_K: = 3.6
const HELD_BALL_K: = 0.3
const TOSS_BALL_K: = 0.55


const BOUNCE_RING_FAR_A: = 0.75


const PLAYER_SHADOW_K: = 0.9


const RING_LIFE: = 0.28


static func ball_shadow_alpha(y: float) -> float:
	return clampf(0.85 - y * 0.045, 0.3, 0.85)


static func far_ball_k(d: float) -> float:
	return clampf(1.0 + (d - 20.0) * 0.018, 1.0, 1.3)

static func held_ball_scale(held: bool, toss: bool, toss_t: float) -> float:
	if held:
		return HELD_BALL_K
	if toss:
		return lerpf(HELD_BALL_K, TOSS_BALL_K, clampf(toss_t / 0.35, 0.0, 1.0))
	return 1.0
const HIT_KMH_K: = 3.6
var banner_dur: = 0.0
var hint_t: = 9.0
var demo: = false

var touch_ui: = false
var touch_ctl: TouchControls = null
var is_career: = false
var paused_game: = false
var pause_layer: CanvasLayer
var pause_title: Label
var pause_help: Label
var pause_resume: Button
var pause_menu: Button
var pause_confirm := false
var over_sent: = false
var shake: = 0.0
var hitstop_t: = 0.0
# Desfase visual del hit-stop: aparca la bola en el contacto sin tocar la fisica
var _hs_off: = Vector3.ZERO
var ball_squash: = 0.0
var _point_winner: = -1
var _closeup_ok: = false
var _closeup_delay: = 0.0
var _was_closeup: = false
var _cam_near: = true
var _far_dressing: Array = []
var _fd_hidden: = false
var _sweep_t: = 0.0
var _tut_n: = 0
var _skip_hint_n: = 0
var _idle_ball_t: = 0.0
var _tut_seen: = false
var _prev_sim_state: = ""
var _serve_blank: = 0.0
var _srv_bounce: = Vector3.ZERO
var _srv_bounce_ok: = false
var _prev_state: = ""
var _last_sets: = [0, 0]
var _last_games: = [0, 0]
var _last_pts: = [0, 0]
var _last_sf: = 0
var point_hot: = 0
var perfect_t: = 0.0
var cam_look: = Vector3(0, 1.0, 11.885)
var _line_armed: = false
var _hint_hidden: = false
var _perf_t0: = 0
var _hitch_log_t: = 0.0

var rec: = []
var replaying: = false
var replay_pending: = false
var replay_i: = 0.0
var replay_test: = false
var replay_side: = 1.0
var replay_anchor: = Vector3.ZERO
const REC_MAX: = 2700

func setup(cfg: Dictionary) -> void :
	demo = cfg.get("demo", false)
	clay_tint = 0.0
	leg_dust = 0.0
	is_career = cfg.get("career", false)
	var ps = cfg.get("PS", {})
	if typeof(ps) != TYPE_DICTIONARY:
		ps = {}
	sim = TennisSim.new(demo, cfg.AIP, ps, cfg.get("cpu_name", "CPU"), cfg.get("sets_to_win", 1))
	sim.surface = get_meta("surface", "clay")
	process_mode = Node.PROCESS_MODE_PAUSABLE

func _ready() -> void :
	fx_rng.seed = 20261125
	if sim == null:
		sim = TennisSim.new(true)
		sim.surface = get_meta("surface", "clay")
	surface = get_meta("surface", "clay")
	var tod_v = get_meta("tod", -1)
	var quality: int = clampi(int(get_meta("quality", 2)), 0, 2)
	court = CourtBuilder.build(surface, (0 if get_meta("day", false) else 1) if tod_v == -1 else tod_v, quality)
	net_node = court.get_node_or_null("NetMesh")
	night_mode = ((0 if get_meta("day", false) else 1) if tod_v == -1 else tod_v) == 1
	fill_light = DirectionalLight3D.new()
	fill_light.shadow_enabled = false
	fill_light.light_energy = 0.0
	fill_light.light_color = Color("#fff0dc")
	add_child(fill_light)
	add_child(court)
	crowd = CrowdFX.new()
	crowd.night = night_mode
	add_child(crowd)
	crowd.build(crowd_density_for_quality(quality))
	# En Baja y Media, los cuerpos del público van a ~100 ms en vez de ~15 Hz.
	crowd.low_power = crowd_low_power_for_quality(quality)
	get_viewport().msaa_3d = msaa_for_quality(quality)
	# Zocalo del fondo y primeras filas de la grada lejana (z 29.35-30.6). En la mitad
	# lejana con camara de pista se ocultan: el plano cercano las rebanaba en arcos curvos
	# visibles y la camara no llega a verlas. Muro y tablones (z <= 29.37) quedan visibles.
	var stack: Array = [court, crowd]
	while stack.size() > 0:
		var nd: Node = stack.pop_back()
		for ch in nd.get_children():
			stack.append(ch)
		if nd is MeshInstance3D:
			var gz: float = nd.global_position.z
			if gz > 29.35 and gz < 30.6:
				_far_dressing.append(nd)
	sfx = SoundKit.new()
	add_child(sfx)
	_amb = AudioStreamPlayer.new()
	_amb.stream = sfx.streams["ambience"]
	_amb.volume_db = linear_to_db(0.08)
	add_child(_amb)
	_amb.play()


	var cpu_look_meta = get_meta("cpu_look", 2)
	var cpu_look_i: int = cpu_look_meta if typeof(cpu_look_meta) == TYPE_INT else 2
	var my_look_meta = get_meta("my_look", 0)
	var my_look_i: int = my_look_meta if typeof(my_look_meta) == TYPE_INT else 0
	rigs = [PlayerFig.new(my_look_i, my_look_i == 0), PlayerFig.new(cpu_look_i, false)]
	for r in rigs:
		add_child(r)
		_set_char_layers(r)
	_build_char_rim()
	_build_hit_fx()


	ball_mesh = MeshInstance3D.new()
	var bs: = SphereMesh.new()
	bs.radius = 0.17
	bs.height = 0.34
	var bm: = StandardMaterial3D.new()
	ball_mat = bm
	bm.albedo_color = Color("#e6ff4d")
	bm.emission_enabled = true
	bm.emission = Color("#d8f040")
	bm.emission_energy_multiplier = 1.0
	bs.material = bm
	ball_mesh.mesh = bs
	add_child(ball_mesh)


	ball_seam = MeshInstance3D.new()
	var ss: = SphereMesh.new()
	ss.radius = 0.172
	ss.height = 0.344
	var sm: = StandardMaterial3D.new()
	seam_mat = sm
	sm.albedo_texture = TexGen.ball_texture()
	sm.emission_enabled = true
	sm.emission = Color("#d8f040")
	sm.emission_energy_multiplier = 0.55
	ss.material = sm
	ball_seam.mesh = ss
	ball_mesh.add_child(ball_seam)
	var _bw: = court.get_node_or_null("BallWatcher")
	if _bw:
		_bw.ball = ball_mesh


	var sh_tex: = TexGen.shadow_texture()
	for i in 3:
		var sh_mat: = StandardMaterial3D.new()
		sh_mat.albedo_texture = sh_tex
		sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sh_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		sh_mat.albedo_color = Color(0, 0, 0, 0.34)
		var q: = MeshInstance3D.new()
		var qm: = QuadMesh.new()
		qm.size = Vector2(1.2, 1.2)
		qm.material = sh_mat
		q.mesh = qm
		q.rotation_degrees.x = -90
		q.position.y = 0.07
		add_child(q)
		if i < 2:
			q.scale = Vector3(PLAYER_SHADOW_K * 1.35, PLAYER_SHADOW_K * 0.85, 1.0)
			shadows.append(q)
		else:
			ball_shadow = q
			ball_shadow_mat = sh_mat
	for i in 2:
		for kind in ["head"]:
			var hmat: = StandardMaterial3D.new()
			hmat.albedo_texture = sh_tex
			hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			hmat.albedo_color = Color(0, 0, 0, 0.42)
			hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			hmat.cull_mode = BaseMaterial3D.CULL_DISABLED
			var hq: = MeshInstance3D.new()
			var hqm: = QuadMesh.new()
			hqm.size = Vector2(0.3, 0.3) if kind == "head" else Vector2(0.72, 0.34)
			hqm.material = hmat
			hq.mesh = hqm
			hq.rotation_degrees.x = -90
			hq.position.y = 0.075
			add_child(hq)
			if kind == "head":
				shadow_heads.append(hq)
			else:
				shadow_rackets.append(hq)
	StaticShadows.add_to(self, sh_tex, NZ)


	bounce_ring_mat = StandardMaterial3D.new()
	bounce_ring_mat.albedo_texture = TexGen.ring_texture()


	bounce_ring_mat.albedo_color = Color(0.45, 0.92, 1.0, 0.95) if surface == "clay" else Color(1.0, 0.95, 0.35, 0.85)
	bounce_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bounce_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bounce_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bounce_ring = MeshInstance3D.new()
	var rq: = QuadMesh.new()
	rq.size = Vector2(2.2, 2.2)
	rq.material = bounce_ring_mat
	bounce_ring.mesh = rq
	bounce_ring.rotation_degrees.x = -90
	bounce_ring.position.y = BOUNCE_RING_Y
	bounce_ring.visible = false
	add_child(bounce_ring)


	for i in 18:
		var t: = MeshInstance3D.new()
		var ts: = SphereMesh.new()
		ts.radius = 0.05
		ts.height = 0.10
		var tm: = StandardMaterial3D.new()
		tm.albedo_color = Color(0.88, 1.0, 0.35, 0.58)
		tm.emission_enabled = true
		tm.emission = Color(0.88, 1.0, 0.35)
		tm.emission_energy_multiplier = 1.1
		tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		ts.material = tm
		t.mesh = ts
		t.visible = false
		add_child(t)
		trail.append({"m": t, "mat": tm})



	for i in 14:
		var fm: = MeshInstance3D.new()
		var fq: = QuadMesh.new()
		fq.size = Vector2(0.4, 0.4)
		var fmat: = StandardMaterial3D.new()
		fmat.albedo_color = Color(1, 1, 1, 0.9)
		fmat.emission_enabled = true
		fmat.emission = Color(1, 1, 1)
		fmat.emission_energy_multiplier = 3.0
		fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		fmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		fq.material = fmat
		fm.mesh = fq
		fm.visible = false
		add_child(fm)

		var fpos: Vector3
		if i % 3 == 2:
			fpos = Vector3((13.0 if i % 2 == 0 else -13.0) + randf_range(-1.0, 1.0), randf_range(3.5, 8.0), randf_range(-10.0, 10.0))
		else:
			fpos = Vector3(randf_range(-12.0, 12.0), randf_range(3.5, 8.5), (14.5 if i % 2 == 0 else -14.5) + randf_range(-1.0, 1.0))
		flashes.append({"m": fm, "life": 0.0, "pos": fpos})

	var ring_tex: = _make_ring_tex()
	for i in 6:
		var ringm: = MeshInstance3D.new()
		var hitq: = QuadMesh.new()
		var ringmat: = StandardMaterial3D.new()
		ringmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ringmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ringmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		ringmat.albedo_texture = ring_tex
		ringmat.no_depth_test = true
		hitq.material = ringmat
		ringm.mesh = hitq
		ringm.visible = false
		add_child(ringm)
		ring_pool.append({"m": ringm, "mat": ringmat, "life": 0.0, "max": 0.2, "rad": 0.5, "a0": 0.5})


	for i in 40:
		var d: = MeshInstance3D.new()
		var ds: = SphereMesh.new()
		ds.radius = 0.05
		ds.height = 0.1
		var dm: = StandardMaterial3D.new()
		dm.albedo_color = Color(1, 1, 1, 0.5)
		dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ds.material = dm
		d.mesh = ds
		d.visible = false
		add_child(d)
		dust_pool.append({"m": d, "mat": dm, "life": 0.0, "max": 0.6, "v": Vector3.ZERO})


	for i in 24:
		var mk: = MeshInstance3D.new()
		var mc: = CylinderMesh.new()
		mc.top_radius = 0.14
		mc.bottom_radius = 0.14
		mc.height = 0.006
		var mm: = StandardMaterial3D.new()
		mm.albedo_color = Color(0.3, 0.2, 0.15, 0.0)
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mc.material = mm
		mk.mesh = mc
		mk.visible = false
		add_child(mk)
		mark_pool.append({"m": mk, "mat": mm, "life": 14.0, "max": 14.0})


	var skid_grad: = Gradient.new()
	skid_grad.set_color(0, Color(1, 1, 1, 0))
	skid_grad.add_point(0.2, Color(1, 1, 1, 1))
	skid_grad.add_point(0.8, Color(1, 1, 1, 1))
	skid_grad.set_color(1, Color(1, 1, 1, 0))
	var skid_tex: = GradientTexture2D.new()
	skid_tex.gradient = skid_grad
	skid_tex.width = 16
	skid_tex.height = 64
	skid_tex.fill = GradientTexture2D.FILL_LINEAR
	skid_tex.fill_from = Vector2(0.5, 0.0)
	skid_tex.fill_to = Vector2(0.5, 1.0)
	for i in 16:
		var sk: = MeshInstance3D.new()
		var sb: = BoxMesh.new()
		sb.size = Vector3(0.07, 0.005, 1.25)
		var skm: = StandardMaterial3D.new()
		skm.albedo_color = Color(0.45, 0.24, 0.1, 0.0)
		skm.albedo_texture = skid_tex
		skm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sb.material = skm
		sk.mesh = sb
		sk.visible = false
		add_child(sk)
		skid_pool.append({"m": sk, "mat": skm, "life": 0.0, "max": 4.5})

	cam = Camera3D.new()
	var cp: Dictionary = camera_pose(cam_mode, sim.pl[0].near)
	cam.position = cp["pos"]
	cam.fov = cp["fov"]
	cam.near = 16.0 if cam_mode == 1 else 0.05
	add_child(cam)
	cam.look_at(Vector3(0, cp["look_y"], NZ))
	cam.make_current()

	hud = MatchHUD.new()
	hud.cam = cam
	add_child(hud)
	rally_label = hud.rs_panel
	rally_prefix = hud.rs_prefix
	rally_value = hud.rs_value
	hud.set_names(get_meta("my_name", "TÚ"), get_meta("cpu_label", "CPU"))
	hud.update_score(sim.M)
	touch_ui = false
	if not demo:
		touch_ui = get_meta("force_touch", false) or TouchControls.should_show()
		if touch_ui:
			hud.use_touch_layout()
			touch_ctl = TouchControls.new()
			add_child(touch_ctl)
	if not demo:
		if touch_ui:
			hud.set_hint("Joystick izquierdo mover · GOLPE / GLOBO / DEJADA a la derecha · II pausa")
		else:
			hud.set_hint("Stick/WASD mover · A/ESPACIO golpe (ajuste automatico de 1-2 pasos) · X/Z globo · B dejada · C/LB camara · START pausa")
	else:
		hud.set_hint("")

	pause_layer = CanvasLayer.new()
	pause_layer.layer = 30
	pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_layer.visible = false
	add_child(pause_layer)

	var dim: = ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.08, 0.72)
	dim.position = Vector2.ZERO
	dim.size = Vector2(1280, 720)
	pause_layer.add_child(dim)
	var pl: = Label.new()
	pause_title = pl
	pl.text = "PAUSA"
	pl.add_theme_font_size_override("font_size", 44)
	pl.add_theme_color_override("font_color", Color.WHITE)
	pl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	pl.add_theme_constant_override("outline_size", 10)
	pl.position = Vector2(0, 210)
	pl.size = Vector2(1280, 100)
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_layer.add_child(pl)
	var pl2: = Label.new()
	pause_help = pl2
	pl2.text = "Toca Continuar o Salir al menú" if touch_ui else "P / START continuar · ESC salir"
	pl2.add_theme_font_size_override("font_size", 22)
	pl2.add_theme_color_override("font_color", Color("#9fb3e8"))
	pl2.position = Vector2(0, 272)
	pl2.size = Vector2(1280, 40)
	pl2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_layer.add_child(pl2)

	pause_resume = Button.new()
	pause_resume.text = "Continuar"
	pause_resume.position = Vector2(400, 350)
	pause_resume.size = Vector2(480, 72)
	pause_resume.add_theme_font_size_override("font_size", 26)
	pause_resume.pressed.connect(_resume_pause)
	pause_layer.add_child(pause_resume)
	pause_menu = Button.new()
	pause_menu.text = "Salir al menú"
	pause_menu.position = Vector2(400, 442)
	pause_menu.size = Vector2(480, 72)
	pause_menu.add_theme_font_size_override("font_size", 26)
	pause_menu.pressed.connect(_request_menu)
	pause_layer.add_child(pause_menu)

	var pv: = Label.new()
	pv.text = GameMenus.VERSION
	pv.add_theme_font_size_override("font_size", 14)
	pv.add_theme_color_override("font_color", Color(0.62, 0.7, 0.92, 0.6))
	pv.position = Vector2(12, 10)
	pv.size = Vector2(240, 20)
	pv.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	pause_layer.add_child(pv)
	var guard: = PauseGuard.new()
	guard.mv = self
	guard.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(guard)
	call_deferred("_prewarm_effects")


# El velo de main espera a que esto termine (prewarm_done) antes de
# ocultarse, para que el primer punto no compile en caliente.
var prewarm_done: = false


func _prewarm_effects() -> void :
	# Calentamiento de los efectos del primer punto (estela, destellos,
	# polvo, anillos, marcas, anillo de bote): se muestran 2 fotogramas
	# DIBUJADOS dentro del encuadre, detrás del velo, para que sus
	# shaders se compilen antes del primer punto. Antes estaban en
	# (0,-30,0): 44,8° fuera del eje de la cámara (medio FOV 9,7°), fuera
	# del frustum, y se ocultaban tras un solo process_frame, antes de
	# dibujarse un solo fotograma: el prewarm no hacía nada y el primer
	# bote/golpe compilaba en caliente, de ahí el tirón.
	var spots: Array[Vector3] = [Vector3(0.0, 1.0, 11.7), Vector3(0.0, 1.0, 0.0), Vector3(3.0, 1.0, 5.0), Vector3(-3.0, 1.0, 5.0)]
	var si: = 0
	for t in trail:
		t.m.position = spots[si % spots.size()]
		t.m.scale = Vector3.ONE * 0.01
		t.m.visible = true
		si += 1
	for f in flashes:
		f.m.position = spots[si % spots.size()]
		f.m.scale = Vector3.ONE * 0.01
		f.m.visible = true
		si += 1
	for d in dust_pool:
		d.m.position = spots[si % spots.size()]
		d.m.scale = Vector3.ONE * 0.01
		d.m.visible = true
		si += 1
	for r in ring_pool:
		r.m.position = spots[si % spots.size()]
		r.m.scale = Vector3.ONE * 0.01
		r.m.visible = true
		si += 1
	for mk in mark_pool:
		mk.m.position = spots[si % spots.size()]
		mk.m.visible = true
		si += 1
	bounce_ring.position = spots[0]
	bounce_ring.visible = true
	crowd.start_flashes(0.01)
	_prewarm_sounds()
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
	else:
		await get_tree().process_frame
	for t in trail:
		t.m.visible = false
	for f in flashes:
		f.m.visible = false
	for d in dust_pool:
		d.m.visible = false
	for r in ring_pool:
		r.m.visible = false
	for mk in mark_pool:
		mk.m.visible = false
	bounce_ring.visible = false
	bounce_ring.position.y = BOUNCE_RING_Y
	if crowd.flash_mm != null:
		crowd.flash_mm.visible = false
	if hud.point_card != null:
		hud.point_card.visible = false
	prewarm_done = true


func _prewarm_sounds() -> void :
	# La primera reproducción de cada sonido crea su AudioStreamPlayer y
	# arranca el stream (5 jugadores nuevos medidos en el primer punto).
	# Se reproducen una vez a volumen 0 detrás del velo, para que el
	# driver de audio ya haya arrancado antes del primer punto.
	var names: Array[String] = ["serve", sfx.surf_name("bounce", surface), "hit", "hit_big", "grunt", "murmur", "step", "fault", "judge", "crowd_ooh", "ovation"]
	for n in names:
		if sfx.streams.has(n):
			sfx.play(n, 0.0)


func dust_color(a: float) -> Color:
	if surface != "clay":
		a *= 0.45
	if surface == "clay":

		return Color(0.78, 0.45, 0.2, a)
	if surface == "grass":
		return Color(0.5, 0.62, 0.38, a)
	return Color(0.62, 0.63, 0.66, a)

func mark_color() -> Color:
	if surface == "clay":
		return Color(0.38, 0.2, 0.12)
	if surface == "grass":
		return Color(0.12, 0.22, 0.1)
	return Color(0.1, 0.12, 0.16)

func spawn_mark(pos: Vector3) -> void :
	var ma: float = mark_alpha(surface)
	if ma <= 0.0:
		return
	for mk in mark_pool:
		if mk.life <= 0.0:
			mk.life = 14.0
			mk.max = 14.0
			mk.m.visible = true
			mk.m.position = Vector3(pos.x, DECAL_Y, pos.z)
			mk.mat.albedo_color = mark_color()
			mk.mat.albedo_color.a = ma
			return



static func spin_dust_bias(spin: float, vz: float) -> Vector3:
	if spin <= -0.5:
		return Vector3(0.0, -0.6, signf(vz) * 3.2)
	if spin >= 0.7:
		return Vector3(0.0, 2.0, 0.0)
	return Vector3.ZERO

static func spin_dust_count(spin: float) -> int:
	if spin <= -0.5 or spin >= 0.7:
		return 4
	return 0

func spawn_dust_dir(pos: Vector3, n: int, col: Color, sc: float, bias: Vector3) -> void :
	var c: = 0
	for d in dust_pool:
		if d.life <= 0.0:
			d.life = randf_range(0.3, 0.6)
			d.max = 0.6
			d.m.visible = true
			d.m.scale = Vector3.ONE * sc
			d.m.position = pos + Vector3(randf_range(-0.15, 0.15), 0.05, randf_range(-0.15, 0.15))
			d.v = Vector3(randf_range(-1.5, 1.5), randf_range(0.5, 2.2), randf_range(-1.5, 1.5)) + bias
			d.mat.albedo_color = col
			c += 1
			if c >= n:
				break

func spawn_dust(pos: Vector3, n: int, col: Color, sc: float = 1.0) -> void :
	var c: = 0
	for d in dust_pool:
		if d.life <= 0.0:
			d.life = randf_range(0.3, 0.6)
			d.max = 0.6
			d.m.visible = true
			d.m.scale = Vector3.ONE * sc
			d.m.position = pos + Vector3(randf_range(-0.15, 0.15), 0.05, randf_range(-0.15, 0.15))
			d.v = Vector3(randf_range(-1.5, 1.5), randf_range(0.5, 2.2), randf_range(-1.5, 1.5))
			d.mat.albedo_color = col
			c += 1
			if c >= n:
				break

func _unhandled_input(event: InputEvent) -> void :
	if event.is_action_pressed("camera") and not demo:
		# Tres estados: VT (fija, por defecto) -> cinematográfica alta ->
		# cinematográfica baja -> VT. El modo VT siempre va con cam_mode 1.
		if vt_cam:
			vt_cam = false
		elif cam_mode == 1:
			cam_mode = 0
		else:
			cam_mode = 1
			vt_cam = true
		# Corte directo al nuevo modo: el vuelo interpolado cruzaba la grada.
		var ncc: Dictionary = camera_pose(cam_mode, sim.pl[0].near)
		cam.position = ncc["pos"]
		cam.fov = ncc["fov"]
		cam_look = Vector3(0.0 if _vt_active() else sim.ball.x * (0.025 if cam_mode == 1 else 0.2), ncc["look_y"], NZ)
		return
	if replaying:
		if (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventJoypadButton and event.pressed):
			_end_replay()
		return


func _on_pause_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not demo:
		if paused_game:
			_resume_pause()
		else:
			_open_pause()
	elif event.is_action_pressed("quit") and paused_game:
		_request_menu()

func _open_pause() -> void:
	if replaying:
		_end_replay()
	paused_game = true
	get_tree().paused = true
	# La pausa congela la física: sin limpiar, un tap bufferizado justo antes
	# de pausar se ejecutaría nada más reanudar (golpe fantasma).
	sim.pl[0].buffered_hit_t = 0.0
	sim.pl[0].buffered_lob_t = 0.0
	sim.pl[0].buffered_drop_t = 0.0
	pause_confirm = false
	pause_title.text = "PAUSA"
	pause_help.text = "Toca Continuar o Salir al menú" if touch_ui else "P / START continuar · ESC salir"
	pause_resume.text = "Continuar"
	pause_menu.text = "Salir al menú"
	pause_layer.visible = true
	pause_resume.grab_focus()
	if is_instance_valid(touch_ctl):
		touch_ctl._release_all()
		touch_ctl.visible = false
		touch_ctl.set_process_input(false)
	hud.hide_banner()
	banner_t = 0.0
	hud.hide_popups()
	_hint_hidden = hud.hint.visible
	hud.hint.visible = false
	if hud.hint_panel != null:
		hud.hint_panel.visible = false
	hud.serve_meter_hide()

func _resume_pause() -> void:
	paused_game = false
	get_tree().paused = false
	pause_layer.visible = false
	if is_instance_valid(touch_ctl):
		touch_ctl._release_all()
		touch_ctl.visible = true
		touch_ctl.set_process_input(true)
	if _hint_hidden:
		hud.hint.visible = true
		if hud.hint_panel != null:
			hud.hint_panel.visible = true
		_hint_hidden = false

func _request_menu() -> void:
	if not pause_confirm:
		pause_confirm = true
		pause_title.text = "¿SALIR DEL PARTIDO?"
		pause_help.text = "Este partido no se guardará"
		pause_resume.text = "Seguir jugando"
		pause_menu.text = "Sí, salir al menú"
		pause_resume.grab_focus()
		return
	get_tree().paused = false
	paused_game = false
	if is_instance_valid(_amb):
		_amb.stop()
	quit_to_menu.emit()

# Zona verde (MAX) del medidor de potencia: solo se saca dentro de ella.
const SERVE_PERFECT_Q: float = 0.88

# Read-only mirror of TennisSim.human_control. The regression compares
# this cue with actual human serve input to catch any future drift.
# Fuera de la zona verde pulsar es falta, así que el único contacto
# válido es q >= SERVE_PERFECT_Q (ball_y se conserva en la firma).
static func serve_contact_cue(q: float, _ball_y: float) -> bool:
	return q >= SERVE_PERFECT_Q

static func movement_input(v: Vector2) -> Vector2:
	return v.limit_length(1.0)

func _physics_process(dt: float) -> void :
	if paused_game:
		return
	if replaying:
		_replay_tick(dt)
		return
	_perf_t0 = Time.get_ticks_usec()
	if not demo:
		var movement := movement_input(Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_down", "move_up")))
		if not sim.pl[0].near:
			movement = - movement
		sim.inp.x = movement.x
		sim.inp.y = movement.y
		if Input.is_action_just_pressed("drop"):
			sim.inp.drop = true
		elif Input.is_action_just_pressed("hit"):
			sim.inp.hit = true
		elif Input.is_action_just_pressed("lob"):
			sim.inp.lob = true

		if Input.is_action_just_released("hit"):
			sim.inp.hit_rel = true
	perfect_t = maxf(0.0, perfect_t - dt)
	if hitstop_t > 0.0:
		hitstop_t -= dt
	else:
		sim.update(dt)
		if _hs_off != Vector3.ZERO:
			_hs_off *= exp(-dt / 0.07)
			if _hs_off.length() < 0.008:
				_hs_off = Vector3.ZERO
	_brake_cool = maxf(0.0, _brake_cool - dt)
	var p0 = sim.pl[0]
	if _prev_p0_spd > 4.2 and p0.speed < 1.6 and _brake_cool <= 0.0 and sim.state in ["play", "serve"]:
		_brake_cool = 0.55
		spawn_dust(Vector3(p0.x, 0.06, p0.z), 4, dust_color(0.7), 1.3)
		var sk: String = sfx.surf_name("skid", surface)
		sfx.play(sk, 0.55)
	_prev_p0_spd = p0.speed
	serve_speed_hold = maxf(0.0, serve_speed_hold - dt)
	drain_events()
	_check_score_fallback()
	var exc: float = clampf(sim.rally_hits / 10.0, 0.0, 1.0) if sim.state not in ["point", "over"] else 0.0
	_update_rally_label(dt)
	crowd.ball_pos = ball_mesh.position
	crowd.cam_z = cam.position.z
	crowd.update(dt, exc)

	flash_t -= dt
	_fatigue = maxf(0.0, _fatigue - dt * 0.35)
	hud.set_score_glow(_hot_level())
	var hl_flash: int = _hot_level()
	if hl_flash >= 1 and flash_t <= 0.0 and flashes.size() > 0:
		flash_t = flash_gap(hl_flash)
		var fk = flashes[randi() % flashes.size()]
		fk.life = 0.09
		fk.m.position = fk.pos + Vector3(randf_range(-1.5, 1.5), randf_range(-0.8, 0.8), 0.0)
	for fk in flashes:
		if fk.life > 0.0:
			fk.life -= dt
			fk.m.visible = fk.life > 0.0
		elif fk.m.visible:
			fk.m.visible = false

	if _amb != null:
		var tgt: float = ambience_vol(exc, sim.state == "serve", sfx.muted)
		var cur: float = db_to_linear(_amb.volume_db)
		_amb.volume_db = linear_to_db(lerpf(cur, tgt, minf(1.0, dt * 3.0)))


	for i in 2:
		rigs[i].point_finished_visual=sim.state in ["point","over"]
		rigs[i].look_on = (sim.state == "play")
		var _tdiv: float = 0.42
		if sim.demo or i==1:
			_tdiv=maxf(0.10,sim.cpu_serve_at-sim.time+sim.ball.toss_t) if sim.cpu_serve_at>0.0 else 0.76
		rigs[i].serve_toss = clampf(sim.ball.toss_t / _tdiv, 0.0, 1.0) if (sim.state == "serve" and sim.M.server == i and sim.serve_stage == "toss") else -1.0
		rigs[i].serve_contact_preview=Vector3(sim.ball.x,sim.ball.y,sim.ball.z)
		if sim.state=="serve" and sim.M.server==i and sim.serve_stage=="toss" and sim.cpu_serve_at>sim.time:
			var remain:float=sim.cpu_serve_at-sim.time
			rigs[i].serve_contact_preview.y+=sim.ball.vy*remain-4.9*remain*remain
		rigs[i].look_target = Vector3(sim.ball.x, sim.ball.y, sim.ball.z)
		# La peticion de golpe no es el reloj visual: su temporizador expira
		# antes de que llegue la pelota. Anticipar desde su velocidad real.
		rigs[i].approach_active = sim.state == "play" and sim.ball.in_play and sim.ball.last != i and sim.ball.vz*(1.0 if sim.pl[i].near else -1.0)<0.0
		var approach_delta: Vector2 = Vector2(sim.pl[i].x-sim.ball.x,sim.pl[i].z-sim.ball.z)
		var closing: float = Vector2(sim.ball.vx-sim.pl[i].vx,sim.ball.vz-sim.pl[i].vz).dot(approach_delta.normalized())
		rigs[i].approach_time = maxf(0.0,(approach_delta.length()-1.2)/maxf(closing,5.0)) if rigs[i].approach_active else 9.0
		rigs[i].approach_velocity=Vector3(sim.ball.vx,sim.ball.vy,sim.ball.vz)
		rigs[i].approach_contact=Vector3(sim.ball.x,sim.ball.y,sim.ball.z)
		if rigs[i].approach_active:
			var predictive_velocity:Vector3=rigs[i].approach_velocity
			# Apuntar al contacto real: integra la bola prevista hasta que entra
			# en la misma ventana que usa ai_control para golpear. Con el
			# horizonte antiguo (tiempo de llegada a 1.2 m) la prevision se
			# colapsaba a la posicion actual justo antes del contacto y la
			# pose saltaba al fijarse el objetivo real (pop de ~0.37 m).
			var _pe = sim.pl[i]
			var _srv_ret2: bool = sim.serve_unreturned and sim.M.server != i
			var _pgx: float = (1.6 if _srv_ret2 else 1.35)
			var _pgz: float = (1.5 if _srv_ret2 else 1.25)
			if _pe.appr_t > 0.0 and sim.ball.bounces == 0: _pgx *= 1.45; _pgz *= 1.35
			if _pe.dive_t > 0.0: _pgx *= 1.8; _pgz *= 1.8
			var remaining:float=0.65
			var _eta: float = 0.65
			var _pbounces: int = sim.ball.bounces
			var _pac0:Vector3=rigs[i].approach_contact
			var _pymax0: float = 2.35 if absf(_pac0.z - sim.NZ) < 3.2 else 1.8
			if _pac0.y > 2.15 and not _srv_ret2: _pymax0 = 2.7
			if sim._physical_contact_ok(_pe,_pac0.x,_pac0.y,_pac0.z) and absf(_pac0.x-_pe.x)<_pgx and absf(_pac0.z-_pe.z)<_pgz and _pac0.y<_pymax0 and _pac0.y>0.15 and (sim.state != "serve" or _pbounces >= 1):
				remaining=0.0
				rigs[i].approach_has_contact = true
			while remaining>0.00001:
				# Mismo paso que el sim (dt del frame): las posiciones previstas
				# son las futuras reales y el primer punto en ventana ES el
				# contacto que fijara el sim, sin oscilacion por muestreo.
				var step:float=minf(1.0/60.0,remaining)
				predictive_velocity.y-=sim.g_eff(sim.ball.spin)*step
				# Misma fisica que el paso real de la bola (Magnus + arrastre +
				# curva): sin esto la prediccion erra ~0.37 m en golpes con
				# efecto y la pose de contacto salta al cambiar de objetivo.
				if sim.MAGNUS and sim.ball.spin>0.3 and sim.ball.in_play and not sim.ball.serving:
					var _phsp:float=Vector2(predictive_velocity.x,predictive_velocity.z).length()
					predictive_velocity.y+=minf(sim.MAG_LIFT*sim.ball.spin*_phsp,0.45*sim.G)*step
					predictive_velocity.x*=1.0-sim.MAG_DRAG*step
					predictive_velocity.z*=1.0-sim.MAG_DRAG*step
				if sim.ball.curve!=0.0 and sim.ball.bounces==0:predictive_velocity.x+=sim.ball.curve*step
				rigs[i].approach_contact+=predictive_velocity*step
				if rigs[i].approach_contact.y<=sim.BR and predictive_velocity.y<0.0:
					rigs[i].approach_contact.y=sim.BR
					var bounce:Array=sim._bounce_factors(sim.ball.spin)
					predictive_velocity.y*=-bounce[0];predictive_velocity.x*=bounce[1];predictive_velocity.z*=bounce[1]
					_pbounces+=1
				remaining-=step
				var _pac:Vector3=rigs[i].approach_contact
				var _pymax: float = 2.35 if absf(_pac.z - sim.NZ) < 3.2 else 1.8
				if _pac.y > 2.15 and not _srv_ret2: _pymax = 2.7
				# Misma puerta que ai_control: en saque el restador no puede
				# golpear hasta que bote; parar antes adelantaria el contacto.
				if sim._physical_contact_ok(_pe,_pac.x,_pac.y,_pac.z) and absf(_pac.x-_pe.x)<_pgx and absf(_pac.z-_pe.z)<_pgz and _pac.y<_pymax and _pac.y>0.15 and (sim.state != "serve" or _pbounces >= 1):
					_eta = 0.65-remaining
					rigs[i].approach_has_contact = true
					rigs[i].approach_bounces = _pbounces
					break
				if (_pac.z-_pe.z)*sim.ball.vz>0.0:
					_eta = 0.65-remaining
					break
			# El lado preparado mantiene la prevision clasica (horizonte de
			# llegada, sin parada en ventana): es la señal con la que el test
			# de preparation_side y el cambio de lado candidato fueron
			# ajustados; el contacto exacto nuevo solo alimenta pose/objetivo.
			var _sc: Vector3 = Vector3(sim.ball.x, sim.ball.y, sim.ball.z)
			var _pv: Vector3 = rigs[i].approach_velocity
			var _rem: float = minf(0.65, rigs[i].approach_time)
			while _rem > 0.00001:
				var _st: float = minf(0.01, _rem)
				_pv.y -= sim.g_eff(sim.ball.spin) * _st
				_sc += _pv * _st
				if _sc.y <= sim.BR and _pv.y < 0.0:
					_sc.y = sim.BR
					var _bf: Array = sim._bounce_factors(sim.ball.spin)
					_pv.y *= -_bf[0]; _pv.x *= _bf[1]; _pv.z *= _bf[1]
				_rem -= _st
			rigs[i].side_arrival_x = _sc.x
			rigs[i].side_arrival_y = _sc.y
			if not rigs[i].approach_active:
				rigs[i].approach_has_contact = false
			# Regla de do_hit evaluada EN el contacto previsto (botes incluidos):
			# un globo que botara no es volea aunque ahora vuele sin botar.
			var _bnc_contact: int = rigs[i].approach_bounces if rigs[i].approach_has_contact else sim.ball.bounces
			rigs[i].approach_overhead = rigs[i].approach_contact.y > 2.15 and not (_bnc_contact == 0 and absf(_pe.z - sim.NZ) < 6.2 and rigs[i].approach_contact.y > 0.8 and not sim.serve_unreturned)
		rigs[i].serve_ready = sim.state == "serve" and sim.M.server == i and sim.serve_stage == "ready"
		rigs[i].serve_ball_held = rigs[i].serve_ready and sim.ball.held and sim.rut_t >= 1.45
		rigs[i].serve_ball_blend = smoothstep(1.45, 1.65, sim.rut_t)
		rigs[i].serve_ball_source = Vector3(sim.ball.x, sim.ball.y, sim.ball.z)
		rigs[i].force_hide_racket(false)
		rigs[i].update_from_sim(sim.pl[i], dt)
		if _closeup_ok and sim.state in ["point", "over"]:
			# de cara a la camara del primer plano, no a la valla
			var _pside: float = 0.9 if sim.pl[i].x >= 0.0 else -0.9
			var _pfront: float = 1.0 if sim.pl[i].near else -1.0
			rigs[i].rotation.y = atan2(_pside, _pfront * 4.0)
		var _hide_ps: bool = _closeup_ok and sim.state in ["point", "over"]
		shadows[i].visible = not _hide_ps
		shadow_heads[i].visible = not _hide_ps
		shadows[i].position.x = sim.pl[i].x
		shadows[i].position.z = sim.pl[i].z
		var _hp: Vector3 = rigs[i].head_world()
		shadow_heads[i].position = Vector3(_hp.x, 0.075, _hp.z)
		var _shk: float = 1.0 if sim.state in ["point", "over"] else 1.25
		shadows[i].scale = Vector3(PLAYER_SHADOW_K * _shk, PLAYER_SHADOW_K * 0.82, 1.0)
		brake_cd[i] = maxf(0.0, brake_cd[i] - dt)
		var pv = sim.pl[i]
		if pv.speed > 3.0 and randf() < dt * (9.0 if surface == "clay" else 2.0):
			spawn_dust(Vector3(pv.x, 0, pv.z), 1, dust_color(0.25))


		if brake_cd[i] <= 0.0 and pv.speed > 4.0 and pv.vx * pv.tvx + pv.vz * pv.tvz < 0.0:
			spawn_dust(Vector3(pv.x, 0, pv.z), 8, dust_color(0.6), 4.0)
			sfx.play(sfx.surf_name("skid", surface), 0.8 if surface == "clay" else 0.5)
			brake_cd[i] = 0.45

		if pv.burst > 0.0 and burst_prev[i] <= 0.0:
			spawn_dust(Vector3(pv.x, 0, pv.z), 3, dust_color(0.35), 2.0)
		burst_prev[i] = pv.burst


		if pv.swing > 0.0 and _swing_prev[i] <= 0.0:
			var st_: float = slide_time(surface, pv.speed)
			if st_ > 0.0:
				slide_t[i] = st_
				sfx.play(sfx.surf_name("skid", surface), 0.75)
				spawn_skid(Vector3(pv.x, 0.0, pv.z), pv.vx, pv.vz)
		_swing_prev[i] = pv.swing
		if slide_t[i] > 0.0:
			slide_t[i] -= dt
			if randf() < dt * 30.0:
				spawn_dust(Vector3(pv.x, 0, pv.z), 2, dust_color(0.5), 2.5)



		step_t[i] = maxf(0.0, step_t[i] - dt)
		if sim.state in ["play", "serve"] and (rigs[i].eff_sp if i < rigs.size() else pv.speed) > 2.2 and pv.recov <= 0.0 and step_t[i] <= 0.0:
			sfx.play(sfx.surf_name("step", surface), 0.22 if i == 0 else 0.15)
			step_t[i] = step_interval(pv.speed)
		elif pv.speed <= 2.2:
			step_t[i] = 0.0

	if touch_ctl != null:
		touch_ctl.set_charge(sim.pl[0].charge if sim.pl[0].charging else 0.0)

	if (not demo or replay_test) and sim.state not in ["point","over"] and (sim.ball.in_play or sim.ball.toss):
		rec.append({"b":Vector3(sim.ball.x,sim.ball.y,sim.ball.z),"p0":_snap(sim.pl[0]),"p1":_snap(sim.pl[1]),"v0":rigs[0].capture_visual_pose(),"v1":rigs[1].capture_visual_pose()})
		if rec.size()>REC_MAX:rec.pop_front()

	if sim.state == "play" or sim.state == "serve":
		if _pb_active:
			_pb_active = false
	else:
		if not _pb_active and _prev_sim_state == "play" and not sim.ball.held:
			_pb_active = true
			_pb_pos = Vector3(sim.ball.x, sim.ball.y, sim.ball.z)
			_pb_vel = Vector3(sim.ball.vx, sim.ball.vy, sim.ball.vz)

			var _pb_sp: = _pb_vel.length()
			if _pb_sp > 11.0:
				_pb_vel *= 11.0 / _pb_sp
			_pb_fark = far_ball_k(cam.global_position.distance_to(ball_mesh.global_position))
		if _pb_active:
			_pb_vel.y -= 21.0 * dt
			_pb_pos += _pb_vel * dt
			if _pb_pos.y < 0.17:
				_pb_pos.y = 0.17
				if absf(_pb_vel.y) > 0.6:
					_pb_vel.y = - _pb_vel.y * 0.55
					_pb_vel.x *= 0.86
					_pb_vel.z *= 0.86
				else:
					_pb_vel.y = 0.0
					_pb_vel.x = move_toward(_pb_vel.x, 0.0, dt * 2.8)
					_pb_vel.z = move_toward(_pb_vel.z, 0.0, dt * 2.8)
			ball_mesh.position = _pb_pos
	if not _pb_active:
		ball_mesh.position = Vector3(sim.ball.x, sim.ball.y, sim.ball.z) + _hs_off
		# Entregar la bola de la mano al lanzamiento sin cambiar la trayectoria
		# fisica: el desfase visual desaparece durante los primeros 180 ms.
		if sim.state == "serve" and sim.ball.toss:
			ball_mesh.position += rigs[sim.M.server].serve_release_offset * (1.0 - smoothstep(0.0, 0.18, sim.ball.toss_t))


	if sim.state == "serve" and (_prev_sim_state == "point" or _prev_sim_state == "over"):
		_serve_blank = 0.12
	_prev_sim_state = sim.state
	_serve_blank = maxf(0.0, _serve_blank - dt)
	if sim.state == "play" or sim.state == "serve":
		_idle_ball_t = 0.0
	else:
		_idle_ball_t += dt
	var blank: bool = (_serve_blank > 0.0 or _idle_ball_t > 1.3 or (_closeup_ok and sim.state in ["point", "over"])) and not replaying
	ball_mesh.visible = not blank
	if sim.state in ["point", "over"]:
		ball_mesh.visible = false
	var in_hand: bool = sim.state == "serve" and sim.ball.held and sim.rut_t >= 1.45
	ball_mesh.visible = ball_mesh.visible and not in_hand
	ball_shadow.visible = not blank and not in_hand
	ball_seam.visible = not blank and not in_hand

	var bk: float = held_ball_scale(sim.ball.held, sim.ball.toss, sim.ball.toss_t)


	if sim.state == "serve" and not sim.ball.held:
		bk = minf(bk, 0.72)

	if bk < ball_vis_scale:
		ball_vis_scale = bk
	else:

		ball_vis_scale = lerpf(ball_vis_scale, bk, minf(1.0, dt * 4.5))
	var far_k: float = _pb_fark if _pb_active else far_ball_k(cam.global_position.distance_to(ball_mesh.global_position))
	var vis_k: float = ball_vis_scale * far_k
	if _pb_active:
		var bd: float = cam.global_position.distance_to(ball_mesh.global_position)
		vis_k *= clampf(bd / 24.0, 0.0, 1.0)
		if bd < 1.0:
			ball_mesh.visible = false
			ball_seam.visible = false
			ball_shadow.visible = false
	if ball_squash > 0.0:
		ball_squash = maxf(0.0, ball_squash - dt)
		var sqk: float = ball_squash / 0.09
		ball_mesh.scale = Vector3(1.0 + 0.28 * sqk, 1.0 - 0.28 * sqk, 1.0 + 0.28 * sqk) * vis_k
	elif ball_mesh.scale != Vector3.ONE * vis_k:
		ball_mesh.scale = Vector3.ONE * vis_k


	var hsp: = Vector2(sim.ball.vx, sim.ball.vz).length()
	if hsp > 2.0 and sim.ball.in_play:
		var w: float = spin_rate(sim.ball.spin, hsp)
		var axis: = spin_axis(sim.ball.vx, sim.ball.vz)
		ball_seam.rotate(axis, w * dt)
	var shadow_ball: Vector3 = (_pb_pos if _pb_active else Vector3(sim.ball.x, sim.ball.y, sim.ball.z)) + _hs_off
	ball_shadow.position.x = shadow_ball.x
	ball_shadow.position.z = shadow_ball.z
	var sh_scale: float = clampf(1.0 + shadow_ball.y * 0.09, 1.0, 1.8)
	ball_shadow.scale = Vector3(sh_scale * 0.28, 1, sh_scale * 0.28)
	ball_shadow_mat.albedo_color.a = ball_shadow_alpha(shadow_ball.y) * (0.4 if sim.ball.held else 1.0)
	_update_bounce_ring()

	if dust_trail > 0.0:
		dust_trail -= dt
		if sim.ball.y < 1.4 and randf() < dt * 26.0:
			spawn_dust(Vector3(sim.ball.x, 0.05, sim.ball.z), 1, dust_color(0.35), 1.2)

	if net_node != null:
		if net_shake > 0.0:
			net_shake -= dt
			net_node.position.z = sin(net_shake * 90.0) * 0.018 * (net_shake / 0.35)
		else:
			net_node.position.z = net_sway(Time.get_ticks_msec() / 1000.0, sim.state)
	var heat: float = sim.ball.hot
	var hb: float = hot_trail_boost(_hot_level())
	for i in trail.size():
		var t = trail[i]
		if i < sim.ball.trail.size() and not blank and not _pb_active:
			t.m.visible = true
			t.m.position = sim.ball.trail[i]
			var f: float = float(i) / trail.size()

			t.m.scale = Vector3.ONE * (0.45 + 0.55 * f) * (0.8 + 0.7 * heat)
			var pcol: Color = Color(1.0, 0.78, 0.18)
			var pk: float = clampf(perfect_t / 0.45, 0.0, 1.0)
			t.mat.albedo_color = Color(0.88, 1.0, 0.35).lerp(Color(1, 1, 1), heat).lerp(Color(1.0, 0.82, 0.25), hb * 0.55)
			t.mat.albedo_color = t.mat.albedo_color.lerp(pcol, pk * 0.85)
				# Estela visible siempre (v6): alfa base 0,28 en vez de 0,07,
			# para que la trayectoria se siga también en peloteos normales.
			t.mat.albedo_color.a = (0.28 + (0.26 + 0.42 * heat) * f) * (1.0 + 0.6 * hb) * (1.0 + pk * 0.8)
			t.mat.emission = t.mat.albedo_color
			t.mat.emission_energy_multiplier = 0.3 + 0.7 * heat + 0.5 * hb + pk * 1.2
			var tsc: float = (0.25 + 0.75 * f) * (1.0 + (0.35 * heat + 0.15 * hb) * f)
			t.m.scale = Vector3(tsc, tsc, tsc)
		else:
			t.m.visible = false
	_tick_rings(dt)
	_tick_hit_fx(dt)
	for d in dust_pool:
		if d.life > 0.0:
			d.life -= dt
			if d.life <= 0.0:
				d.m.visible = false
			else:
				d.v.y -= 14.0 * dt
				d.m.position += d.v * dt
				if d.m.position.y < 0.0:
					d.m.position.y = 0.0
					d.v.y *= -0.3
				d.mat.albedo_color.a = clampf(d.life / d.max, 0.0, 1.0) * 0.5
	for mk in mark_pool:
		if mk.life > 0.0:
			mk.life -= dt
			if mk.life <= 0.0:
				mk.m.visible = false
			else:
				mk.mat.albedo_color.a = clampf(mk.life / 2.0, 0.0, 1.0) * 0.4
	for sk in skid_pool:
		if sk.life > 0.0:
			sk.life -= dt
			if sk.life <= 0.0:
				sk.m.visible = false
			else:
				sk.mat.albedo_color.a = clampf(sk.life / sk.max, 0.0, 1.0) * 0.7

	_closeup_delay = maxf(0.0, _closeup_delay - dt)
	# En modo VT el primer plano solo sale al final de set/partido (o al
	# acabar el partido): en un punto de juego normal la cámara se queda
	# fija. En modo cinematográfico se conserva el criterio anterior
	# (JUEGO/SET/PARTIDO).
	var _cu_ok: bool = _vt_closeup_ok if _vt_active() else _closeup_ok
	var closeup: bool = (sim.state == "point" or sim.state == "over") and _point_winner >= 0 and _point_winner <= 1 and (_cu_ok or sim.state == "over") and _closeup_delay <= 0.0
	for ri in rigs.size():
		rigs[ri].closeup_hold = closeup and ri == _point_winner
	var goal_pos: Vector3
	var goal_fov: float
	var goal_look: Vector3
	if closeup:
		var wp = sim.pl[_point_winner]
		var other = sim.pl[1 - _point_winner]
		if _closeup_ok:
			var side: float = 0.9 if wp.x >= 0.0 else -0.9
			var front: float = 1.0 if wp.near else -1.0
			goal_pos = Vector3(clampf(wp.x + side, -5.0, 5.0), 2.3, wp.z + front * 4.0)
			goal_look = Vector3(wp.x, 1.05, wp.z)
			goal_fov = 44.0
			if Vector2(goal_pos.x - other.x, goal_pos.z - other.z).length() < 2.2:
				goal_pos.x = clampf(wp.x - side, -5.0, 5.0)
		else:
			var side_x: float = - signf(wp.x) * 3.0 if absf(wp.x) > 0.6 else 3.0
			var cam_z: float
			if wp.near:
				cam_z = wp.z - 5.2 if wp.z > NZ - 7.0 else wp.z + 5.2
			else:
				cam_z = wp.z + 5.2 if wp.z < NZ + 7.0 else wp.z - 5.2
			var base_x: float = clampf(wp.x + side_x, -5.0, 5.0)
			var alt_x: float = clampf(wp.x - side_x, -5.0, 5.0)
			var candidates: Array = [
				Vector3(base_x, 2.7, cam_z),
				Vector3(alt_x, 2.7, cam_z),
				Vector3(base_x, 3.5, cam_z + (2.2 if wp.near else -2.2)),
			]
			goal_pos = candidates[0]
			for c in candidates:
				if Vector2(c.x - other.x, c.z - other.z).length() > 2.6:
					goal_pos = c
					break
			goal_fov = 44.0
			goal_look = Vector3(wp.x, 1.05, wp.z)
	else:


		var cc: Dictionary = camera_pose(cam_mode, sim.pl[0].near)
		# En modo VT la cámara no panea: pose fija en el centro, con la
		# pista entera y los dos jugadores siempre en pantalla.
		var target_x: float = 0.0
		var look_x: float = 0.0
		if not _vt_active():
			target_x = clampf(sim.ball.x * 0.06 + sim.pl[0].x * 0.04, -0.6, 0.6) if cam_mode == 1 else clampf(sim.ball.x * 0.35 + sim.pl[0].x * 0.15, -2.6, 2.6)
			look_x = sim.ball.x * (0.025 if cam_mode == 1 else 0.2)
		goal_pos = Vector3(target_x, cc["pos"].y, cc["pos"].z)
		goal_fov = cc["fov"]
		goal_look = Vector3(look_x, cc["look_y"], NZ)



		var push: float = cam_push(_hot_level(), sim.state)
		if push > 0.0 and cam_mode != 1 and not _vt_active():
			goal_pos = goal_pos.lerp(Vector3(goal_pos.x, goal_pos.y - 0.18, NZ), 0.06 * push)
			goal_fov -= 2.5 * push
	# Al cambiar de lado, corte directo al nuevo extremo: el barrido interpolado
	# atravesaba la grada y dejaba segundos de pantalla vacia (video de Jose 25-nov).
	if _cam_near != sim.pl[0].near:
		_cam_near = sim.pl[0].near
		cam.position = goal_pos
		cam.fov = goal_fov
		cam_look = goal_look
	# Cut directly to the established celebration shot, never sweep through the court.
	if closeup and not _was_closeup:
		cam.position = goal_pos
		cam.fov = goal_fov
		cam_look = goal_look
		_sweep_t = 0.0
	elif not closeup and _was_closeup and _sweep_t <= 0.0:
		cam.position = goal_pos
		cam.fov = goal_fov
		cam_look = goal_look
	_was_closeup = closeup
	var cam_k: float = 3.2 if closeup else 2.2
	cam.position = cam.position.lerp(goal_pos, minf(1.0, dt * cam_k))
	cam.fov = lerpf(cam.fov, goal_fov, minf(1.0, dt * cam_k))
	cam_look = cam_look.lerp(goal_look, minf(1.0, dt * cam_k))
	if shake > 0.0 and not closeup:
		shake = maxf(0.0, shake - dt)

		cam.position.y = goal_pos.y + randf_range(-1.0, 1.0) * shake * 0.5
		cam.position.z = goal_pos.z + randf_range(-1.0, 1.0) * shake * 0.38
	elif shake > 0.0:
		shake = maxf(0.0, shake - dt)
	# Mitad lejana (modo pista): la posicion espejada queda empotrada en la grada del fondo
	# (z~32); el plano cercano recorta esa grada, su zocalo y el muro/tablones de ese fondo
	# (z 28.8-29.4, a 2.7-3.3m), que si no asoman como banda en el borde inferior.
	cam.near = 0.05 if closeup else (16.0 if cam_mode == 1 else (4.0 if not sim.pl[0].near else 0.05))
	var fd_hide: bool = cam_mode == 0 and not sim.pl[0].near and not closeup and not replaying
	if fd_hide != _fd_hidden:
		_fd_hidden = fd_hide
		for m in _far_dressing:
			m.visible = not fd_hide
	cam.look_at(cam_look)
	if fill_light != null:
		# Relleno cálido pegado a la cámara: de noche solo en primer plano,
		# de día también en primer plano (a 0.35) y en repetición (a 0.4),
		# para que la cara y la grada no queden en silueta.
		var fgoal: float = 0.0
		if closeup:
			fgoal = 0.95 if night_mode else 0.35
		elif replaying:
			fgoal = 0.4
		fill_light.light_energy = lerpf(fill_light.light_energy, fgoal, minf(1.0, dt * 4.0))
		fill_light.visible = fill_light.light_energy > 0.01
		fill_light.global_transform = Transform3D(cam.global_transform.basis, cam.global_position)


	if not demo and sim.state == "serve" and _prev_state != "serve":
		var hl: int = _hot_level()
		point_hot = hl
		if hl >= 3:
			hud.popup_big("¡BOLA DE PARTIDO!", Color("#ffd23f"))
		elif hl == 2:
			hud.popup_big("¡BOLA DE SET!", Color("#ffd23f"))
	if demo and sim.state == "serve" and _prev_state != "serve":
		point_hot = _hot_level()
	_prev_state = sim.state

	if banner_t > 0.0:
		banner_t -= dt
		if banner_t <= 0.0:
			hud.hide_banner()
			if replay_pending:
				replay_pending = false
				_start_replay()
	if hint_t > 0.0 and not demo:
		hint_t -= dt
		if hint_t <= 0.0:
			hud.set_hint("")
	elif not demo and sim.state == "point" and not sim.match_over and sim.state_t > 0.35 and _skip_hint_n < 3:
		_skip_hint_n += 1
		hud.set_hint("GOLPE: siguiente punto" if touch_ui else "ESPACIO / A: saltar espera")
	elif not demo and _tut_n < 2 and sim.state == "serve" and sim.M.server == 0 and sim.serve_stage != "hit":
		_tut_seen = true
		if touch_ui:
			hud.set_hint("SAQUE: toca GOLPE para lanzar" if sim.serve_stage == "ready" else "SAQUE: toca GOLPE en MAX (verde); fuera es falta")
		else:
			hud.set_hint("SAQUE: pulsa A/ESPACIO para lanzar" if sim.serve_stage == "ready" else "SAQUE: pulsa A/ESPACIO en MAX (verde); fuera es falta")
	elif not demo and hint_t <= 0.0:
		if _tut_seen and sim.state != "serve":
			_tut_seen = false
			_tut_n += 1

		if hud.hint.text.ends_with("siguiente punto") or hud.hint.text.begins_with("SAQUE:") or hud.hint.text.begins_with("Otro toque") or hud.hint.text.begins_with("A / ESPACIO") or hud.hint.text.begins_with("ESPACIO") or hud.hint.text.begins_with("GOLPE"):
			hud.set_hint("")


	if not demo and sim.state == "serve" and sim.M.server == 0 and sim.serve_stage in ["ready", "toss"]:


		var sq: float = 1.0 - clampf(absf(sim.ball.toss_t - 0.5) / 0.45, 0.0, 1.0)
		hud.serve_meter.position = Vector2(1236, 230)
		hud.serve_meter.scale = Vector2.ONE
		var tossing: bool = sim.serve_stage == "toss"
		hud.serve_meter_update(sq if tossing else 0.0, tossing and serve_contact_cue(sq, sim.ball.y), tossing)
	else:
		# La barra vertical es solo del saque. Durante el peloteo estorba y
		# tapa la lectura de la bola.
		hud.serve_meter_hide()
	_hitch_log_t = maxf(0.0, _hitch_log_t - dt)
	var _el: float = (Time.get_ticks_usec() - _perf_t0) / 1000.0
	var _fps: int = Engine.get_frames_per_second()
	if (_el > 120.0 or (_fps > 0 and _fps < 5)) and _hitch_log_t <= 0.0:
		_hitch_log_t = 3.0
		print("HITCH physics ms=", snappedf(_el, 0.1), " fps=", _fps, " state=", sim.state, " rally=", sim.rally_hits, " ball_in_play=", sim.ball.in_play)

func _snap(pl) -> Dictionary:
	return {"x": pl.x, "z": pl.z, "near": pl.near, "speed": pl.speed, "run": pl.run, "kind": pl.kind, "swing": pl.swing, "want_t": pl.want_t, 
		"want": pl.want, "vx": pl.vx, "vz": pl.vz, "prep_t": 0.0, "wait_serve": false, 
		"intent_side": pl.intent_side, 
		"dive_t": pl.dive_t, "getup_t": pl.getup_t, "stumble_t": pl.stumble_t, "stumble_dir": pl.stumble_dir, "hit_side": pl.hit_side, "ball_y": sim.ball.y, "recov": pl.recov, "recov_lean": pl.recov_lean, 
		"fatigue": _fatigue}

func _update_bounce_ring() -> void :
	if sim.state != "play":
		bounce_ring.visible = false
		return
	var pb: Dictionary = sim.predict_bounce(true)
	if not pb.ok:
		bounce_ring.visible = false
		return
	bounce_ring.visible = true
	bounce_ring.position.x = pb.x
	bounce_ring.position.z = pb.z
	var k: float = clampf(pb.t / 1.1, 0.0, 1.0)
	var sc: float = clampf(lerpf(0.35, 1.0, k), 0.1, 1.25)
	bounce_ring.scale = Vector3(sc, 1, sc)
	if surface == "clay":

		bounce_ring_mat.albedo_color = Color(1.0, 1.0, 1.0, lerpf(1.0, 0.85, k))
	else:
		bounce_ring_mat.albedo_color.a = lerpf(0.95, BOUNCE_RING_FAR_A, k)

func _start_replay() -> void :
	if rec.size() < 10:
		rec.clear()
		return
	replaying = true
	replay_i = 0.0
	bounce_ring.visible = false
	hud.show_replay()
	for t in trail:
		t.m.visible = false



	# Diagonal tipo VT: detras del ganador del punto (evento "point" -> _point_winner,
	# fiable tambien en errores y dobles faltas), en el lado contrario a la silla
	# del arbitro (x=-7), por delante de las gradas de fondo (z -10 / 29.4).
	var w: int = _point_winner
	if w < 0 or w > 1:
		w = 0
	var behind: = -1.0 if sim.pl[w].near else 1.0
	replay_side = behind
	replay_anchor = Vector3(4.2, 5.0, -5.0 if behind < 0.0 else L + 4.7)
	# Asentamiento solo lateral/vertical: un desplazamiento en z hacia el fondo
	# meteria el inicio del trayecto dentro de la grada (filas z 29.4+).
	cam.position = replay_anchor + Vector3(1.4, 1.3, 0.0)
	cam.fov = 38.0
	cam.near = 0.05
	cam.look_at(Vector3(rec[0].b.x * 0.6, 0.8, rec[0].b.z))

func _replay_tick(dt: float) -> void :
	replay_i += dt * 36.0
	var idx: = int(replay_i)
	if idx >= rec.size():
		_end_replay()
		return
	var f: Dictionary = rec[idx]


	cam.position = cam.position.lerp(replay_anchor, minf(1.0, dt * 2.6))
	cam.look_at(Vector3(f.b.x * 0.6, 0.8, f.b.z))
	if f.has("v0"):
		rigs[0].restore_visual_pose(f.v0)
		rigs[1].restore_visual_pose(f.v1)
	else:
		rigs[0].update_from_sim(f.p0, dt)
		rigs[1].update_from_sim(f.p1, dt)
	ball_mesh.position = f.b
	ball_shadow.position.x = f.b.x
	ball_shadow.position.z = f.b.z
	var sh_scale: float = clampf(1.0 + f.b.y * 0.12, 1.0, 2.2)
	ball_shadow.scale = Vector3(sh_scale * 0.4, 1, sh_scale * 0.4)
	ball_shadow_mat.albedo_color.a = clampf(0.5 - f.b.y * 0.05, 0.08, 0.5)
	shadows[0].position.x = f.p0.x
	shadows[0].position.z = f.p0.z
	shadows[1].position.x = f.p1.x
	shadows[1].position.z = f.p1.z
	crowd.ball_pos = Vector3(f.b.x, f.b.y, f.b.z)
	crowd.cam_z = cam.position.z
	crowd.update(dt, 0.4)

func _end_replay() -> void :
	replaying = false
	rec.clear()
	hud.hide_replay()
	var cc: Dictionary = camera_pose(cam_mode, sim.pl[0].near)
	cam.position = cc["pos"]
	cam.fov = cc["fov"]
	cam.near = 16.0 if cam_mode == 1 else 0.05
	cam.look_at(Vector3(0, cc["look_y"], NZ))

func _pts_line() -> String:

	var M = sim.M
	if "tb" in M and M.tb:
		return str(M.tb_pts[0]) + " - " + str(M.tb_pts[1])
	var PT: = ["0", "15", "30", "40"]
	return PT[mini(3, M.pts[0])] + " - " + PT[mini(3, M.pts[1])]






static func dust_trail_time(surf: String, bv: float) -> float:
	if surf == "clay" and bv >= 0.5:
		return 0.35
	if surf == "hard" and bv >= 0.85:
		return 0.12
	return 0.0

static func cam_push(hot: int, state: String) -> float:
	return 1.0 if hot >= 1 and state == "serve" else 0.0

func _hot_level() -> int:

	var M = sim.M
	if M.tb:
		var hi: = maxi(M.tb_pts[0], M.tb_pts[1])
		var dif: = absi(M.tb_pts[0] - M.tb_pts[1])
		if hi >= 5 and dif <= 1:
			return 1
		return 0
	if M.pts[0] == 3 and M.pts[1] == 3:
		return 1
	for i in 2:
		if M.pts[i] == 3 and M.games[i] == 3:
			return 3 if M.sets[i] >= M.sets_to_win - 1 else 2
	return 0

var _serve_armed: = false
var _murmur_step: = 0










const BALL_YEL: = Color("#e6ff4d")
const BALL_CLAY: = Color("#c9a25e")







static func sweat_next(s: float, rally_hits: int) -> float:
	return clampf(s + float(rally_hits) * 0.005, 0.0, 1.0)

static func leg_dust_shake(d: float) -> float:
	return maxf(0.0, d - 0.3)

static func leg_dust_next(d: float, surf: String) -> float:
	return minf(1.0, d + 0.025) if surf == "clay" else d

static func balls_change(games_total: int) -> bool:
	return games_total > 0 and games_total % 7 == 0

static func clay_tint_next(t: float, surf: String) -> float:
	return minf(1.0, t + 0.05) if surf == "clay" else t

static func clay_ball_color(t: float) -> Color:
	return BALL_YEL.lerp(BALL_CLAY, clampf(t, 0.0, 1.0) * 0.55)

static func grunt_serve_vol(q: float) -> float:
	return clampf(0.2 + q * 0.45, 0.0, 0.65) if q >= 0.55 else 0.0

static func grunt_hit_vol(charge: float, kind: String) -> float:
	if kind == "smash":
		return 0.6
	return clampf(0.15 + (charge - 1.3) * 1.2, 0.0, 0.6) if charge >= 1.3 else 0.0


static func winner_celebration_plan(txt: String, hot: int, games: int = 0) -> Array:

	if txt == "PARTIDO":

		return ["Wave", 3.0]  # el saludo a la grada se reserva para ganar el partido
	if txt == "SET":

		return ["Punch_Left", 2.0]
	if txt == "JUEGO":
		return ["Punch_Left", 1.5]
	if txt == "PUNTO" and hot >= 2:
		return ["Punch_Left", 1.2]
	return []

static func crowd_point_plan(txt: String, rally_hits: int) -> Array:
	var out: = []


	if txt == "PUNTO" and rally_hits >= 10:
		out.append(["ovation", clampf(0.50 + rally_hits * 0.008, 0.50, 0.68)])
		if rally_hits >= 16:
			out.append(["applause", 0.55])
	if txt == "PUNTO" and rally_hits >= 3 and rally_hits < 10:

		out.append(["applause", clampf(0.20 + rally_hits * 0.025, 0.20, 0.45)])
	elif txt == "JUEGO":
		out.append(["ovation", 0.58])
	elif txt == "SET":
		out.append(["ovation", 0.68])
	elif txt == "PARTIDO":
		out.append(["ovation", 0.68])
		out.append(["force_ovation", 1.0])
	return out



static func slide_time(surf: String, speed: float) -> float:
	return 0.45 if surf == "clay" and speed > 5.0 else 0.0


func _check_score_fallback() -> void :
	var M = sim.M
	var changed: bool = M.sets != _last_sets or M.games != _last_games or M.pts != _last_pts
	if changed and banner_t <= 0.0 and sim.last_winner >= 0:
		var pn: String = hud.name_labels[sim.last_winner].get_meta("base")
		var title: String = "PUNTO"
		if M.sets != _last_sets:
			title = "SET"
		elif M.games != _last_games:
			title = "JUEGO"
		var col: Color = Color("#ffd23f") if title == "SET" else (Color("#7dffa8") if sim.last_winner == 0 else Color("#ff9c9c"))
		hud.show_banner(title + "  " + pn, _pts_line(), col, title != "PUNTO")
		banner_t = 1.8 if title != "PUNTO" else 1.4
		if title == "JUEGO":
			rigs[sim.last_winner].celebrate("Punch_Left", 1.3)
	_last_sets = M.sets.duplicate()
	_last_games = M.games.duplicate()
	_last_pts = M.pts.duplicate()
	if sim.serve_fault == 1 and _last_sf != 1 and banner_t <= 0.0:
		hud.show_banner("FALTA", "Primer saque", Color("#ffd23f"))
		banner_t = 1.2
	_last_sf = sim.serve_fault

static func rally_display_count(s: TennisSim) -> int:
	# Accepted serves/hits each advance hit_id once. Keep legacy rally_hits
	# untouched: it still drives AI, reactions and match statistics.
	return maxi(0, s.ball.hit_id - s.rally_start_hit + 1) if s.rally_hits > 0 else 0

func _update_rally_label(dt: float) -> void :
	var live: int = rally_display_count(sim) if (sim.state == "play" and serve_speed_hold <= 0.0) else 0
	_last_rally_live = live
	if live >= 2:
		rally_shown = live
		rally_hold_t = 0.0
		hud.set_rally_line(true, "RALLY:", "%02d" % live)
		rally_label.modulate.a = 1.0
	elif rally_change_t > 0.0:
		rally_change_t = maxf(0.0, rally_change_t - dt)
		hud.set_rally_line(true, "MEJOR RALLY:", "%02d" % rally_best)
		rally_label.modulate.a = minf(1.0, rally_change_t * 1.7)
	else:
		rally_shown = 0
		rally_hold_t = 0.0
		hud.set_rally_line(false, "", "")

static func rally_count_txt(rally_hits: int) -> String:
	if rally_hits >= 10:
		return "RALLY " + str(rally_hits)
	return ""



static func skid_alpha(surf: String) -> float:
	return 0.42 if surf == "clay" else 0.0

func skid_color() -> Color:
	return Color(0.45, 0.24, 0.1) if surface == "clay" else mark_color()

static func skid_angle(vx: float, vz: float) -> float:
	return atan2(vx, vz)

func spawn_skid(pos: Vector3, vx: float, vz: float) -> void :
	var sa: float = skid_alpha(surface)
	if sa <= 0.0:
		return
	var ang: float = skid_angle(vx, vz)
	var lat: = Vector3(cos(ang), 0.0, - sin(ang))
	var n: = 0
	for sk in skid_pool:
		if sk.life <= 0.0:
			sk.life = 4.5
			sk.max = 4.5
			sk.m.visible = true
			sk.m.position = Vector3(pos.x, DECAL_Y, pos.z) + lat * (0.14 if n == 0 else -0.14) - Vector3(vx, 0.0, vz).normalized() * 0.85
			sk.m.rotation.y = ang + randf_range(-0.07, 0.07)
			sk.m.scale.z = randf_range(0.8, 1.15)
			sk.mat.albedo_color = skid_color()
			sk.mat.albedo_color.a = sa
			n += 1
			if n >= 2:
				return



static func mark_alpha(surf: String) -> float:
	if surf == "clay":
		return 0.4
	if surf == "grass":
		return 0.15
	return 0.0



static func ambience_vol(exc: float, serving: bool, muted: bool) -> float:
	if muted:
		return 0.0
	if serving:
		return 0.03
	return 0.08 + 0.22 * clampf(exc, 0.0, 1.0)



static func fatigue_from_rally(hits: int) -> float:
	return 1.0 if hits >= 12 else 0.0



static func flash_gap(hl: int) -> float:
	return 0.0 if hl <= 0 else 0.5 - 0.1 * float(hl)



static func hot_trail_boost(hl: int) -> float:
	return clampf(float(hl) * 0.34, 0.0, 1.0)



static func mishit_shake(tq: String) -> float:
	return 0.1 if (tq == "late" or tq == "early") else 0.0



static func net_sway(t: float, state: String) -> float:
	if state != "point" and state != "serve":
		return 0.0
	return sin(t * 1.7) * 0.005

static func net_shake_time(kind: String) -> float:
	if kind == "net":
		return 0.35
	if kind == "netcord":
		return 0.18
	return 0.0


static func match_point_tension(hot_level: int) -> float:
	return 0.7 if hot_level >= 3 else 0.0





static func contact_weight(spd: float, tq: String) -> Vector2:
	var w: = clampf((spd - 22.0) / 20.0, 0.0, 1.0)
	if tq == "late" or tq == "early":
		w *= 0.45
	return Vector2(w * 0.05, w * 0.14)



static func spin_rate(spin: float, hsp: float) -> float:
	return clampf(spin, -1.2, 1.2) * hsp * 0.3


static func spin_axis(vx: float, vz: float) -> Vector3:
	var dir: = Vector3(vx, 0.0, vz).normalized()
	if dir.length() < 0.5:
		return Vector3.RIGHT
	return Vector3.UP.cross(dir).normalized()



static func step_interval(spd: float) -> float:
	# Cadencia mínima de 0.28 s: antes llegaba a 0.20 s y sonaba a ametralladora.
	return clampf(0.58 - spd * 0.035, 0.28, 0.55)

func _call_line_judges(x: float) -> void :
	for lj in get_tree().get_nodes_in_group("line_judges"):
		if lj.has_method("call_out"):
			lj.call_out(x)

func drain_events() -> void :
	for ev in sim.events:
		match ev.t:
			"hit":
				rigs[ev.id].register_contact(Vector3(ev.x,ev.y,ev.z))



				var cw: Vector2 = contact_weight(ev.get("spd", 0.0), ev.get("tq", "ok"))
				hitstop_t = maxf(hitstop_t, cw.x)
				shake = maxf(shake, cw.y)
				if ev.get("spd", 0.0) >= 38.0:

					hitstop_t = maxf(hitstop_t, 0.05)
					shake = maxf(shake, 0.16)
				var hkmh: int = int(round(ev.get("spd", 0.0) * HIT_KMH_K))
				if hkmh > 0 and not demo and serve_speed_hold <= 0.0:
					hud.show_speed_kmh(hkmh, false)
				var perfect: bool = ev.get("perfect", false) and ev.id == 0 and not demo
				var tper: bool = ev.get("tper", false) and ev.id == 0 and not demo
				if ev.id == 0 and not demo and ev.get("tq", "ok") in ["early", "late"]:
					hud.show_timing("MUY PRONTO" if ev.tq == "early" else "TARDE")
				var charged: float = ev.get("charge", 1.0)
				spawn_ring(Vector3(ev.x, ev.y, ev.z), ev.get("spd", 20.0))
				var spd_fx: float = ev.get("spd", 0.0)
				if spd_fx >= 30.0:
					spawn_hit_fx(Vector3(ev.x, ev.y, ev.z), spd_fx, ev.kind, ev.get("charge", 1.0))
				rigs[ev.id].punch(ev.get("spd", 20.0))
				if ev.kind == "smash":
					rigs[ev.id].hop(0.3)
				ball_squash = 0.09
				_line_armed = (ev.id == 0 and not demo)
				if ev.id == 0 and not demo and (ev.get("tq", "ok") == "late" or ev.get("tq", "ok") == "early"):
					sfx.play("hit_weak", 1.0)
					shake = maxf(shake, mishit_shake(ev.get("tq", "ok")))
				if charged >= 1.3 and ev.id == 0 and not demo:

					sfx.play("hit_charge", 1.15)
					sfx.play("grunt", grunt_hit_vol(charged, ev.kind), 1.0)
					hitstop_t = maxf(hitstop_t, 0.04)
					shake = maxf(shake, 0.22)
					sim.ball.hot = 1.0
					spawn_dust(Vector3(ev.x, ev.y, ev.z), 8, Color(1.0, 0.9, 0.45, 0.7), 1.6)
					if charged >= 1.55:
						hud.popup("¡MÁXIMO!", Vector3(sim.pl[0].x, 0.0, sim.pl[0].z), Color("#ffd23f"))
				elif not (ev.id == 0 and not demo and (ev.get("tq", "ok") == "late" or ev.get("tq", "ok") == "early")):


					var hs: = "hit"
					if tper:
						hs = "hit_perfect"
					elif perfect or ev.kind == "smash" or ev.get("rise", false):
						hs = "hit_big"
					elif ev.kind == "drop":
						hs = "hit_drop"
					elif ev.kind == "slice":
						hs = "hit_slice"
					elif ev.kind == "volley":
						hs = "hit_volley"
					var _kmh: float = float(hkmh)
					var _pitch: float = clampf(0.88 + _kmh / 140.0 * 0.22, 0.88, 1.14)
					var _vol: float = clampf(0.72 + _kmh / 180.0 * 0.48, 0.72, 1.2)
					if not tper:
						if _kmh < 95.0:
							hs = "hit_weak"
						elif _kmh >= 150.0:
							hs = "hit_big"
					else:
						# Perfecto: raquetazo seco y grave, no el "ping" agudo.
						_pitch *= 0.90
						_vol = minf(_vol * 1.05, 1.2)
					sfx.play(hs, _vol, _pitch)
					if _kmh >= 140.0:
						sfx.play("hit_charge", clampf(_vol * 0.55, 0.4, 0.8), 0.92)
				if ev.kind == "smash":
					shake = 0.34
					sfx.play("grunt", grunt_hit_vol(0.0, ev.kind), 0.94 + 0.08 * float(ev.id))

				if sim.state == "play" and sim.rally_hits >= 4:
					var stp: = int(sim.rally_hits / 4)
					if stp > _murmur_step:
						_murmur_step = stp
						sfx.play("murmur", clampf(0.30 + 0.10 * stp, 0.30, 0.55))


				if sim.state == "play" and sim.rally_hits >= 10:
					var oln: = sim.rally_hits - 10
					sfx.play("ole", clampf(0.55 + 0.07 * oln, 0.55, 1.0), clampf(1.0 + 0.025 * oln, 1.0, 1.18))

				var pwp: = Vector3(sim.pl[ev.id].x, 0.0, sim.pl[ev.id].z)
				if perfect:
					shake = 0.42 if tper else 0.36
					perfect_t = 0.5
					spawn_hit_fx(Vector3(ev.x, ev.y, ev.z), ev.get("spd", 40.0), "perfect", 1.45)
					hud.show_timing("PERFECTO", Color("#ffe27a"), 0.7)
				if tper:
					hitstop_t = maxf(hitstop_t, 0.05)
					spawn_dust(Vector3(ev.x, ev.y, ev.z), 6, Color(1.0, 0.95, 0.5, 0.8), 1.8)
				if ev.get("rise", false) and ev.id == 0 and not demo:
					hud.popup_callout("¡AL BOTE!", Color("#ffe14d"))
				if ev.kind == "volley" and ev.get("stretch", 0.0) >= 1.3:
					sfx.play("swish", 1.0)

				if ev.kind == "smash" or ev.get("stretch", 0.0) >= 1.3 or charged >= 1.3:
					sfx.play("grunt", 0.55 if ev.id == 0 else 0.35, randf_range(0.9, 1.12))
				if hitstop_t > 0.0:
					_hs_off = Vector3(ev.x, ev.y, ev.z) - Vector3(sim.ball.x, sim.ball.y, sim.ball.z)
			"serve":
				rigs[ev.id].register_serve_contact(Vector3(ev.x,ev.y,ev.z))
				_srv_bounce_ok = false
				if _hot_level() >= 1 and not _serve_armed:
					sfx.play("murmur", 0.55)
					var tns: float = match_point_tension(_hot_level())
					if tns > 0.0:
						sfx.play("drum", tns)
					_serve_armed = true
				elif _hot_level() == 0:
					_serve_armed = false
				hud.serve_meter_hide()
				rigs[ev.get("id", 0)].hop(0.12 + 0.14 * clampf(ev.get("q", 0.5), 0.0, 1.0))
				var skmh: int = int(round(ev.get("spd", 0.0) * SERVE_KMH_K))
				if skmh > 0 and not demo:
					hud.show_speed_kmh(skmh, true)
					serve_speed_hold = 0.95
				if ev.get("q", 0.0) >= SERVE_PERFECT_Q:
					hitstop_t = 0.05
					_hs_off = Vector3(ev.x, ev.y, ev.z) - Vector3(sim.ball.x, sim.ball.y, sim.ball.z)
				var _skmh: float = float(skmh)
				var _spitch: float = clampf(0.90 + _skmh / 200.0 * 0.16, 0.90, 1.12)
				sfx.play("hit_big" if _skmh >= 175.0 else "hit", 1.2, _spitch)
				if _skmh >= 185.0:
					sfx.play("hit_charge", 0.7, 0.9)
				var gs: float = grunt_serve_vol(ev.get("q", 0.0))
				if gs > 0.0:
					sfx.play("grunt", gs, 0.97 + 0.06 * float(ev.get("id", 0)))
				# "Saque perfecto" = centro de la zona verde: todos los saques
				# humanos son q >= 0.88, así que 0.88 lo marcaría siempre.
				if ev.get("q", 0.0) >= 0.95 and ev.get("id", 1) == 0 and not demo:
					shake = 0.34
					hud.popup_side("¡SAQUE PERFECTO!", Color("#ffe27a"))
			"toss":

				sfx.hush()
				_murmur_step = 0
				sfx.play("serve")
			"rut_bounce":
				sfx.play(sfx.surf_name("bounce", surface), 0.3)
			"bounce":
				if not _srv_bounce_ok:
					_srv_bounce_ok = true
					_srv_bounce = Vector3(ev.x, 0.0, ev.z)
				if not demo or randf() < 0.3:
					sfx.play(sfx.surf_name("bounce", surface), ev.v)

				if surface == "clay":
					spawn_dust(Vector3(ev.x, 0.05, ev.z), 5, dust_color(0.5), 2.2)
				elif ev.v > 0.7:
					spawn_dust(Vector3(ev.x, 0.05, ev.z), 2, dust_color(0.3), 1.4)
				var nt: float = clay_tint_next(clay_tint, surface)
				if nt != clay_tint:
					clay_tint = nt
					ball_mat.albedo_color = clay_ball_color(clay_tint)
					seam_mat.albedo_color = clay_ball_color(clay_tint)


				if _line_armed:
					_line_armed = false
					var base_z: float = TennisSim.L if sim.pl[0].near else 0.0
					var opp_half: bool = (ev.z > TennisSim.NZ) == sim.pl[0].near
					var near_side: bool = absf(ev.x) >= 3.75 and absf(ev.x) <= 4.115
					var near_base: bool = absf(ev.z - base_z) <= 0.435
					if opp_half and sim.state == "play" and (near_side or near_base):
						hud.popup_side("¡A LA LÍNEA!", Color("#ffe27a"))
						sfx.play("crowd_ooh", 0.4)

				spawn_dust(Vector3(ev.x, 0.05, ev.z), 5 + int(ev.v * 4.0), dust_color(0.65), 2.0 + ev.v * 2.0)
				var sd_n: int = spin_dust_count(ev.get("sp", 0.0))
				if sd_n > 0:
					spawn_dust_dir(Vector3(ev.x, 0.05, ev.z), sd_n, dust_color(0.6), 1.6, spin_dust_bias(ev.get("sp", 0.0), ev.get("vz", 1.0)))
				dust_trail = dust_trail_time(surface, ev.v)
				spawn_mark(Vector3(ev.x, 0.0, ev.z))
			"let":
				hud.hide_popups()
				net_shake = maxf(net_shake, net_shake_time("net"))
				sfx.play("judge", 0.45, 0.92)
				hud.show_banner("LET", "se repite el saque", Color("#ffffff"))
				banner_dur = 1.3
				banner_t = banner_dur
				sfx.play("tape")
			"netcord":

				sfx.play("tape")
				net_shake = maxf(net_shake, net_shake_time("netcord"))
				if not demo:
					sfx.play("crowd_ooh", 0.25)
			"net":
				sfx.play("net")
				net_shake = maxf(net_shake, net_shake_time("net"))
			"dive":
				sfx.play("dive", 0.9)
				sfx.play("crowd_ooh", 0.45)
				if ev.id == 0 and not demo:
					shake = maxf(shake, 0.12)
			"sfx_point":
				if not demo:
					sfx.play("point_win" if ev.w == 0 else "point_lose")
			"point":
				hud.hide_play_feedback()
				_closeup_delay = 0.6
				rally_change_t = 0.0
				if rally_label != null:
					hud.set_rally_line(false, "", "")
				var keep_trace: bool = ev.txt in ["FUERA", "RED"]
				if not keep_trace:
					bounce_ring.visible = false
					for r in ring_pool:
						r.life = 0.0
						r.m.visible = false
					for d in dust_pool:
						d.life = 0.0
						d.m.visible = false
					for mk in mark_pool:
						mk.life = 0.0
						mk.m.visible = false
				_point_winner = ev.get("w", -1)
				_closeup_ok = ev.txt in ["JUEGO", "SET", "PARTIDO"]
				# En modo VT el primer plano (y la repetición) solo salen
				# al final de set/partido, no en un juego normal.
				_vt_closeup_ok = ev.txt in ["SET", "PARTIDO"]
				if _closeup_ok:
					ball_mesh.visible = false
					var _cw = sim.pl[ev.w]
					var _cside: float = 0.9 if _cw.x >= 0.0 else -0.9
					var _cfront: float = 1.0 if _cw.near else -1.0
					rigs[ev.w].rotation.y = atan2(_cside, _cfront * 4.0)
				hud.hide_speed()
				_fatigue = fatigue_from_rally(sim.rally_hits)
				var is_err: bool = ev.txt in ["FUERA", "RED", "DOBLE FALTA"]
				if ev.txt in ["FUERA", "RED"]:
					_call_line_judges(sim.ball.x)
				crowd.react(is_err)


				if is_err:
					sfx.play("crowd_ooh", 0.6)
				if sim.rally_hits >= 8 and ev.txt == "PUNTO":
					sfx.play("applause", clampf(0.35 + sim.rally_hits * 0.02, 0.35, 0.58))
				var displayed_hits: int = rally_display_count(sim)
				if displayed_hits > rally_best:
					rally_best = displayed_hits
				if sim.rally_hits >= 3 and not _closeup_ok:
					rally_change_t = 1.4
				var rct: String = rally_count_txt(displayed_hits)
				if rct != "" and ev.txt == "PUNTO" and not _closeup_ok:
					hud.popup_side(rct, Color("#9ad4ff"))

				if sim.rally_hits == 1 and ev.txt == "PUNTO":
					sfx.play("ovation", 0.58)
				if _hot_level() >= 1:
					sfx.play("ovation", 0.55)


				for rx in crowd_point_plan(ev.txt, sim.rally_hits):
					if rx[0] == "force_ovation":
						crowd.force_ovation = true
						crowd.start_flashes(5.0)
					else:
						sfx.play(rx[0], rx[1])


				if is_err:

					rigs[1 - ev.w].celebrate("HitRecieve_2" if sim.rally_hits >= 8 else "HitRecieve", 1.3)

				var wp: Array = winner_celebration_plan(ev.txt, point_hot, sim.M.games[0] + sim.M.games[1])
				if not wp.is_empty():
					rigs[ev.w].celebrate(wp[0], wp[1])
				hud.update_score(sim.M)

				var nd: float = leg_dust_next(leg_dust, surface)
				if nd != leg_dust:
					leg_dust = nd
					for r in rigs:
						r.set_leg_dust(leg_dust)

				var nsw: float = sweat_next(sweat_v, sim.rally_hits)
				if nsw != sweat_v:
					sweat_v = nsw
					for r in rigs:
						r.set_sweat(sweat_v)

				if ev.txt in ["JUEGO", "SET", "PARTIDO"]:
					sfx.play("judge", 0.55, 1.05)
				if ev.txt == "JUEGO" and ev.get("brk", false):
					hud.popup_big("¡BREAK!", Color("#ffd23f"))
					sfx.play("ovation", 0.58)

				if ev.txt == "PARTIDO" and ev.w == 0:
					sfx.play("match_win", 0.9)

				if ev.txt == "JUEGO" and surface == "clay" and leg_dust > 0.0:
					for i in 2:
						spawn_dust(Vector3(sim.pl[i].x, 0.12, sim.pl[i].z), 7, Color(0.79, 0.63, 0.36, 0.6), 1.1)
					leg_dust = leg_dust_shake(leg_dust)
					for r in rigs:
						r.set_leg_dust(leg_dust)

				if ev.txt == "JUEGO" and (sim.M.games[0] + sim.M.games[1]) % 2 == 1 and not balls_change(sim.M.games[0] + sim.M.games[1]):
					hud.popup_side("CAMBIO DE LADOS", Color("#9ecfff"))
				if ev.txt == "PUNTO" and sim.M.tb and sim.M.tb_total % 6 == 0:
					hud.popup_side("CAMBIO DE LADOS", Color("#9ecfff"))
				if ev.txt == "JUEGO" and balls_change(sim.M.games[0] + sim.M.games[1]):
					clay_tint = 0.0
					ball_mat.albedo_color = BALL_YEL
					seam_mat.albedo_color = BALL_YEL
					if not demo:
						hud.popup_side("¡PELOTAS NUEVAS!", BALL_YEL)
				var bcol: Color = Color("#ffd23f") if ev.txt == "SET" else (Color("#7dffa8") if ev.w == 0 else Color("#ff9c9c"))
				var big: bool = ev.txt in ["JUEGO", "SET", "PARTIDO"]
				if big:
					hud.show_banner(ev.txt, ev.sub, bcol, true)
					banner_dur = 2.2 if ev.txt == "SET" else (1.8 if ev.txt == "JUEGO" else 1.4)
					banner_t = banner_dur
				else:
					var pn: String = hud.name_labels[ev.w].get_meta("base")
					var reason: String = "" if ev.txt == "PUNTO" else ev.txt
					if ev.txt == "PUNTO" and sim.rally_hits == 1:
						reason = "¡ACE! · Saque directo"
					var sc: String = _pts_line()
					var sub: String = reason
					if sc != "":
						sub = (reason + " · " if reason != "" else "") + sc
					hud.show_banner("PUNTO  " + pn, sub, bcol, false)
					banner_dur = 1.5
					banner_t = banner_dur
				# En modo VT no hay repetición automática tras un punto
				# normal: solo al final de set/partido (o en el harness
				# de tests, con replay_test). En modo cinematográfico
				# se conserva el criterio anterior.
				var _vt_replay_ok: bool = not _vt_active() or replay_test or ev.txt in ["SET", "PARTIDO"]
				if (not demo or replay_test) and not sim.match_over and sim.rally_hits >= 6 and (point_hot >= 1 or sim.rally_hits >= 12) and _vt_replay_ok:
					replay_pending = true
				if _closeup_ok:
					hud.hide_play_feedback()



				if not replay_pending:
					rec.clear()
			"swing_miss":
				if sim.state=="serve":rigs[sim.M.server].register_serve_miss()
			"fault":
				hud.hide_popups()
				_call_line_judges(sim.ball.x)
				sfx.play("judge", 0.4, 0.85)
				sfx.play("fault")
				hud.hide_speed()
				hud.serve_meter_hide()
				hud.show_banner("FALTA", ev.why, Color("#ffd23f"))
				banner_t = 1.3
				banner_dur = 1.3
			"over":
				over_sent = true
				match_finished.emit(sim.M.sets[0] > sim.M.sets[1])
	sim.events.clear()

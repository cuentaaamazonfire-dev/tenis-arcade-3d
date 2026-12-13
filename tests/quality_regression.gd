extends SceneTree
# Selector de calidad: cada nivel debe cambiar el entorno y la densidad del
# público, y Alta debe ser exactamente el comportamiento de antes.
func _initialize(): call_deferred("run")

func _env_of(court: Node) -> Environment:
	var stack: Array = [court]
	while stack.size() > 0:
		var nd: Node = stack.pop_back()
		for ch in nd.get_children():
			stack.append(ch)
		if nd is WorldEnvironment:
			return nd.environment
	return null

func _spots_of(court: Node) -> Array:
	var out: Array = []
	var stack: Array = [court]
	while stack.size() > 0:
		var nd: Node = stack.pop_back()
		for ch in nd.get_children():
			stack.append(ch)
		if nd is SpotLight3D:
			out.append(nd)
	return out

func _sun_of(court: Node) -> DirectionalLight3D:
	var stack: Array = [court]
	while stack.size() > 0:
		var nd: Node = stack.pop_back()
		for ch in nd.get_children():
			stack.append(ch)
		if nd is DirectionalLight3D:
			return nd
	return null

func run():
	# Mapeo densidad de público por calidad.
	assert(is_equal_approx(MatchView.crowd_density_for_quality(0), 0.5))
	assert(is_equal_approx(MatchView.crowd_density_for_quality(1), 0.75))
	assert(is_equal_approx(MatchView.crowd_density_for_quality(2), 1.0))
	assert(is_equal_approx(MatchView.crowd_density_for_quality(99), 1.0))
	assert(is_equal_approx(MatchView.crowd_density_for_quality(-1), 0.5))
	print("PASS calidad: densidad 0.5 / 0.75 / 1.0 con clamp")
	# Entorno por calidad, de día y de noche.
	# Media ya no lleva SSAO ni sombras de focos ni MSAA: es un pase a
	# pantalla completa y 4 mapas de sombra extra por frame. Alta es
	# exactamente el comportamiento de antes.
	assert(MatchView.crowd_low_power_for_quality(0) == true)
	assert(MatchView.crowd_low_power_for_quality(1) == true)
	assert(MatchView.crowd_low_power_for_quality(2) == false)
	assert(MatchView.msaa_for_quality(0) == Viewport.MSAA_DISABLED)
	assert(MatchView.msaa_for_quality(1) == Viewport.MSAA_DISABLED)
	assert(MatchView.msaa_for_quality(2) == Viewport.MSAA_2X)
	print("PASS calidad: low_power en Baja/Media, MSAA solo en Alta")
	# Escala de render 3D por calidad (bilineal: FSR solo existe en
	# Forward+ y el proyecto usa gl_compatibility en web). Alta = 1.0,
	# el comportamiento de antes; el HUD 2D no se escala.
	assert(is_equal_approx(MatchView.render_scale_for_quality(0), 0.7))
	assert(is_equal_approx(MatchView.render_scale_for_quality(1), 0.85))
	assert(is_equal_approx(MatchView.render_scale_for_quality(2), 1.0))
	assert(is_equal_approx(MatchView.render_scale_for_quality(99), 1.0))
	assert(is_equal_approx(MatchView.render_scale_for_quality(-1), 0.7))
	for q in [0, 1, 2]:
		MatchView.apply_render_scale(root, q)
		assert(root.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR)
		assert(is_equal_approx(root.scaling_3d_scale, MatchView.render_scale_for_quality(q)))
	MatchView.apply_render_scale(root, 2)
	print("PASS calidad: escala de render 0.7 / 0.85 / 1.0 bilineal con clamp")
	for q in [0, 1, 2]:
		var day: Node = CourtBuilder.build("clay", 0, q)
		root.add_child(day)
		var e: Environment = _env_of(day)
		assert(e != null)
		assert(e.ssao_enabled == (q >= 2), "SSAO solo en Alta")
		assert(e.glow_enabled == (q >= 2), "glow solo en Alta")
		var sun: DirectionalLight3D = _sun_of(day)
		assert(sun != null)
		assert(is_equal_approx(sun.directional_shadow_max_distance, 60.0 if q >= 2 else 30.0), "sombra del sol recortada en Baja/Media")
		day.queue_free()
		var night: Node = CourtBuilder.build("clay", 1, q)
		root.add_child(night)
		var en: Environment = _env_of(night)
		assert(en != null)
		assert(en.ssao_enabled == (q >= 2))
		assert(en.glow_enabled == (q >= 2))
		assert(is_equal_approx(en.ambient_light_energy, 0.68), "ambiente nocturno 0.68")
		var spots: Array = _spots_of(night)
		assert(spots.size() == 4, "noche tiene 4 focos")
		for sp in spots:
			assert(sp.shadow_enabled == (q >= 2), "focos sin sombra en Baja/Media")
			assert(is_equal_approx(sp.light_energy, 2.6), "focos a 2.6")
		night.queue_free()
		await process_frame
	print("PASS calidad: SSAO/glow/focos/sol por nivel, día y noche")
	# El menú arranca en Alta por defecto, como hasta ahora.
	var sfx := SoundKit.new()
	root.add_child(sfx)
	var menus := GameMenus.new(sfx)
	assert(menus.quality == 2)
	root.add_child(menus)
	await process_frame
	await process_frame
	menus.show_menu(null)
	await process_frame
	assert(menus.quality == 2)
	print("PASS calidad: menú por defecto en Alta")
	quit()

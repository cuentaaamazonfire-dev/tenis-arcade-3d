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

func run():
	# Mapeo densidad de público por calidad.
	assert(is_equal_approx(MatchView.crowd_density_for_quality(0), 0.5))
	assert(is_equal_approx(MatchView.crowd_density_for_quality(1), 0.75))
	assert(is_equal_approx(MatchView.crowd_density_for_quality(2), 1.0))
	assert(is_equal_approx(MatchView.crowd_density_for_quality(99), 1.0))
	assert(is_equal_approx(MatchView.crowd_density_for_quality(-1), 0.5))
	print("PASS calidad: densidad 0.5 / 0.75 / 1.0 con clamp")
	# Entorno por calidad, de día y de noche.
	for q in [0, 1, 2]:
		var day: Node = CourtBuilder.build("clay", 0, q)
		root.add_child(day)
		var e: Environment = _env_of(day)
		assert(e != null)
		assert(e.ssao_enabled == (q >= 1), "SSAO solo en Media/Alta")
		assert(e.glow_enabled == (q >= 2), "glow solo en Alta")
		day.queue_free()
		var night: Node = CourtBuilder.build("clay", 1, q)
		root.add_child(night)
		var en: Environment = _env_of(night)
		assert(en != null)
		assert(en.ssao_enabled == (q >= 1))
		assert(en.glow_enabled == (q >= 2))
		var spots: Array = _spots_of(night)
		assert(spots.size() == 4, "noche tiene 4 focos")
		for sp in spots:
			assert(sp.shadow_enabled == (q >= 1), "focos sin sombra solo en Baja")
		night.queue_free()
		await process_frame
	print("PASS calidad: SSAO/glow/focos por nivel, día y noche")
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

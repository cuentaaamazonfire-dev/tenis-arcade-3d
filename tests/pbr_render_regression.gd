extends SceneTree
# PBR / reflejos / brillo / conos / color: lo pedido debe estar en el
# Environment y en los materiales, por calidad, sin tocar la simulacion.
func _initialize(): call_deferred("run")

func _find(court: Node, cls: String) -> Array:
	var out: Array = []
	var stack: Array = [court]
	while stack.size() > 0:
		var nd: Node = stack.pop_back()
		for ch in nd.get_children():
			stack.append(ch)
		if nd.get_class() == cls:
			out.append(nd)
	return out

func _court_mat(court: Node) -> StandardMaterial3D:
	# La pista es el PlaneMesh grande a y=0.06.
	for mi in _find(court, "MeshInstance3D"):
		if mi.mesh is PlaneMesh and absf(mi.position.y - 0.06) < 0.001:
			return (mi.mesh as PlaneMesh).material
	return null

func run():
	# 3 superficies x 3 horas en Alta + la dura de noche en Baja/Media:
	# construir 27 estadios enteros tardaria minutos sin aportar mas.
	var combos: Array = []
	for surface in ["hard", "clay", "grass"]:
		for tod in [0, 1, 2]:
			combos.append([surface, tod, 2])
	combos.append(["hard", 1, 0])
	combos.append(["hard", 1, 1])
	combos.append(["clay", 0, 0])
	for combo in combos:
		var surface: String = combo[0]
		var tod: int = combo[1]
		var q: int = combo[2]
		if true:
			var court: Node = CourtBuilder.build(surface, tod, q)
			root.add_child(court)
			var envs := _find(court, "WorldEnvironment")
			assert(envs.size() == 1)
			var e: Environment = envs[0].environment
			# Reflejos de cielo siempre; sonda solo en Alta.
			assert(e.reflected_light_source == Environment.REFLECTION_SOURCE_SKY)
			assert(_find(court, "ReflectionProbe").size() == (1 if q >= 2 else 0), "sonda solo Alta")
			# Brillo: glow noche Media/Alta, dia solo Alta, Baja nunca.
			assert(e.glow_enabled == (q >= 2 or (q >= 1 and tod == 1)), "glow por calidad/hora")
			# Color: ACES + ajuste por superficie/hora.
			assert(e.tonemap_mode == Environment.TONE_MAPPER_ACES)
			assert(e.adjustment_enabled)
			assert(e.adjustment_saturation >= 0.98)
			# PBR pista: normal + roughness siempre; barniz solo dura Media/Alta.
			var cm := _court_mat(court)
			assert(cm != null and cm.normal_enabled and cm.normal_texture != null)
			assert(cm.roughness_texture != null)
			assert(cm.clearcoat_enabled == (surface == "hard" and q >= 1), "clearcoat dura")
			if surface == "hard" and q >= 2:
				assert(cm.clearcoat > 0.3 and cm.metallic_specular > 0.5)
			# Conos de luz falsos: noche y atardecer, nunca de dia.
			var cones := 0
			var stack: Array = [court]
			while stack.size() > 0:
				var nd: Node = stack.pop_back()
				for ch in nd.get_children():
					stack.append(ch)
				if nd.has_meta("flood") and str(nd.get_meta("flood")).begins_with("cone"):
					cones += 1
			assert(cones == (0 if tod == 0 else (8 if q >= 2 else 4)), "conos por hora/calidad")
			court.queue_free()
			await process_frame
	print("PASS pbr: reflejos cielo+sonda Alta, glow por calidad, color ACES, clearcoat dura, conos noche/atardecer")
	quit()

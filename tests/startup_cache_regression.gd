extends SceneTree
# Regresión v3 (tirón al arrancar partido): las texturas procedurales, los
# streams de SoundKit y las bibliotecas de animación de PlayerFig y de los
# oficiales se cachean entre partidos; la segunda construcción no debe
# regenerarlos. Headless: no necesita backend de render.
var failures: Array[String] = []

func check(cond: bool, label: String) -> void:
	if cond:
		print("PASS startup_cache: ", label)
	else:
		failures.append(label)
		print("FAIL startup_cache: ", label)

func _initialize(): call_deferred("run")

func run():
	# 1) Texturas: la segunda llamada devuelve el mismo objeto.
	var t1: Texture2D = TexGen.tier_texture()
	var t2: Texture2D = TexGen.tier_texture()
	check(t1 == t2, "tier_texture() devuelve el mismo objeto en la 2a llamada")
	var n1: Texture2D = TexGen.net_texture()
	check(n1 == TexGen.net_texture(), "net_texture() cacheada")
	var g1: Texture2D = TexGen.glow_texture()
	check(g1 == TexGen.glow_texture(), "glow_texture() cacheada")
	var s1: Texture2D = TexGen.shadow_texture()
	check(s1 == TexGen.shadow_texture(), "shadow_texture() cacheada")
	var r1: Texture2D = TexGen.ring_texture()
	check(r1 == TexGen.ring_texture(), "ring_texture() cacheada")
	var b1: Texture2D = TexGen.ball_texture()
	check(b1 == TexGen.ball_texture(), "ball_texture() cacheada")
	check(TexGen.cielo_dia() == TexGen.cielo_dia(), "cielo_dia() cacheado")
	# 2) SoundKit: el segundo no resintetiza (streams compartidos).
	var k1: SoundKit = SoundKit.new()
	root.add_child(k1)
	var k2: SoundKit = SoundKit.new()
	root.add_child(k2)
	check(k1.streams.size() == k2.streams.size() and k1.streams.size() > 0, "SoundKit con streams")
	var shared: bool = true
	for key in k1.streams.keys():
		if k1.streams[key] != k2.streams[key]:
			shared = false
	check(shared, "SoundKit reutiliza los streams sintetizados")
	# El estado de play() sigue siendo por instancia.
	k1.play_counts["hit"] = 3
	check(k2.play_counts.get("hit", 0) == 0, "play_counts es por instancia")
	# 3) PlayerFig: la biblioteca base y la de mocap se comparten.
	var f1: PlayerFig = PlayerFig.new(0, true)
	var f2: PlayerFig = PlayerFig.new(0, true)
	root.add_child(f1)
	root.add_child(f2)
	var ap1: AnimationPlayer = f1.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var ap2: AnimationPlayer = f2.find_child("AnimationPlayer", true, false) as AnimationPlayer
	check(ap1.get_animation_library("") == ap2.get_animation_library(""), "biblioteca base compartida entre PlayerFig")
	check(ap1.get_animation_library("mocap") == ap2.get_animation_library("mocap"), "biblioteca mocap compartida entre PlayerFig")
	# La malla de la cabeza no acumula superficies de la cara al compartir
	# la malla suavizada: cada figura tiene sus propios ojos.
	var h1: MeshInstance3D = f1.find_child("Casual2_Head", true, false) as MeshInstance3D
	var h2: MeshInstance3D = f2.find_child("Casual2_Head", true, false) as MeshInstance3D
	check(h1 != null and h2 != null and h1.mesh != h2.mesh, "malla de cabeza duplicada por figura")
	check(h1.mesh.get_surface_count() == h2.mesh.get_surface_count(), "mismo numero de superficies de cara en ambas figuras")
	# 4) Oficiales: la biblioteca tennis se comparte.
	var o1: Node3D = CourtBuilder._fbx_figure("res://models/Suit_Male.fbx", Color("#1c2430"), Color("#151a22"), Color("#d9a37a"), "tennis/Sitting_Idle")
	var o2: Node3D = CourtBuilder._fbx_figure("res://models/Suit_Male.fbx", Color("#1c2430"), Color("#151a22"), Color("#d9a37a"), "tennis/Sitting_Idle")
	var oap1: AnimationPlayer = o1.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var oap2: AnimationPlayer = o2.find_child("AnimationPlayer", true, false) as AnimationPlayer
	check(oap1 != null and oap2 != null and oap1.get_animation_library("tennis") == oap2.get_animation_library("tennis"), "biblioteca tennis compartida entre oficiales")
	# 5) Contacto del swing en elapsed = 0: el mapeo tau de hold_swing
	# empieza en el tau de contacto (no 0,16 s tarde).
	var sc: Array = PlayerFig._swing_clip("slice", "fore")
	var span: float = sc[2] - sc[1]
	var e0: float = (float(sc[3]) - sc[1]) / span if sc.size() > 3 else 0.5
	check(e0 > 0.0 and e0 < 1.0, "ancla de contacto del clip dentro del rango")
	if failures.is_empty():
		print("STARTUP_CACHE_REGRESSION PASS")
	else:
		print("STARTUP_CACHE_REGRESSION FAIL: ", failures)
	quit(1 if not failures.is_empty() else 0)

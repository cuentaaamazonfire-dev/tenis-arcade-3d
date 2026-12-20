extends SceneTree
# Regresión v3 (tirón al arrancar partido): las texturas procedurales, los
# streams de SoundKit y la biblioteca de animación de los oficiales se
# cachean entre partidos; la segunda construcción no debe regenerarlos.
# Versión recortada: PlayerFig queda fuera (personaje intocable).
# Headless: no necesita backend de render.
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
	# 3) Oficiales: la biblioteca tennis se comparte.
	var o1: Node3D = CourtBuilder._fbx_figure("res://models/Suit_Male.fbx", Color("#1c2430"), Color("#151a22"), Color("#d9a37a"), "tennis/Sitting_Idle")
	var o2: Node3D = CourtBuilder._fbx_figure("res://models/Suit_Male.fbx", Color("#1c2430"), Color("#151a22"), Color("#d9a37a"), "tennis/Sitting_Idle")
	var oap1: AnimationPlayer = o1.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var oap2: AnimationPlayer = o2.find_child("AnimationPlayer", true, false) as AnimationPlayer
	check(oap1 != null and oap2 != null and oap1.get_animation_library("tennis") == oap2.get_animation_library("tennis"), "biblioteca tennis compartida entre oficiales")
	if failures.is_empty():
		print("STARTUP_CACHE_REGRESSION PASS")
	else:
		print("STARTUP_CACHE_REGRESSION FAIL: ", failures)
	quit(1 if not failures.is_empty() else 0)

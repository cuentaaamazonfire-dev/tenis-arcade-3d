extends SceneTree
# El banner y el aviso del HUD llevan panel semitransparente real detrás:
# sin él, el texto blanco se montaba sobre los carteles 3D del fondo.
func _initialize(): call_deferred("run")

func run():
	var hud := MatchHUD.new()
	root.add_child(hud)
	await process_frame
	assert(hud.banner_panel != null, "banner_panel creado en _ready")
	assert(hud.hint_panel != null, "hint_panel creado en _ready")
	assert(is_equal_approx(hud.banner_panel.modulate.a, 0.0), "panel del banner apagado al inicio")
	hud.show_banner("PUNTO TÚ", "¡ACE!", Color.WHITE)
	assert(is_equal_approx(hud.banner_panel.modulate.a, 1.0), "panel del banner visible con show_banner")
	hud.hide_banner()
	assert(is_equal_approx(hud.banner_panel.modulate.a, 0.0), "panel del banner apagado con hide_banner")
	hud.set_hint("ESPACIO / A: saltar espera")
	assert(hud.hint.visible and hud.hint_panel.visible, "aviso y panel visibles con set_hint")
	hud.set_hint("")
	assert(not hud.hint.visible and not hud.hint_panel.visible, "aviso y panel ocultos con set_hint vacio")
	print("PASS hud: banner_panel e hint_panel sincronizados")
	hud.queue_free()
	quit()

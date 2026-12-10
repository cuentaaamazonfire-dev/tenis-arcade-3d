class_name MatchHUD
extends CanvasLayer

const PT: = ["0", "15", "30", "40"]
var score_rows: = []
var server_dots: = []
var name_labels: = []
var banner: Label
var banner_sub: Label
var banner_panel: PanelContainer
var hint: Label
var hint_panel: PanelContainer
var popup_pool: = []
var big_popup: Label
var side_popup: Label
var side_popup_t: = 0.0
var callout: Label
var callout_t: = 0.0
var big_popup_t: = 0.0
# Paneles semitransparentes detrás de los popups (v4): sin ellos el texto
# se montaba sobre los carteles 3D ("CAMBIO DE LADOS" sobre "COURT CLUB")
# o sobre la pista ("¡SAQUE PERFECTO!"). Mismo color que banner_panel.
var side_popup_panel: PanelContainer
var big_popup_panel: PanelContainer
var callout_panel: PanelContainer
var cam: Camera3D
var replay_tag: Label
var replay_t: = 0.0

var serve_meter: Control
var serve_needle: ColorRect
var serve_fill: ColorRect
var serve_lock_t: = 0.0
var speed_t: = 0.0
var rs_panel: PanelContainer
var rs_prefix: Label
var rs_value: Label
var rs_rally_row: HBoxContainer
var rs_speed_row: HBoxContainer
var rs_speed_title: Label
var rs_speed_val: Label
var rs_rally_vis: = false
var rs_speed_vis: = false
var point_card: PanelContainer
var score_panel: PanelContainer
var score_sb: StyleBoxFlat
var header_games: Label
var _glow_level: = 0
var _glow_t: = 0.0
var ui_bold: FontVariation
var point_card_title: Label
var point_card_pts: Label
var point_card_reason: Label
var point_card_t: = 0.0
var timing_label: Label
var timing_panel: PanelContainer
var timing_t := 0.0
var perf_panel: PanelContainer = null
var perf_label: Label = null
var _perf_mode := 0
var _perf_acc := 0.0
var _perf_frames := 0
var _perf_idle := 0.0
var _perf_phys := 0.0

func _ready() -> void :
	layer = 10
	var fps_q: = OS.get_environment("FPS")
	if fps_q == "" and OS.has_feature("web"):
		var q = JavaScriptBridge.eval("new URLSearchParams(location.search).get('fps')", true)
		fps_q = String(q) if q != null else ""
	_perf_mode = int(fps_q) if fps_q.is_valid_int() else 0
	if _perf_mode > 0:
		perf_panel = PanelContainer.new()
		perf_panel.position = Vector2(12, 12)
		var psb: = StyleBoxFlat.new()
		psb.bg_color = Color(0.05, 0.07, 0.05, 0.72)
		psb.set_corner_radius_all(6)
		psb.set_content_margin_all(6)
		perf_panel.add_theme_stylebox_override("panel", psb)
		perf_label = Label.new()
		perf_label.add_theme_font_size_override("font_size", 13)
		perf_label.add_theme_color_override("font_color", Color(0.85, 0.95, 0.85, 0.95))
		perf_panel.add_child(perf_label)
		add_child(perf_panel)
	ui_bold = FontVariation.new()
	ui_bold.variation_embolden = 0.55

	var panel: = PanelContainer.new()
	panel.position = Vector2(20, 642)
	panel.scale = Vector2(0.72, 0.72)
	var sb: = StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.13, 0.07, 0.74)
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10

	sb.border_color = Color(1, 1, 1, 0.85)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 14
	sb.set_border_width_all(2)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", sb)
	score_panel = panel
	score_sb = sb
	add_child(panel)
	var grid: = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 2)
	panel.add_child(grid)
	var h0: = Label.new()
	h0.text = ""
	h0.custom_minimum_size = Vector2(172, 0)
	h0.add_theme_font_size_override("font_size", 11)
	grid.add_child(h0)
	var hset: = Label.new()
	hset.text = "SET"
	hset.custom_minimum_size = Vector2(42, 0)
	hset.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hset.add_theme_font_size_override("font_size", 11)
	hset.add_theme_color_override("font_color", Color("#8ea2d8"))
	grid.add_child(hset)
	header_games = Label.new()
	header_games.text = "JUE"
	header_games.custom_minimum_size = Vector2(42, 0)
	header_games.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header_games.add_theme_font_size_override("font_size", 11)
	header_games.add_theme_color_override("font_color", Color("#8ea2d8"))
	grid.add_child(header_games)
	var h2: = Label.new()
	h2.text = "PTS"
	h2.custom_minimum_size = Vector2(48, 0)
	h2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h2.add_theme_font_size_override("font_size", 11)
	h2.add_theme_color_override("font_color", Color("#8ea2d8"))
	grid.add_child(h2)
	for i in 2:
		var nm: = Label.new()
		nm.add_theme_font_size_override("font_size", 19)
		nm.add_theme_font_override("font", ui_bold)
		nm.add_theme_color_override("font_color", Color.WHITE)
		nm.custom_minimum_size = Vector2(172, 0)
		nm.clip_text = true
		grid.add_child(nm)
		name_labels.append(nm)
		var row: = []
		var s: = Label.new()
		s.text = "0"
		s.add_theme_font_size_override("font_size", 22)
		s.add_theme_font_override("font", ui_bold)
		s.add_theme_color_override("font_color", Color("#c9d6ff"))
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s.custom_minimum_size = Vector2(42, 0)
		grid.add_child(s)
		row.append(s)
		var a: = Label.new()
		a.text = "0"
		a.add_theme_font_size_override("font_size", 26)
		a.add_theme_font_override("font", ui_bold)
		a.add_theme_color_override("font_color", Color("#ffd23f"))
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		a.custom_minimum_size = Vector2(42, 0)
		grid.add_child(a)
		row.append(a)
		var b: = Label.new()
		b.text = "0"
		b.add_theme_font_size_override("font_size", 26)
		b.add_theme_font_override("font", ui_bold)
		b.add_theme_color_override("font_color", Color("#f4f7ff"))
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size = Vector2(48, 0)
		grid.add_child(b)
		row.append(b)
		score_rows.append(row)
	name_labels[0].add_theme_color_override("font_color", Color("#e0604f"))
	name_labels[1].add_theme_color_override("font_color", Color("#7fc4e8"))


	# Franja semitransparente detrás del banner: sin ella el texto blanco se
	# montaba sobre los carteles 3D del fondo ("COURT CLUB"). Va antes que
	# el banner para quedar por debajo en z, y sigue su modulate.
	banner_panel = PanelContainer.new()
	banner_panel.position = Vector2(0, 48)
	banner_panel.size = Vector2(1280, 112)
	banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.10, 0.13, 0.07, 0.82)
	bsb.set_corner_radius_all(0)
	bsb.set_content_margin_all(0)
	banner_panel.add_theme_stylebox_override("panel", bsb)
	banner_panel.modulate.a = 0.0
	add_child(banner_panel)

	banner = Label.new()
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.position = Vector2(0, 56)
	banner.size = Vector2(1280, 90)
	banner.add_theme_font_size_override("font_size", 44)
	banner.add_theme_font_override("font", ui_bold)
	banner.add_theme_color_override("font_color", Color.WHITE)
	banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	banner.add_theme_constant_override("outline_size", 10)
	add_child(banner)
	banner_sub = Label.new()
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub.position = Vector2(0, 112)
	banner_sub.size = Vector2(1280, 40)
	banner_sub.add_theme_font_size_override("font_size", 24)
	banner_sub.add_theme_color_override("font_color", Color.WHITE)
	banner_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	banner_sub.add_theme_constant_override("outline_size", 6)
	add_child(banner_sub)


	# El aviso va en un PanelContainer real: el StyleBoxFlat que antes se
	# aplicaba al Label nunca se dibujaba (los Label no dibujan el
	# stylebox "normal"), así que el texto quedaba sin fondo sobre la pista.
	hint_panel = PanelContainer.new()
	hint_panel.position = Vector2(0, 14)
	hint_panel.size = Vector2(1280, 34)
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.02, 0.03, 0.06, 0.92)
	hsb.set_corner_radius_all(0)
	hint_panel.add_theme_stylebox_override("panel", hsb)
	add_child(hint_panel)
	hint = Label.new()
	hint.set_anchors_preset(Control.PRESET_FULL_RECT)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color.WHITE)
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hint.add_theme_constant_override("outline_size", 5)
	hint_panel.add_child(hint)


	# Panel detrás de big_popup: se ajusta al ancho del texto en popup_big
	# (franja completa taparía el banner_sub cuando coinciden, p. ej.
	# "¡BREAK!" con el banner de "JUEGO").
	big_popup_panel = _make_bg_panel(Vector2(0, 124), Vector2(1280, 76))
	big_popup = Label.new()
	big_popup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big_popup.position = Vector2(0, 132)
	big_popup.size = Vector2(1280, 60)
	big_popup.add_theme_font_size_override("font_size", 34)
	big_popup.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	big_popup.add_theme_constant_override("outline_size", 9)
	big_popup.visible = false
	add_child(big_popup)



	# Panel detrás de side_popup: rect del label + 6 px de margen. El
	# medidor de saque (x=1236) ya está oculto cuando salta un popup_side.
	side_popup_panel = _make_bg_panel(Vector2(954, 190), Vector2(302, 52))
	side_popup = Label.new()
	side_popup.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	side_popup.position = Vector2(1280 - 320, 196)
	side_popup.size = Vector2(290, 40)
	side_popup.add_theme_font_size_override("font_size", 26)
	side_popup.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	side_popup.add_theme_constant_override("outline_size", 8)
	side_popup.visible = false
	add_child(side_popup)

	# Panel detrás de callout ("¡AL BOTE!"): rect del label + 8 px.
	callout_panel = _make_bg_panel(Vector2(692, 462), Vector2(396, 92))
	callout = Label.new()
	callout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# Va a la izquierda de los botones táctiles (GOLPE empieza en x~1096): no los tapa.
	callout.position = Vector2(700, 470)
	callout.size = Vector2(380, 76)
	callout.add_theme_font_size_override("font_size", 42)
	callout.add_theme_font_override("font", ui_bold)
	callout.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	callout.add_theme_constant_override("outline_size", 12)
	callout.visible = false
	add_child(callout)

	for i in 4:
		var p: = Label.new()
		p.add_theme_font_size_override("font_size", 26)
		p.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
		p.add_theme_constant_override("outline_size", 4)
		p.visible = false
		add_child(p)
		popup_pool.append({"l": p, "age": 0.0, "active": false, "wp": Vector3.ZERO})


	serve_meter = Control.new()
	serve_meter.position = Vector2(1236, 230)
	serve_meter.visible = false
	add_child(serve_meter)
	var mbg: = ColorRect.new()
	mbg.color = Color(0.02, 0.04, 0.1, 0.62)
	mbg.size = Vector2(14, 186)
	mbg.position = Vector2(-2, -3)
	serve_meter.add_child(mbg)

	var zones = [
		[0.0, 0.45, Color("#c33c3c")], 
		[0.45, 0.7, Color("#e0a53c")], 
		[0.7, 0.88, Color("#d8d24a")], 
		[0.88, 1.0, Color("#49d96b")], 
	]
	for z in zones:
		var r: = ColorRect.new()
		r.color = z[2]
		r.color.a = 0.75
		r.size = Vector2(10, 180.0 * (z[1] - z[0]))
		r.position = Vector2(0, 180.0 * (1.0 - z[1]))
		serve_meter.add_child(r)
	serve_fill = ColorRect.new()
	serve_fill.color = Color(1, 1, 1, 0.25)
	serve_fill.size = Vector2(10, 0)
	serve_fill.position = Vector2(0, 0)
	serve_meter.add_child(serve_fill)
	serve_needle = ColorRect.new()
	serve_needle.color = Color.WHITE
	serve_needle.size = Vector2(14, 3)
	serve_needle.position = Vector2(-2, -1)
	serve_meter.add_child(serve_needle)
	mlab = Label.new()
	mlab.text = "POTENCIA"
	mlab.position = Vector2(-8, -26)
	mlab.add_theme_font_size_override("font_size", 11)
	mlab.add_theme_color_override("font_color", Color.WHITE)
	mlab.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	mlab.add_theme_constant_override("outline_size", 4)
	serve_meter.add_child(mlab)
	# Leyenda mínima del medidor de potencia: solo se saca en verde.
	var mleg1 = Label.new()
	mleg1.text = "VERDE = SACA"
	mleg1.position = Vector2(-30, 188)
	mleg1.add_theme_font_size_override("font_size", 10)
	mleg1.add_theme_color_override("font_color", Color("#49d96b"))
	mleg1.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	mleg1.add_theme_constant_override("outline_size", 3)
	serve_meter.add_child(mleg1)
	var mleg2 = Label.new()
	mleg2.text = "FUERA = FALTA"
	mleg2.position = Vector2(-30, 201)
	mleg2.add_theme_font_size_override("font_size", 10)
	mleg2.add_theme_color_override("font_color", Color("#ff6b6b"))
	mleg2.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	mleg2.add_theme_constant_override("outline_size", 3)
	serve_meter.add_child(mleg2)



	rs_panel = PanelContainer.new()
	rs_panel.position = Vector2(996, 624)
	var rsb: = StyleBoxFlat.new()
	rsb.bg_color = Color(0.10, 0.13, 0.07, 0.82)
	rsb.border_color = Color(1, 1, 1, 0.85)
	rsb.set_border_width_all(2)
	rsb.set_corner_radius_all(8)
	rsb.content_margin_left = 12
	rsb.content_margin_right = 12
	rsb.content_margin_top = 5
	rsb.content_margin_bottom = 6
	rs_panel.add_theme_stylebox_override("panel", rsb)
	add_child(rs_panel)
	var rsv: = VBoxContainer.new()
	rsv.add_theme_constant_override("separation", 1)
	rs_panel.add_child(rsv)
	rs_rally_row = HBoxContainer.new()
	rs_rally_row.add_theme_constant_override("separation", 7)
	rsv.add_child(rs_rally_row)
	rs_prefix = Label.new()
	rs_prefix.text = "RALLY:"
	rs_prefix.add_theme_font_size_override("font_size", 22)
	rs_prefix.add_theme_font_override("font", ui_bold)
	rs_prefix.add_theme_color_override("font_color", Color.WHITE)
	rs_prefix.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	rs_prefix.add_theme_constant_override("outline_size", 4)
	rs_rally_row.add_child(rs_prefix)
	rs_value = Label.new()
	rs_value.text = "00"
	rs_value.add_theme_font_size_override("font_size", 22)
	rs_value.add_theme_font_override("font", ui_bold)
	rs_value.add_theme_color_override("font_color", Color("#ffd23f"))
	rs_value.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	rs_value.add_theme_constant_override("outline_size", 4)
	rs_rally_row.add_child(rs_value)
	rs_speed_row = HBoxContainer.new()
	rs_speed_row.add_theme_constant_override("separation", 6)
	rs_speed_row.visible = false
	rsv.add_child(rs_speed_row)
	rs_speed_title = Label.new()
	rs_speed_title.text = "VELOCIDAD:"
	rs_speed_title.add_theme_font_size_override("font_size", 15)
	rs_speed_title.add_theme_color_override("font_color", Color("#dfe8ff"))
	rs_speed_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	rs_speed_title.add_theme_constant_override("outline_size", 3)
	rs_speed_row.add_child(rs_speed_title)
	rs_speed_val = Label.new()
	rs_speed_val.text = "0 km/h"
	rs_speed_val.add_theme_font_size_override("font_size", 15)
	rs_speed_val.add_theme_font_override("font", ui_bold)
	rs_speed_val.add_theme_color_override("font_color", Color("#b9ff6a"))
	rs_speed_val.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	rs_speed_val.add_theme_constant_override("outline_size", 3)
	rs_speed_row.add_child(rs_speed_val)
	rs_panel.visible = false

func set_rally_line(vis: bool, prefix: String, value: String) -> void :
	rs_rally_vis = vis
	rs_rally_row.visible = vis
	if vis:
		rs_prefix.text = prefix
		rs_value.text = value
		rs_panel.modulate.a = 1.0
	_update_rs_visible()

func _update_rs_visible() -> void :
	if rs_panel != null:
		rs_panel.visible = rs_rally_vis or rs_speed_vis

func set_names(n0: String, n1: String) -> void :
	name_labels[0].set_meta("base", n0.to_upper().substr(0, 14))
	name_labels[1].set_meta("base", n1.to_upper().substr(0, 16))
	name_labels[0].text = "  " + name_labels[0].get_meta("base")
	name_labels[1].text = "  " + name_labels[1].get_meta("base")

func update_score(M) -> void :
	var in_tb: bool = "tb" in M and M.tb
	if header_games != null:
		header_games.text = "JUE"
	for i in 2:
		score_rows[i][0].text = str(M.sets[i])
		score_rows[i][1].text = str(M.games[i])
		score_rows[i][2].text = str(M.tb_pts[i]) if in_tb else PT[mini(3, M.pts[i])]
		var base: String = name_labels[i].get_meta("base")
		name_labels[i].text = ("* " if M.server == i else "") + base

func show_point_card(mine: bool, pts: String, reason: String = "") -> void :

	if point_card == null:
		point_card = PanelContainer.new()
		var sb: = StyleBoxFlat.new()
		sb.bg_color = Color(0.10, 0.13, 0.07, 0.82)
		sb.border_color = Color(1, 1, 1, 0.75)
		sb.shadow_color = Color(0, 0, 0, 0.45)
		sb.shadow_size = 12
		sb.set_border_width_all(2)
		sb.corner_radius_top_left = 10
		sb.corner_radius_top_right = 10
		sb.corner_radius_bottom_left = 10
		sb.corner_radius_bottom_right = 10
		sb.content_margin_left = 26
		sb.content_margin_right = 26
		sb.content_margin_top = 12
		sb.content_margin_bottom = 12
		point_card.add_theme_stylebox_override("panel", sb)
		var vb: = VBoxContainer.new()
		vb.add_theme_constant_override("separation", 2)
		point_card.add_child(vb)
		point_card_title = Label.new()
		point_card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		point_card_title.add_theme_font_size_override("font_size", 30)
		point_card_title.add_theme_color_override("font_color", Color.WHITE)
		vb.add_child(point_card_title)
		point_card_pts = Label.new()
		point_card_pts.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		point_card_pts.add_theme_font_size_override("font_size", 22)
		point_card_pts.add_theme_color_override("font_color", Color("#ffd23f"))
		vb.add_child(point_card_pts)
		point_card_reason = Label.new()
		point_card_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		point_card_reason.add_theme_font_size_override("font_size", 16)
		point_card_reason.add_theme_color_override("font_color", Color("#ffb3a6"))
		vb.add_child(point_card_reason)
		add_child(point_card)
	var nm: String = name_labels[0].get_meta("base") if mine else name_labels[1].get_meta("base")
	point_card_title.text = "PUNTO  " + nm
	point_card_pts.text = pts
	point_card_reason.text = reason
	point_card_reason.visible = reason != ""
	point_card.visible = true
	point_card.modulate.a = 1.0
	point_card_t = 1.5

	call_deferred("_center_point_card")

func _center_point_card() -> void :
	if point_card != null:
		point_card.position = Vector2((1280.0 - point_card.size.x) / 2.0, 190.0)

func show_replay() -> void :
	if replay_tag == null:
		replay_tag = Label.new()
		replay_tag.text = "  REPETICION"
		replay_tag.position = Vector2(14, 12)
		replay_tag.add_theme_font_size_override("font_size", 24)
		replay_tag.add_theme_color_override("font_color", Color(1, 1, 1))
		replay_tag.add_theme_color_override("font_outline_color", Color(0.5, 0, 0, 0.9))
		replay_tag.add_theme_constant_override("outline_size", 6)
		add_child(replay_tag)
	replay_tag.visible = true
	replay_t = 0.0

func hide_replay() -> void :
	if replay_tag != null:
		replay_tag.visible = false

# Panel semitransparente real detrás de un texto del HUD. Va antes que el
# label en _ready para quedar por debajo en z. Mismo fondo que banner_panel.
func _make_bg_panel(pos: Vector2, size: Vector2) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.position = pos
	pc.size = size
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.13, 0.07, 0.82)
	sb.set_corner_radius_all(0)
	sb.set_content_margin_all(0)
	pc.add_theme_stylebox_override("panel", sb)
	pc.modulate.a = 0.0
	pc.visible = false
	add_child(pc)
	return pc

func show_banner(txt: String, sub: String, color: Color, big: = false) -> void :
	if timing_panel != null:
		timing_panel.visible = false
		timing_t = 0.0
	banner.text = txt
	banner.add_theme_color_override("font_color", color)
	banner.add_theme_font_size_override("font_size", 60 if big else 44)
	banner_sub.text = sub
	banner.modulate.a = 1.0
	banner_sub.modulate.a = 1.0
	if banner_panel != null:
		banner_panel.modulate.a = 1.0

func hide_popups() -> void :
	for p in popup_pool:
		p.active = false
		p.l.visible = false

func hide_banner() -> void :
	banner.modulate.a = 0.0
	banner_sub.modulate.a = 0.0
	if banner_panel != null:
		banner_panel.modulate.a = 0.0

func set_hint(t: String) -> void :
	if hint == null:
		return
	hint.text = t
	hint.visible = t != ""
	if hint_panel != null:
		hint_panel.visible = t != ""

func use_touch_layout() -> void:
	# Leave the thumb zones free; the desktop score stays bottom-left.
	score_panel.position = Vector2(22, 112)
	rs_panel.position = Vector2(1000, 145)
	if hint_panel != null:
		hint_panel.position = Vector2(205, 15)
		hint_panel.size = Vector2(840, 34)
	hint.add_theme_font_size_override("font_size", 20)

func show_timing(txt: String, col: Color = Color("#ffce98"), dur: float = 0.85) -> void:
	if timing_panel == null:
		timing_panel = PanelContainer.new()
		timing_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tsb: = StyleBoxFlat.new()
		tsb.bg_color = Color(0.10, 0.13, 0.07, 0.82)
		tsb.border_color = Color(1, 1, 1, 0.85)
		tsb.set_border_width_all(2)
		tsb.set_corner_radius_all(8)
		tsb.content_margin_left = 14
		tsb.content_margin_right = 14
		tsb.content_margin_top = 5
		tsb.content_margin_bottom = 6
		timing_panel.add_theme_stylebox_override("panel", tsb)
		timing_label = Label.new()
		timing_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		timing_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		timing_label.add_theme_font_size_override("font_size", 23)
		timing_label.add_theme_color_override("font_color", Color("#ffce98"))
		timing_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		timing_label.add_theme_constant_override("outline_size", 6)
		timing_panel.add_child(timing_label)
		add_child(timing_panel)
	timing_label.text = txt
	timing_label.add_theme_color_override("font_color", col)
	timing_panel.reset_size()
	timing_panel.position = Vector2(640.0 - timing_panel.get_combined_minimum_size().x * 0.5, 135)
	timing_panel.visible = true
	timing_panel.modulate.a = 1.0
	timing_t = dur

func popup_side(txt: String, color: Color) -> void :
	if callout != null and callout.visible:
		return
	side_popup.text = txt
	side_popup.add_theme_color_override("font_color", color)
	side_popup.visible = true
	side_popup.modulate.a = 1.0
	if side_popup_panel != null:
		side_popup_panel.visible = true
		side_popup_panel.modulate.a = 1.0
	side_popup_t = 1.15

func popup_big(txt: String, color: Color) -> void :
	big_popup.text = txt
	big_popup.add_theme_color_override("font_color", color)
	big_popup.visible = true
	big_popup.modulate.a = 1.0
	if big_popup_panel != null:
		# Panel ajustado al ancho del texto: franja completa taparía el
		# banner_sub cuando coinciden ("¡BREAK!" + banner de "JUEGO").
		var fnt := big_popup.get_theme_font("font")
		var w: float = 400.0
		if fnt != null:
			w = fnt.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
		big_popup_panel.position = Vector2(640.0 - w * 0.5 - 16.0, 124)
		big_popup_panel.size = Vector2(w + 32.0, 76)
		big_popup_panel.visible = true
		big_popup_panel.modulate.a = 1.0
	big_popup_t = 1.15

func popup_callout(txt: String, color: Color) -> void :
	if callout_t > 0.55:
		return
	if side_popup != null:
		side_popup.visible = false
		side_popup_t = 0.0
	if side_popup_panel != null:
		side_popup_panel.visible = false
	callout.text = txt
	callout.add_theme_color_override("font_color", color)
	callout.visible = true
	callout.modulate.a = 1.0
	if callout_panel != null:
		callout_panel.visible = true
		callout_panel.modulate.a = 1.0
	callout_t = 1.05

func popup(txt: String, wp: Vector3, color: Color) -> void :
	for p in popup_pool:
		if not p.active:
			p.active = true
			p.age = 0.0
			p.l.modulate.a = 1.0
			p.wp = wp
			p.l.text = txt
			p.l.add_theme_color_override("font_color", color)
			p.l.visible = true
			return

var mlab: Label

func set_meter_label(t: String) -> void :
	if mlab != null:
		mlab.text = t

func serve_meter_update(p: float) -> void :
	if serve_meter == null:
		return
	serve_meter.visible = true
	p = clampf(p, 0.0, 1.0)
	serve_fill.size.y = 180.0 * p
	serve_fill.position.y = 180.0 * (1.0 - p)
	serve_needle.position.y = 180.0 * (1.0 - p) - 1.0

	serve_needle.color = Color("#49d96b") if p >= 0.88 else (Color("#ffd23f") if p > 0.45 else Color("#ff6b6b"))

func serve_meter_hide() -> void :
	if serve_meter != null:
		serve_meter.visible = false

func show_speed_kmh(kmh: int, is_serve: bool) -> void :
	kmh = clampi(kmh, 0, 245)
	rs_speed_vis = true
	rs_speed_row.visible = true
	rs_speed_title.text = "SAQUE:" if is_serve else "VELOCIDAD:"
	rs_speed_val.text = "%d km/h" % kmh
	rs_panel.modulate.a = 1.0
	_update_rs_visible()
	speed_t = 2.2


func hide_speed() -> void :
	speed_t = 0.0
	rs_speed_vis = false
	if rs_speed_row != null:
		rs_speed_row.visible = false
	_update_rs_visible()


func hide_play_feedback() -> void :
	hide_popups()
	serve_meter_hide()
	set_hint("")
	if callout != null:
		callout.visible = false
		callout_t = 0.0
	if callout_panel != null:
		callout_panel.visible = false


static func glow_alpha(level: int, t: float) -> float:
	return 0.0 if level < 2 else 0.55 + 0.35 * sin(t * 7.0)


static func vignette_target(level: int) -> float:
	if level >= 3:
		return 0.36
	if level == 2:
		return 0.24
	return 0.12

var vignette: TextureRect = null
var vignette_a: = 0.0

func _ensure_vignette() -> void :
	if vignette != null:
		return
	var g: = Gradient.new()
	g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 1)])
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	var gt: = GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.05, 0.5)
	gt.width = 256
	gt.height = 256
	vignette = TextureRect.new()
	vignette.name = "Vignette"
	vignette.texture = gt
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.modulate.a = 0.0
	add_child(vignette)
	move_child(vignette, 0)

func set_score_glow(level: int) -> void :
	_glow_level = level
	if vignette_target(level) > 0.0:
		_ensure_vignette()

func _process(dt: float) -> void :
	if _perf_mode > 0:
		_perf_acc += dt
		_perf_frames += 1
		_perf_idle += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		_perf_phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		if _perf_acc >= 0.5:
			if _perf_mode >= 2:
				perf_label.text = "%d fps · %.1f ms · proc %.1f · fís %.1f" % [int(_perf_frames / _perf_acc + 0.5), _perf_acc / _perf_frames * 1000.0, _perf_idle / _perf_frames, _perf_phys / _perf_frames]
			else:
				perf_label.text = "%d fps · %.1f ms" % [int(_perf_frames / _perf_acc + 0.5), _perf_acc / _perf_frames * 1000.0]
			_perf_acc = 0.0
			_perf_frames = 0
			_perf_idle = 0.0
			_perf_phys = 0.0
	if timing_t > 0.0:
		timing_t = maxf(0.0, timing_t - dt)
		timing_panel.modulate.a = minf(1.0, timing_t / 0.2)
		timing_panel.visible = timing_t > 0.0

	_glow_t += dt
	if vignette != null:
		vignette_a = move_toward(vignette_a, vignette_target(_glow_level), dt * 0.5)
		vignette.modulate.a = vignette_a
	if score_sb != null:
		var ga: float = glow_alpha(_glow_level, _glow_t)
		if ga > 0.0:
			score_sb.border_color = Color(1.0, 0.82, 0.3, ga)
			score_sb.set_border_width_all(2)
			score_sb.bg_color = Color(0.16, 0.11, 0.03, 0.92).lerp(Color(0.10, 0.13, 0.07, 0.74), 1.0 - ga)
		else:
			score_sb.border_color = Color(1, 1, 1, 0.85)
			score_sb.set_border_width_all(2)
			score_sb.bg_color = Color(0.10, 0.13, 0.07, 0.74)
	if side_popup_t > 0.0:
		side_popup_t -= dt
		if side_popup_t <= 0.0:
			side_popup.visible = false
			if side_popup_panel != null:
				side_popup_panel.visible = false
		elif side_popup_t < 0.5:
			side_popup.modulate.a = side_popup_t / 0.5
			if side_popup_panel != null:
				side_popup_panel.modulate.a = side_popup.modulate.a
	if speed_t > 0.0:
		speed_t -= dt
		if speed_t <= 0.0:
			rs_speed_vis = false
			if rs_speed_row != null:
				rs_speed_row.visible = false
			_update_rs_visible()
	if replay_tag != null and replay_tag.visible:
		replay_t += dt
		replay_tag.modulate.a = 1.0 if fmod(replay_t, 0.9) < 0.6 else 0.35
	if point_card_t > 0.0:
		point_card_t -= dt
		if point_card != null:
			if point_card_t <= 0.0:
				point_card.visible = false
			elif point_card_t < 0.4:
				point_card.modulate.a = point_card_t / 0.4
	if big_popup_t > 0.0:
		big_popup_t -= dt
		if big_popup_t <= 0.0:
			big_popup.visible = false
			if big_popup_panel != null:
				big_popup_panel.visible = false
		elif big_popup_t < 0.35:
			big_popup.modulate.a = big_popup_t / 0.35
			if big_popup_panel != null:
				big_popup_panel.modulate.a = big_popup.modulate.a
	if callout_t > 0.0:
		callout_t -= dt
		if callout_t <= 0.0:
			callout.visible = false
			if callout_panel != null:
				callout_panel.visible = false
		elif callout_t < 0.35:
			callout.modulate.a = callout_t / 0.35
			if callout_panel != null:
				callout_panel.modulate.a = callout.modulate.a
	for p in popup_pool:
		if p.active:
			p.age += dt
			if p.age > 0.6:
				p.active = false
				p.l.visible = false
			else:
				p.l.modulate.a = 1.0 if p.age < 0.42 else (0.6 - p.age) / 0.18
				if cam:
					var sp: = cam.unproject_position(p.wp + Vector3(0, 1.5 + p.age * 0.35, 0))
					p.l.position = sp - Vector2(26, 0)

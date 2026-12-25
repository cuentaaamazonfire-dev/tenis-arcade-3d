extends Node

const DebugHarness: = preload("res://scripts/debug_harness.gd")

const DIFF_PARAMS: = [
	{"speed": 4.8, "react": 0.38, "err": 0.72, "miss": 0.22, "risk": 0.35, "attack": 0.0, "serve_lo": 42.0, "serve_hi": 46.0},
	{"speed": 6.6, "react": 0.16, "err": 0.30, "miss": 0.07, "risk": 0.6, "attack": 0.12, "serve_lo": 48.0, "serve_hi": 52.0},
	{"speed": 7.6, "react": 0.08, "err": 0.18, "miss": 0.03, "risk": 0.75, "attack": 0.22, "serve_lo": 51.0, "serve_hi": 55.0},
]
const CPU_LABELS: = ["CPU · FÁCIL", "CPU · NORMAL", "CPU · DIFÍCIL"]

var menus: GameMenus
var career: Career
var training_view: TrainingView
var tourney: = {}
var in_tourney_match: = false
var match_view: MatchView
var sfx: SoundKit
# Velo de carga (v3): la construcción del partido sigue bloqueando el
# hilo principal un rato en el primer partido; mostrar "Cargando
# partido…" y dejar que se pinte un frame antes de construirlo, para que
# el navegador no se quede en la pantalla anterior congelada.
var _loading_veil: CanvasLayer = null

func _show_loading_veil() -> void :
	if _loading_veil != null:
		_loading_veil.visible = true
		return
	_loading_veil = CanvasLayer.new()
	_loading_veil.layer = 100
	var bg: = ColorRect.new()
	bg.color = Color(0.04, 0.07, 0.12, 0.95)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_veil.add_child(bg)
	var lbl: = Label.new()
	lbl.text = "Cargando partido…"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.add_theme_font_size_override("font_size", 36)
	lbl.add_theme_color_override("font_color", Color("#f2d23c"))
	_loading_veil.add_child(lbl)
	add_child(_loading_veil)

func _hide_loading_veil() -> void :
	if _loading_veil != null:
		_loading_veil.visible = false
var last_cfg: = {"surface": "clay", "diff": 1, "sets": 1}
var in_career_match: = false
var pad_inv_x: = true
var pad_inv_y: = false
# Calidad gráfica: 0 Baja, 1 Media, 2 Alta (por defecto). Se guarda en
# user://settings.cfg y se aplica a cada partido y entrenamiento.
var quality: = 2

func _ready() -> void :
	randomize()
	_load_pad_settings()
	_load_quality()
	_register_inputs()
	var args: = OS.get_cmdline_user_args()
	var dbg: = DebugHarness.new()
	dbg.m = self
	add_child(dbg)
	if dbg.run_early(args):
		return
	sfx = SoundKit.new()
	add_child(sfx)
	career = Career.load_saved()
	menus = GameMenus.new(sfx)
	add_child(menus)
	menus.quick_match.connect(_on_quick_match)
	menus.play_career_match.connect(_on_career_match)
	menus.play_training.connect(_on_training)
	menus.play_tournament.connect(_on_tournament)
	menus.tourney_play_match.connect(_on_tourney_match)
	menus.rematch.connect(_on_rematch)
	menus.back_to_menu.connect(_to_menu)
	menus.career_deleted.connect( func():
		career = null
		_to_menu())
	menus.pad_invert.connect(_on_pad_invert)
	menus.pad_inv_x = pad_inv_x
	menus.pad_inv_y = pad_inv_y
	menus.quality_changed.connect(_on_quality_changed)
	menus.quality = quality
	menus.show_menu(career)
	dbg.run_late(args)

func _register_inputs() -> void :
	var defs: = {
		# La cámara mira desde -Z: la derecha de pantalla es -X mundo. Teclado,
		# mando (pad_inv_x) y joystick táctil comparten la misma convención.
		"move_left": [{"k": KEY_D}, {"k": KEY_RIGHT}, {"ja": 0, "av": -1.0}],
		"move_right": [{"k": KEY_A}, {"k": KEY_LEFT}, {"ja": 0, "av": 1.0}],
		"move_up": [{"k": KEY_W}, {"k": KEY_UP}, {"ja": 1, "av": -1.0}], 
		"move_down": [{"k": KEY_S}, {"k": KEY_DOWN}, {"ja": 1, "av": 1.0}], 
		"short_drive_modifier": [{"k": KEY_E}, {"jb": JOY_BUTTON_RIGHT_SHOULDER}],
		"hit": [{"k": KEY_SPACE}, {"k": KEY_J}, {"jb": JOY_BUTTON_A}], 
		"lob": [{"k": KEY_Z}, {"k": KEY_K}, {"jb": JOY_BUTTON_X}], 
		"drop": [{"k": KEY_SHIFT}, {"jb": JOY_BUTTON_B}], 
		"camera": [{"k": KEY_C}, {"jb": JOY_BUTTON_LEFT_SHOULDER}],
		"pause": [{"k": KEY_P}, {"jb": JOY_BUTTON_START}], 
		"quit": [{"k": KEY_ESCAPE}, {"jb": JOY_BUTTON_BACK}], 
		"ui_accept": [{"jb": JOY_BUTTON_A}], 
		"ui_cancel": [{"jb": JOY_BUTTON_B}], 
		"ui_up": [{"jb": JOY_BUTTON_DPAD_UP}], 
		"ui_down": [{"jb": JOY_BUTTON_DPAD_DOWN}], 
		"ui_left": [{"jb": JOY_BUTTON_DPAD_LEFT}], 
		"ui_right": [{"jb": JOY_BUTTON_DPAD_RIGHT}], 
	}
	for action in defs:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for ev in defs[action]:
			if ev.has("k"):
				var k: = InputEventKey.new()
				k.physical_keycode = ev.k
				InputMap.action_add_event(action, k)
			elif ev.has("jb"):
				var b: = InputEventJoypadButton.new()
				b.button_index = ev.jb
				InputMap.action_add_event(action, b)
			elif ev.has("ja"):
				var m: = InputEventJoypadMotion.new()
				m.axis = ev.ja
				var av: float = ev.av
				if m.axis == 0 and pad_inv_x:
					av = - av
				elif m.axis == 1 and pad_inv_y:
					av = - av
				m.axis_value = av
				InputMap.action_add_event(action, m)

func _load_pad_settings() -> void :


	pad_inv_y = false
	pad_inv_x = true
	var cfg: = ConfigFile.new()
	if cfg.load("user://padcfg.cfg") == OK:
		pad_inv_x = cfg.get_value("pad", "inv_x", true)
		pad_inv_y = cfg.get_value("pad", "inv_y", pad_inv_y)
		if int(cfg.get_value("pad", "v", 0)) < 2:
			pad_inv_x = true
			cfg.set_value("pad", "v", 2)
			cfg.set_value("pad", "inv_x", true)
			cfg.save("user://padcfg.cfg")

func _load_quality() -> void :
	quality = 2
	var cfg: = ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		quality = clampi(int(cfg.get_value("settings", "quality", 2)), 0, 2)

func _save_quality() -> void :
	var cfg: = ConfigFile.new()
	cfg.load("user://settings.cfg")
	cfg.set_value("settings", "quality", quality)
	cfg.save("user://settings.cfg")

func _on_quality_changed(idx: int) -> void :
	quality = clampi(idx, 0, 2)
	_save_quality()
	menus.quality = quality
	menus.show_menu(career)

func set_pad_invert(axis_x: bool, inverted: bool) -> void :
	if axis_x:
		pad_inv_x = inverted
	else:
		pad_inv_y = inverted
	var cfg: = ConfigFile.new()
	cfg.set_value("pad", "inv_x", pad_inv_x)
	cfg.set_value("pad", "inv_y", pad_inv_y)
	cfg.save("user://padcfg.cfg")
	for action in ["move_left", "move_right", "move_up", "move_down"]:
		for e in InputMap.action_get_events(action):
			if e is InputEventJoypadMotion:
				InputMap.action_erase_event(action, e)
	_add_joy_axes()

func _add_joy_axes() -> void :
	var axes: = {
		"move_left": [0, -1.0], 
		"move_right": [0, 1.0], 
		"move_up": [1, -1.0], 
		"move_down": [1, 1.0], 
	}
	for action in axes:
		var m: = InputEventJoypadMotion.new()
		m.axis = axes[action][0]
		var av: float = axes[action][1]
		if m.axis == 0 and pad_inv_x:
			av = - av
		elif m.axis == 1 and pad_inv_y:
			av = - av
		m.axis_value = av
		InputMap.action_add_event(action, m)

func _on_pad_invert(axis_x: bool, inverted: bool) -> void :
	set_pad_invert(axis_x, inverted)
	menus.pad_inv_x = pad_inv_x
	menus.pad_inv_y = pad_inv_y
	menus.show_menu(career)

func _start_match(cfg: Dictionary) -> void :
	var old = match_view
	if old:
		old.visible = false
	# Velo antes de construir: que se pinte un frame para que el usuario
	# vea que el partido está cargando, no la pantalla anterior congelada.
	_show_loading_veil()
	await get_tree().process_frame
	match_view = MatchView.new()
	match_view.set_meta("surface", cfg.surface)
	match_view.set_meta("cpu_look", cfg.get("cpu_look", 2))
	match_view.set_meta("my_look", cfg.get("my_look", 0))
	match_view.set_meta("my_name", cfg.get("my_name", "TÚ"))
	match_view.set_meta("cpu_label", cfg.get("cpu_label", "CPU"))
	match_view.set_meta("day", cfg.get("day", false))
	match_view.set_meta("tod", cfg.get("tod", -1))
	match_view.set_meta("quality", quality)
	match_view.setup(cfg)
	add_child(match_view)
	match_view.match_finished.connect(_on_match_finished)
	match_view.quit_to_menu.connect(_to_menu)
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		# Esperar al prewarm de efectos/sonidos (máx. 10 fotogramas):
		# si el velo se oculta antes, el primer punto compila en caliente.
		var _pw: = 0
		while not match_view.prewarm_done and _pw < 10:
			await get_tree().process_frame
			_pw += 1
		await RenderingServer.frame_post_draw
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	menus.visible = false
	_hide_loading_veil()
	if old and is_instance_valid(old):
		old.queue_free()

func _on_quick_match(surface: String, diff: int, sets: int, tod: int, style: int = 0) -> void :
	last_cfg = {"surface": surface, "diff": diff, "sets": sets, "tod": tod, "style": style}
	in_career_match = false

	var aip: Dictionary = DIFF_PARAMS[diff].duplicate()
	var style_lbl: = ""
	if style == 1:
		aip["style"] = "sv"
		aip["risk"] = minf(1.0, aip["risk"] + 0.1)
		style_lbl = " · S/V"
	elif style == 2:
		aip["style"] = "counter"
		aip["speed"] = aip["speed"] + 0.4
		aip["err"] = aip["err"] * 0.75
		aip["miss"] = aip["miss"] * 0.5
		aip["risk"] = aip["risk"] * 0.7
		style_lbl = " · CTR"
	elif style == 3:
		aip["style"] = "power"
		aip["speed"] = aip["speed"] + 0.15
		aip["err"] = aip["err"] * 1.08
		aip["risk"] = minf(1.0, aip["risk"] + 0.15)
		style_lbl = " · POT"
	_start_match({
		"surface": surface, 
		"AIP": aip, 
		"PS": {"speed": 7.0, "T": 1.0, "err": 1.0}, 
		"demo": false, 
		"career": false, 
		"cpu_name": "CPU", 
		"cpu_label": CPU_LABELS[diff] + style_lbl, 
		"cpu_look": diff + 1, 
		"sets_to_win": sets, 
		"tod": tod, 
	})

# La carrera creada en el menu no llegaba a Main si no habia guardado previo: se toma del menu.
func _sync_career() -> void :
	if menus != null and menus.career != null:
		career = menus.career

func _on_career_match() -> void :
	_sync_career()
	if career.data.tour == null:
		if not career.can_enter():
			menus.show_hub("Todavía no puedes inscribirte: revisa la semana y la energía.", false)
			return
		career.pay_tournament()
		career.start_tournament()
	var def: Dictionary = career.cal()[career.data.tour.idx]
	var opp: Dictionary = career.current_opp()
	var st: = career.standings()
	var orank: = 1
	for i in st.size():
		if st[i].n == opp.n:
			orank = i + 1
	in_career_match = true
	var sets_to_win: = 2 if (def.t == "GS" and career.data.tour.round >= 2) else 1
	_start_match({
		"surface": def.s, 
		"AIP": Career.params_for(opp.r, int(opp.get("sty", 1)), Career.pers_of(opp.n), career.data.tour.round, int(Career.TIERS[def.t].rounds), orank),
		"PS": career.player_from_stats(), 
		"demo": false, 
		"career": true, 
		"cpu_name": opp.n.split(" ")[-1], 
		"cpu_label": opp.n.split(" ")[-1] + Career.pers_suffix(Career.pers_of(opp.n)), 
		"cpu_look": abs(opp.n.hash()) % 5, 
		"my_look": 1,
		"my_name": career.data.name, 
		"sets_to_win": sets_to_win, 
		"day": def.get("d", true), 
		"tod": 0 if def.get("d", true) else 1,
	})


func _on_tournament() -> void :
	if tourney.is_empty() or tourney.get("done", false) or tourney.get("eliminated", false):
		_tourney_new()
	menus.visible = true
	menus.show_tourney(tourney)

func _tourney_new() -> void :
	var pool: = Career.POOL0.duplicate()
	pool.sort_custom( func(a, b): return a[1] > b[1])
	# Cuadro variado: cuartos de la zona baja, semis de la media y final de un top.
	var top: = pool.slice(0, 4)
	var mid: = pool.slice(4, 12)
	var low: = pool.slice(12, pool.size())
	top.shuffle()
	mid.shuffle()
	low.shuffle()
	var picks: = [low[0], mid[0], mid[1], mid[2], low[1], low[2], top[0]]
	var players: = [{"n": "TÚ", "r": 0.8}]
	for pl in picks:
		players.append({"n": pl[0], "r": pl[1], "p": Career.pers_of(pl[0])})
	var surfaces: = ["clay", "grass", "hard"]
	tourney = {
		"alive": players, 
		"round": 0, 
		"results": [], 
		"surface": surfaces[randi() % 3], 
		"day": randf() < 0.6, 
		"done": false, 
		"eliminated": false, 
		"champion": "", 
		"bracket_text": [], 
	}
	_tourney_bracket_text()

func _tourney_bracket_text() -> void :
	var lines: = []
	var alive: Array = tourney.alive
	for i in range(0, alive.size(), 2):
		var a: Dictionary = alive[i]
		var b: Dictionary = alive[i + 1]
		lines.append(a.n + "  vs  " + b.n)
	tourney.bracket_text = lines

func _on_tourney_match() -> void :
	var alive: Array = tourney.alive
	var me: = -1
	for i in alive.size():
		if alive[i].n == "TÚ":
			me = i
	if me < 0:
		return
	var opp: Dictionary = alive[me + 1] if me % 2 == 0 else alive[me - 1]
	tourney["opp"] = opp
	in_career_match = false
	in_tourney_match = true
	var last: String = opp.n.split(" ")[-1]
	_start_match({
		"surface": tourney.surface, 
		"AIP": Career.params_for(opp.r, int(opp.get("sty", 1)), String(opp.get("p", "")), tourney.round, 3, 0),
		"PS": {"speed": 7.0, "T": 1.0, "err": 1.0}, 
		"demo": false, 
		"career": false, 
		"cpu_name": last, 
		"cpu_label": last + Career.pers_suffix(String(opp.get("p", ""))), 
		"cpu_look": abs(opp.n.hash()) % 5, 
		"sets_to_win": 2 if tourney.round == 2 else 1, 
		"day": tourney.day, 
		"tod": 0 if tourney.day else 1,
	})

func _sim_cpu(a: Dictionary, b: Dictionary) -> Dictionary:
	var pa: float = a.r / (a.r + b.r)
	return a if randf() < pa else b

func _tourney_resolve(win: bool, M) -> void :
	var alive: Array = tourney.alive.duplicate()
	var rname: String = ["Cuartos", "Semifinal", "Final"][tourney.round]
	var winners: = []
	var msg: = ""
	var score: = str(M.sets[0]) + "-" + str(M.sets[1])
	for i in range(0, alive.size(), 2):
		var a: Dictionary = alive[i]
		var b: Dictionary = alive[i + 1]
		if a.n == "TÚ" or b.n == "TÚ":
			var opp: Dictionary = b if a.n == "TÚ" else a
			var w: Dictionary = a if win else b
			winners.append(w)
			var res_line: String = rname + ": TÚ " + score + " " + opp.n.split(" ")[-1]
			if not win:
				res_line = rname + ": " + opp.n.split(" ")[-1] + " " + str(M.sets[1]) + "-" + str(M.sets[0]) + " TÚ"
			tourney.results.append(res_line)
		else:
			var w2: Dictionary = _sim_cpu(a, b)
			var l2: Dictionary = b if w2 == a else a
			winners.append(w2)
			tourney.results.append(rname + ": " + w2.n + " 1-0 " + l2.n)
	if win:
		if tourney.round == 2:
			tourney.done = true
			tourney.champion = "TÚ"
			msg = "¡CAMPEÓN DEL TORNEO! Ganaste la final " + score + "."
		else:
			tourney.alive = winners
			tourney.round += 1
			_tourney_bracket_text()
			msg = "Ganaste " + score + ". Siguiente: " + ("la FINAL" if tourney.round == 2 else "las semifinales") + "."
	else:

		var rest: = winners
		var r: int = tourney.round + 1
		while rest.size() > 1:
			var nw: = []
			var rname2: String = ["Cuartos", "Semifinal", "Final"][r]
			for i in range(0, rest.size(), 2):
				var w3: Dictionary = _sim_cpu(rest[i], rest[i + 1])
				var l3: Dictionary = rest[i + 1] if w3 == rest[i] else rest[i]
				nw.append(w3)
				tourney.results.append(rname2 + ": " + w3.n + " 1-0 " + l3.n)
			rest = nw
			r += 1
		tourney.done = true
		tourney.eliminated = true
		tourney.champion = rest[0].n
		msg = "Caíste " + score + " en " + rname.to_lower() + ". El torneo siguió sin ti y el campeón fue " + tourney.champion + "."
	menus.show_tourney(tourney, msg)

func _on_training() -> void :
	_sync_career()
	# Sin carrera guardada (p. ej. desde Minijuegos en una primera sesión),
	# el entrenamiento no depende del calendario: usa la última superficie
	# de exhibición, o arcilla por defecto. Antes esto hacía `return` en
	# silencio y los botones de Minijuegos parecían no hacer nada.
	var surf: String = str(last_cfg.get("surface", "clay"))
	if career != null:
		var tidx: int = int(career.data.tour.idx) if career.data.tour != null else int(career.data.tIdx)
		tidx = clampi(tidx, 0, career.cal().size() - 1)
		surf = career.cal()[tidx].s
	training_view = TrainingView.new()
	training_view.setup({"surface": surf, "look": 1, "mode": menus.training_mode, "quality": quality})
	add_child(training_view)
	training_view.quit_to_menu.connect(_on_training_quit)
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	menus.visible = false

func _on_training_quit() -> void :
	var sc: = 0
	var tot: = 0
	var finished: = false
	if training_view:
		finished = training_view.phase == 3
		sc = training_view.score
		tot = training_view.total_cans
		training_view.queue_free()
		training_view = null
	var what: String = "dianas" if menus.training_mode == "targets" else "latas"
	var kind: String = "precisión" if menus.training_mode == "targets" else "saque"
	var msg: = "Entrenamiento de " + kind + ": " + str(sc) + "/" + str(tot) + " " + what + "."
	menus.visible = true
	if menus.training_from == "games":
		menus.training_from = "career"
		menus.show_games(msg)
		return
	if career != null:
		if not finished:
			msg += " Entrenamiento sin terminar: no cuenta como semana."
		else:
			var good: bool = sc >= maxi(3, tot - 1)
			career.train_week(good)
			msg += " Semana de entrenamiento: -" + str(Career.TRAIN_COST) + " energía, sube la forma."
			if good:
				career.data.free += 1
				career.save()
				msg += " ¡Ganas +1 punto de mejora!"
	menus.show_hub(msg, true)

func _on_rematch() -> void :
	_on_quick_match(last_cfg.surface, last_cfg.diff, last_cfg.sets, last_cfg.get("tod", 0), last_cfg.get("style", 0))

func _on_match_finished(win: bool) -> void :
	var M = match_view.sim.M
	var cpu_label: String = match_view.get_meta("cpu_label")
	if in_tourney_match:
		in_tourney_match = false
		match_view.visible = false
		match_view.queue_free()
		match_view = null
		menus.visible = true
		_tourney_resolve(win, M)
		return
	var res: = {}
	if in_career_match:
		res = career.on_career_end(win)
	var mstats: Array = match_view.sim.stats
	var rally_max: int = match_view.rally_best
	match_view.visible = false
	match_view.queue_free()
	match_view = null
	menus.visible = true
	menus.show_over(win, M.sets[0], M.sets[1], cpu_label, res, in_career_match, mstats, rally_max)

func _to_menu() -> void :
	if match_view:
		match_view.visible = false
		match_view.queue_free()
		match_view = null
	in_career_match = false
	menus.visible = true
	menus.pad_inv_x = pad_inv_x
	menus.pad_inv_y = pad_inv_y
	menus.show_menu(career)

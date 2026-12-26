class_name HUD
extends CanvasLayer

## Large, thumb-friendly mobile-first HUD for PrismGrid 3D (720×1280 portrait base).
## - Row 1 (Top Header, 84px): [‹] [Lvl 01/20] [›] ...spacer... [Hint 3] [Undo] [Reset] [Menu]
## - Row 2 (Telemetry Strip, 44px): crisp high-contrast block/move/cap/yell status
## - Row 3 (Auto-hide feedback / yell / hint-executed / invalid-action banner)
## - Bottom-Left: Large 216×216 Move D-Pad with Next Block button
## - Bottom-Right: Large 208×208 Circular RotateJoystick (drag or tap Y/X/Z; disables X/Z on Bridge Plates)

var camera_rig: CameraRig

var _top_bar: PanelContainer
var _strip: PanelContainer
var _move_bg: PanelContainer
var _title_btn: Button
var _telemetry_lbl: Label
var _hint_btn: Button
var _undo_btn: Button
var _menu_btn: Button
var _banner_panel: PanelContainer
var _banner_lbl: Label
var _tutorial_panel: PanelContainer
var _tutorial_lbl: Label
var _home_overlay: Control
var _home_rank_lbl: Label
var _home_play_btn: Button
var _modal_layer: Control
var _rot_joy: RotateJoystick
var _hover_feedback: Dictionary = {}
var _toast_msg: String = ""
var _toast_timer: float = 0.0
var _is_home_open: bool = true
var _exit_confirm_open: bool = false


func _ready() -> void:
	_build_hud()
	_build_home_overlay()
	_modal_layer = Control.new()
	_modal_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_modal_layer)
	call_deferred("_apply_safe_area_insets")
	get_viewport().size_changed.connect(_apply_safe_area_insets)
	GameState.state_changed.connect(refresh)
	GameState.level_loaded.connect(func(_lvl): close_modals(); refresh())
	GameState.level_cleared.connect(_on_level_cleared_ui)
	GameState.out_of_moves_triggered.connect(_show_out_of_moves_modal)
	GameState.invalid_action.connect(_on_invalid_action)
	_show_home_screen()
	refresh()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_msg = ""
			_update_banner()


func _on_invalid_action(msg: String) -> void:
	_toast_msg = msg
	_toast_timer = 2.6
	_update_banner()


func _make_style(bg: Color, border: Color, radius: int = 12, bw: int = 2, pad_x: int = 14, pad_y: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


func _mk_btn(txt: String, on_press: Callable, bg := Color("#1e293b"), border := Color("#475569"), fg := Color("#f8fafc"), font_sz: int = 22) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = false
	b.custom_minimum_size = Vector2(56, 56)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_font_size_override("font_size", font_sz)
	b.add_theme_stylebox_override("normal", _make_style(bg, border, 12, 2, 14, 8))
	b.add_theme_stylebox_override("hover", _make_style(bg.lightened(0.12), border.lightened(0.2), 12, 2, 14, 8))
	b.add_theme_stylebox_override("pressed", _make_style(bg.darkened(0.12), border, 12, 2, 14, 8))
	b.add_theme_stylebox_override("disabled", _make_style(Color("#0f172a"), Color("#1e293b"), 12, 2, 14, 8))
	b.add_theme_color_override("font_disabled_color", Color("#475569"))
	b.pressed.connect(on_press)
	return b


func _build_hud() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Row 1: Bold, zero-overlap top header bar (84px tall — big readable phone targets!)
	_top_bar = PanelContainer.new()
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_bottom = 84
	_top_bar.add_theme_stylebox_override("panel", _make_style(Color(0.035, 0.05, 0.086, 0.96), Color("#1e293b"), 0, 2, 12, 10))
	root.add_child(_top_bar)

	var hbox := HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override("separation", 8)
	_top_bar.add_child(hbox)

	# Left cluster: Level selector with big prev/next
	var prev_b := _mk_btn("‹", func(): GameState.prev_level(), Color("#1e293b"), Color("#475569"), Color.WHITE, 28)
	prev_b.custom_minimum_size = Vector2(54, 60)
	hbox.add_child(prev_b)

	_title_btn = _mk_btn("01/20", func(): _open_level_drawer("campaign"), Color("#0c4a6e"), Color("#38bdf8"), Color("#bae6fd"), 22)
	_title_btn.custom_minimum_size = Vector2(110, 60)
	hbox.add_child(_title_btn)

	var next_b := _mk_btn("›", func(): GameState.next_level(), Color("#1e293b"), Color("#475569"), Color.WHITE, 28)
	next_b.custom_minimum_size = Vector2(54, 60)
	hbox.add_child(next_b)

	# Expanding spacer prevents collisions
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(spacer)

	# Right cluster: 4 crisp oversized primary buttons
	_hint_btn = _mk_btn("Hint 3", func(): GameState.request_blueprint_hint(), Color("#083344"), Color("#06b6d4"), Color("#a5f3fc"), 20)
	_hint_btn.custom_minimum_size = Vector2(98, 60)
	hbox.add_child(_hint_btn)

	_undo_btn = _mk_btn("Undo", func(): GameState.undo(), Color("#1e293b"), Color("#475569"), Color("#bae6fd"), 20)
	_undo_btn.custom_minimum_size = Vector2(88, 60)
	hbox.add_child(_undo_btn)

	var rst_b := _mk_btn("↺", func(): GameState.reset_level(), Color("#38bdf8"), Color("#7dd3fc"), Color("#090d16"), 28)
	rst_b.custom_minimum_size = Vector2(62, 60)
	hbox.add_child(rst_b)

	_menu_btn = _mk_btn("☰", _open_tools_menu, Color("#1e293b"), Color("#64748b"), Color.WHITE, 26)
	_menu_btn.custom_minimum_size = Vector2(62, 60)
	hbox.add_child(_menu_btn)

	# Row 2: High-contrast telemetry strip directly below header (44px tall)
	_strip = PanelContainer.new()
	_strip.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_strip.offset_top = 84
	_strip.offset_bottom = 128
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_theme_stylebox_override("panel", _make_style(Color(0.035, 0.05, 0.086, 0.88), Color("#1e293b"), 0, 1, 12, 5))
	root.add_child(_strip)

	_telemetry_lbl = Label.new()
	_telemetry_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_telemetry_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_telemetry_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_telemetry_lbl.clip_text = true
	_telemetry_lbl.add_theme_font_size_override("font_size", 18)
	_telemetry_lbl.add_theme_color_override("font_color", Color("#e2e8f0"))
	_strip.add_child(_telemetry_lbl)

	# Row 3: Full-width horizontal feedback / yell alert / hint / invalid-action banner
	_banner_panel = PanelContainer.new()
	_banner_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_banner_panel.offset_left = 20
	_banner_panel.offset_right = -20
	_banner_panel.offset_top = 136
	_banner_panel.visible = false
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_banner_panel)

	_banner_lbl = Label.new()
	_banner_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner_lbl.add_theme_font_size_override("font_size", 20)
	_banner_panel.add_child(_banner_lbl)

	# Row 4: Compact Interactive Level 01 Guided Tutorial card (dismissible via Skip or beating L01)
	_tutorial_panel = PanelContainer.new()
	_tutorial_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_tutorial_panel.offset_left = 20
	_tutorial_panel.offset_right = -20
	_tutorial_panel.offset_top = -346
	_tutorial_panel.offset_bottom = -258
	_tutorial_panel.visible = false
	_tutorial_panel.add_theme_stylebox_override("panel", _make_style(Color(0.03, 0.16, 0.24, 0.94), Color("#38bdf8"), 16, 2, 16, 10))
	root.add_child(_tutorial_panel)

	var tut_row := HBoxContainer.new()
	tut_row.add_theme_constant_override("separation", 10)
	_tutorial_panel.add_child(tut_row)
	_tutorial_lbl = Label.new()
	_tutorial_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tutorial_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tutorial_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tutorial_lbl.add_theme_font_size_override("font_size", 19)
	_tutorial_lbl.add_theme_color_override("font_color", Color("#e0f2fe"))
	tut_row.add_child(_tutorial_lbl)
	var skip_btn := _mk_btn("Skip", func(): ProgressStore.mark_tutorial_completed(); _update_tutorial_card(), Color("#1e293b"), Color("#475569"), Color("#bae6fd"), 17)
	skip_btn.custom_minimum_size = Vector2(72, 48)
	tut_row.add_child(skip_btn)

	# Bottom-Left Large Circular-Style Move D-Pad (216×216)
	_move_bg = PanelContainer.new()
	_move_bg.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_move_bg.offset_left = 22
	_move_bg.offset_top = -242
	_move_bg.offset_right = 238
	_move_bg.offset_bottom = -26
	_move_bg.add_theme_stylebox_override("panel", _make_style(Color(0.035, 0.055, 0.10, 0.86), Color("#34d399"), 108, 3, 14, 14))
	root.add_child(_move_bg)

	var move_box := GridContainer.new()
	move_box.columns = 3
	move_box.add_theme_constant_override("h_separation", 6)
	move_box.add_theme_constant_override("v_separation", 6)
	_move_bg.add_child(move_box)

	var pad_btn := func(txt: String, cb: Callable, bg: Color, bd: Color, fg: Color, fsz: int) -> Button:
		var b := _mk_btn(txt, cb, bg, bd, fg, fsz)
		b.custom_minimum_size = Vector2(58, 58)
		b.add_theme_stylebox_override("normal", _make_style(bg, bd, 29, 2, 4, 4))
		b.add_theme_stylebox_override("hover", _make_style(bg.lightened(0.12), bd.lightened(0.2), 29, 2, 4, 4))
		b.add_theme_stylebox_override("pressed", _make_style(bg.darkened(0.12), bd, 29, 2, 4, 4))
		return b

	move_box.add_child(Control.new())
	move_box.add_child(pad_btn.call("↑", func(): GameState.nudge_selected(Vector3i(0, 0, -1)), Color("#064e3b"), Color("#34d399"), Color.WHITE, 28))
	move_box.add_child(Control.new())
	move_box.add_child(pad_btn.call("←", func(): GameState.nudge_selected(Vector3i(-1, 0, 0)), Color("#064e3b"), Color("#34d399"), Color.WHITE, 28))
	move_box.add_child(pad_btn.call("•", func(): GameState.cycle_selected_piece(), Color("#0f172a"), Color("#64748b"), Color("#bae6fd"), 26))
	move_box.add_child(pad_btn.call("→", func(): GameState.nudge_selected(Vector3i(1, 0, 0)), Color("#064e3b"), Color("#34d399"), Color.WHITE, 28))
	move_box.add_child(Control.new())
	move_box.add_child(pad_btn.call("↓", func(): GameState.nudge_selected(Vector3i(0, 0, 1)), Color("#064e3b"), Color("#34d399"), Color.WHITE, 28))
	move_box.add_child(Control.new())

	# Bottom-Right Large Circular Rotate Joystick Control (208×208)
	_rot_joy = RotateJoystick.new()
	_rot_joy.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_rot_joy.offset_left = -230
	_rot_joy.offset_top = -238
	_rot_joy.offset_right = -22
	_rot_joy.offset_bottom = -30
	_rot_joy.rotate_axis_requested.connect(func(axis: String): GameState.rotate_selected_piece(axis))
	root.add_child(_rot_joy)


func set_hover_feedback(fb: Dictionary) -> void:
	_hover_feedback = fb
	_update_banner()


func refresh() -> void:
	if GameState.active_level.is_empty():
		return
	var ws := GameState.win_status
	var lvl_num := str(GameState.active_level.get("number", "01"))
	_title_btn.text = "DAY" if GameState.is_daily_mode else "%s/%d" % [lvl_num, LevelRepository.levels.size()]

	var sun_cfg := LevelRepository.get_sun_preset_config(GameState.sun_preset)
	var sun_short := str(sun_cfg.get("shortLabel", "Noon"))
	var angry := int(ws.get("angry_balconies_count", 0))
	var happy := int(ws.get("happy_balconies_count", 0))
	var total_b := GameState.window_coordinates.size()
	var bal_str := ("%d YELL!" % angry) if angry > 0 else ("%d/%d OK" % [happy, total_b])

	var specials: Array[String] = []
	var blanks_l := int(ws.get("blank_blocks_in_staging", 0))
	var bridges_l := int(ws.get("bridge_plates_in_staging", 0))
	var mirrors_l := int(ws.get("mirrors_in_staging", 0))
	if blanks_l > 0: specials.append("Blk:%d" % blanks_l)
	if bridges_l > 0: specials.append("Brg:%d" % bridges_l)
	if mirrors_l > 0: specials.append("Mir:%d" % mirrors_l)
	var spec_txt := ("  ·  " + " ".join(specials)) if specials.size() > 0 else ""

	_telemetry_lbl.text = "%d/%d  ·  M %d/%d  ·  %dF  ·  %s  ·  %s%s" % [
		int(ws.get("placed_pieces_count", 0)),
		int(ws.get("total_pieces", 0)),
		GameState.moves_count,
		GameState.max_moves,
		GameState.max_height,
		sun_short,
		bal_str,
		spec_txt,
	]

	_hint_btn.text = "Hint %d" % GameState.hints_remaining
	_hint_btn.disabled = GameState.hints_remaining <= 0 or GameState.has_won or GameState.is_crane_animating
	_undo_btn.disabled = GameState.history.is_empty()

	if _rot_joy:
		var sel := GameState.get_piece(GameState.selected_piece_id)
		_rot_joy.has_selection = not sel.is_empty()
		_rot_joy.is_bridge_selected = (not sel.is_empty()) and PuzzleRules.is_bridge_plate(str(sel.get("shape", "")))

	_update_banner()
	_update_tutorial_card()
	if _home_rank_lbl:
		var rk := ProgressStore.get_architect_rank()
		_home_rank_lbl.text = "%s  ·  %d★  ·  Streak %dd" % [
			rk["title"], ProgressStore.get_total_earned_stars(), int(ProgressStore.daily_progress.get("current_streak", 0))
		]


func _apply_safe_area_insets() -> void:
	if _top_bar == null or not is_inside_tree():
		return
	var top_in := 0.0
	var bot_in := 0.0
	if OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
		var win_sz := Vector2(DisplayServer.window_get_size())
		var vp := get_viewport()
		var vp_sz := vp.get_visible_rect().size if vp else Vector2.ZERO
		var safe := DisplayServer.get_display_safe_area()
		if win_sz.y > 100.0 and vp_sz.y > 100.0 and safe.size.y > 0:
			var sy := vp_sz.y / win_sz.y
			top_in = clampf(float(safe.position.y) * sy, 0.0, 110.0)
			bot_in = clampf(maxf(0.0, win_sz.y - float(safe.end.y)) * sy, 0.0, 96.0)
	_top_bar.offset_top = top_in
	_top_bar.offset_bottom = top_in + 84.0
	_strip.offset_top = top_in + 84.0
	_strip.offset_bottom = top_in + 128.0
	_banner_panel.offset_top = top_in + 136.0
	_move_bg.offset_top = -242.0 - bot_in
	_move_bg.offset_bottom = -26.0 - bot_in
	_rot_joy.offset_top = -238.0 - bot_in
	_rot_joy.offset_bottom = -30.0 - bot_in
	_tutorial_panel.offset_top = -346.0 - bot_in
	_tutorial_panel.offset_bottom = -258.0 - bot_in


func _build_home_overlay() -> void:
	_home_overlay = Control.new()
	_home_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_home_overlay)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.05, 0.11, 0.52)
	_home_overlay.add_child(bg)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home_overlay.add_child(cc)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(560, 0)
	card.add_theme_stylebox_override("panel", _make_style(Color(0.04, 0.07, 0.13, 0.90), Color("#38bdf8"), 28, 3, 34, 34))
	cc.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	card.add_child(vb)

	var title := Label.new()
	title.text = "PRISMGRID 3D"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_color_override("font_color", Color("#f8fafc"))
	vb.add_child(title)

	var sub := Label.new()
	sub.text = "Right-to-Light Architectural Puzzle"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 21)
	sub.add_theme_color_override("font_color", Color("#7dd3fc"))
	vb.add_child(sub)

	_home_rank_lbl = Label.new()
	_home_rank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_home_rank_lbl.add_theme_font_size_override("font_size", 19)
	_home_rank_lbl.add_theme_color_override("font_color", Color("#fde68a"))
	vb.add_child(_home_rank_lbl)

	_home_play_btn = _mk_btn("PLAY", func():
		var next_id := ProgressStore.get_first_incomplete_level_id()
		if next_id != "" and next_id != GameState.active_level_id:
			GameState.load_level_by_id(next_id)
		_hide_home_screen()
	, Color("#0284c7"), Color("#7dd3fc"), Color.WHITE, 28)
	_home_play_btn.custom_minimum_size = Vector2(0, 76)
	vb.add_child(_home_play_btn)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	var b_lvl := _mk_btn("LEVELS", func(): _hide_home_screen(); _open_level_drawer("campaign"), Color("#1e293b"), Color("#475569"), Color.WHITE, 22)
	var b_day := _mk_btn("DAILY", func(): _hide_home_screen(); GameState.load_daily_challenge(LevelRepository.get_today_date_key()), Color("#78350f"), Color("#fbbf24"), Color("#fef3c7"), 22)
	var b_set := _mk_btn("SETTINGS", func(): _open_settings_modal(), Color("#1e293b"), Color("#475569"), Color.WHITE, 22)
	for b in [b_lvl, b_day, b_set]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 66)
		row.add_child(b)

	var ver := Label.new()
	ver.text = "v1.0.0  ·  100% Offline  ·  40 Precision Levels"
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_font_size_override("font_size", 16)
	ver.add_theme_color_override("font_color", Color("#94a3b8"))
	vb.add_child(ver)


func _show_home_screen() -> void:
	_is_home_open = true
	if _home_overlay:
		_home_overlay.visible = true
	if _home_play_btn:
		_home_play_btn.text = "PLAY" if ProgressStore.level_progress.is_empty() else "CONTINUE"
	_update_tutorial_card()
	_update_banner()


func _hide_home_screen() -> void:
	_is_home_open = false
	if _home_overlay:
		_home_overlay.visible = false
	_update_tutorial_card()
	_update_banner()


func _update_tutorial_card() -> void:
	if _tutorial_panel == null:
		return
	var show_tut := (
		not _is_home_open
		and not ProgressStore.tutorial_completed
		and GameState.active_level_id == "lvl-01"
		and not GameState.has_won
	)
	_tutorial_panel.visible = show_tut
	if not show_tut:
		return
	if GameState.selected_piece_id == "" and GameState.moves_count == 0:
		_tutorial_lbl.text = "1/3  Tap a glowing block — the crane will lift it up!"
	elif GameState.selected_piece_id != "" and GameState.moves_count == 0:
		_tutorial_lbl.text = "2/3  Tap a sunlit pad to drop it, or drag the right joystick to rotate!"
	else:
		_tutorial_lbl.text = "3/3  Stop yelling balconies! Blank frames let sun pass straight through."


func _on_level_cleared_ui(summary: Dictionary) -> void:
	if GameState.active_level_id == "lvl-01":
		ProgressStore.mark_tutorial_completed()
	_update_tutorial_card()
	_show_level_complete_modal(summary)


func handle_back_pressed() -> bool:
	if _modal_layer.get_child_count() > 0:
		_exit_confirm_open = false
		close_modals()
		return true
	if GameState.selected_piece_id != "" and not _is_home_open:
		GameState.select_piece("")
		return true
	if not _is_home_open:
		_show_home_screen()
		return true
	if not _exit_confirm_open:
		_exit_confirm_open = true
		var vb := _create_modal_card("Exit PrismGrid 3D?", Color("#64748b"), 520)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		vb.add_child(row)
		var b_stay := _mk_btn("Stay", func(): _exit_confirm_open = false; close_modals(), Color("#0284c7"), Color("#7dd3fc"), Color.WHITE, 22)
		var b_quit := _mk_btn("Exit", func(): get_tree().quit(), Color("#7f1d1d"), Color("#ef4444"), Color.WHITE, 22)
		b_stay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_quit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b_stay)
		row.add_child(b_quit)
		return true
	return false


func _update_banner() -> void:
	if _is_home_open:
		_banner_panel.visible = false
		return
	if _toast_msg != "":
		_show_banner(_toast_msg, Color("#450a0a"), Color("#f59e0b"), Color("#fef3c7"))
	elif not GameState.active_hint.is_empty():
		_show_banner(str(GameState.active_hint.get("reason", "")), Color("#083344"), Color("#22d3ee"), Color("#cffafe"))
	elif not _hover_feedback.is_empty():
		var kind := str(_hover_feedback.get("kind", "safe"))
		var bg := Color("#450a0a") if kind == "danger" else Color("#083344") if kind == "cool" else Color("#422006") if kind == "blank" else Color("#052e16")
		var bd := Color("#ef4444") if kind == "danger" else Color("#22d3ee") if kind == "cool" else Color("#fbbf24") if kind == "blank" else Color("#10b981")
		_show_banner(str(_hover_feedback.get("message", "")), bg, bd, Color.WHITE)
	elif int(GameState.win_status.get("angry_balconies_count", 0)) > 0 and GameState.moves_count > 0:
		var n := int(GameState.win_status.get("angry_balconies_count", 0))
		_show_banner("%d %s yelling — clear their sun ray!" % [n, "balcony is" if n == 1 else "balconies are"], Color("#450a0a"), Color("#ef4444"), Color("#fee2e2"))
	else:
		_banner_panel.visible = false


func _show_banner(text: String, bg: Color, border: Color, fg: Color) -> void:
	_banner_lbl.text = text
	_banner_lbl.add_theme_color_override("font_color", fg)
	_banner_panel.add_theme_stylebox_override("panel", _make_style(Color(bg.r, bg.g, bg.b, 0.95), border, 14, 2, 18, 10))
	_banner_panel.visible = true


func close_modals() -> void:
	_exit_confirm_open = false
	for c in _modal_layer.get_children():
		c.queue_free()
	_modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _create_modal_card(title: String, border := Color("#475569"), max_w := 640) -> VBoxContainer:
	close_modals()
	_modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0, 0, 0, 0.72)
	_modal_layer.add_child(dimmer)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.add_child(cc)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(float(max_w), 660.0), 0)
	panel.add_theme_stylebox_override("panel", _make_style(Color("#0f172a"), border, 20, 2, 22, 20))
	cc.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var t_lbl := Label.new()
	t_lbl.text = title
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.add_theme_font_size_override("font_size", 26)
	t_lbl.add_theme_color_override("font_color", Color.WHITE)
	hdr.add_child(t_lbl)
	hdr.add_child(_mk_btn("Close", close_modals, Color("#1e293b"), Color("#475569"), Color.WHITE, 20))
	return vb


func _open_tools_menu() -> void:
	var vb := _create_modal_card("Site Tools & View", Color("#64748b"), 600)
	var ws := GameState.win_status
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	vb.add_child(grid)

	var b_home := _mk_btn("Home", func(): close_modals(); _show_home_screen(), Color("#0c4a6e"), Color("#38bdf8"), Color.WHITE, 22)
	var b_settings := _mk_btn("Settings & Audio", _open_settings_modal, Color("#064e3b"), Color("#10b981"), Color.WHITE, 22)
	var b_blank := _mk_btn("Blank (B): %d" % int(ws.get("blank_blocks_in_staging", 0)), func(): GameState.select_next_tool_by_shape("pipe-frame"); close_modals(), Color("#1e293b"), Color("#fbbf24"), Color("#fde68a"), 22)
	var b_bridge := _mk_btn("Bridge: %d" % int(ws.get("bridge_plates_in_staging", 0)), func(): GameState.select_next_tool_by_shape("bridge-plate"); close_modals(), Color("#1e293b"), Color("#f97316"), Color("#fed7aa"), 22)
	var b_mirror := _mk_btn("Mirror: %d" % int(ws.get("mirrors_in_staging", 0)), func(): GameState.select_next_tool_by_shape("mirror-block"); close_modals(), Color("#1e293b"), Color("#facc15"), Color("#fef08a"), 22)
	var b_rays := _mk_btn("Rays (V): %s" % ("ON" if GameState.show_sun_rays else "OFF"), func(): GameState.toggle_sun_rays(); _open_tools_menu(), Color("#78350f") if GameState.show_sun_rays else Color("#1e293b"), Color("#fbbf24"), Color.WHITE, 22)
	var b_cam := _mk_btn("Camera (G)", func(): if camera_rig: camera_rig.cycle_preset(); close_modals(), Color("#1e293b"), Color("#475569"), Color.WHITE, 22)
	var b_audio := _mk_btn("Mute (M): %s" % ("ON" if SoundManager.is_muted else "OFF"), func(): SoundManager.toggle_mute(); refresh(); _open_tools_menu(), Color("#7f1d1d") if SoundManager.is_muted else Color("#1e293b"), Color("#10b981"), Color.WHITE, 22)
	var b_levels := _mk_btn("Levels / Daily", func(): _open_level_drawer("campaign"), Color("#0c4a6e"), Color("#38bdf8"), Color.WHITE, 22)
	var b_rules := _mk_btn("Field Manual (?)", _show_field_manual, Color("#1e293b"), Color("#475569"), Color.WHITE, 22)

	for btn in [b_home, b_settings, b_blank, b_bridge, b_mirror, b_rays, b_cam, b_audio, b_levels, b_rules]:
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 64)
		grid.add_child(btn)


func _open_settings_modal() -> void:
	var vb := _create_modal_card("Settings & Audio", Color("#10b981"), 600)
	var sfx_on := bool(ProgressStore.audio_mix.get("crane_sfx_enabled", true))
	var voice_on := bool(ProgressStore.audio_mix.get("voice_enabled", true))
	var amb_on := bool(ProgressStore.audio_mix.get("ambient_enabled", true))
	var hap_on := ProgressStore.haptics_enabled

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	vb.add_child(grid)

	var b_sfx := _mk_btn(
		"Crane & UI SFX: %s" % ("ON" if sfx_on else "OFF"),
		func(): ProgressStore.toggle_audio_channel("crane_sfx_enabled"); _open_settings_modal(),
		Color("#064e3b") if sfx_on else Color("#1e293b"), Color("#10b981") if sfx_on else Color("#475569"), Color.WHITE, 20
	)
	var b_voice := _mk_btn(
		"Balcony Voices: %s" % ("ON" if voice_on else "OFF"),
		func(): ProgressStore.toggle_audio_channel("voice_enabled"); _open_settings_modal(),
		Color("#064e3b") if voice_on else Color("#1e293b"), Color("#10b981") if voice_on else Color("#475569"), Color.WHITE, 20
	)
	var b_amb := _mk_btn(
		"City Ambience: %s" % ("ON" if amb_on else "OFF"),
		func(): ProgressStore.toggle_audio_channel("ambient_enabled"); _open_settings_modal(),
		Color("#064e3b") if amb_on else Color("#1e293b"), Color("#10b981") if amb_on else Color("#475569"), Color.WHITE, 20
	)
	var b_hap := _mk_btn(
		"Haptics: %s" % ("ON" if hap_on else "OFF"),
		func(): ProgressStore.toggle_haptics(); _open_settings_modal(),
		Color("#064e3b") if hap_on else Color("#1e293b"), Color("#10b981") if hap_on else Color("#475569"), Color.WHITE, 20
	)
	for btn in [b_sfx, b_voice, b_amb, b_hap]:
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 64)
		grid.add_child(btn)

	var spd_lbl := Label.new()
	spd_lbl.text = "Crane Speed"
	spd_lbl.add_theme_font_size_override("font_size", 20)
	spd_lbl.add_theme_color_override("font_color", Color("#cbd5e1"))
	vb.add_child(spd_lbl)

	var spd_row := HBoxContainer.new()
	spd_row.add_theme_constant_override("separation", 10)
	vb.add_child(spd_row)
	for m in ["cinematic", "brisk", "express"]:
		var mode_name: String = str(m)
		var active: bool = ProgressStore.crane_speed_mode == mode_name
		var sb := _mk_btn(
			mode_name.capitalize(),
			func(): ProgressStore.set_crane_speed(mode_name); _open_settings_modal(),
			Color("#78350f") if active else Color("#1e293b"),
			Color("#fbbf24") if active else Color("#475569"),
			Color.WHITE, 20
		)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 58)
		spd_row.add_child(sb)

	var b_tut := _mk_btn(
		"Reset Level 01 Tutorial",
		func(): ProgressStore.reset_tutorial(); refresh(); _open_settings_modal(),
		Color("#0c4a6e"), Color("#38bdf8"), Color("#bae6fd"), 20
	)
	b_tut.custom_minimum_size = Vector2(0, 58)
	vb.add_child(b_tut)

	var priv := Label.new()
	priv.text = "100% offline — no ads, no tracking, progress saved locally."
	priv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	priv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	priv.add_theme_font_size_override("font_size", 16)
	priv.add_theme_color_override("font_color", Color("#94a3b8"))
	vb.add_child(priv)


func _open_level_drawer(tab: String) -> void:
	var rank := ProgressStore.get_architect_rank()
	var vb := _create_modal_card("%s (%d★)" % [rank["title"], ProgressStore.get_total_earned_stars()], Color("#38bdf8"), 660)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	vb.add_child(tabs)
	for td in [["campaign", "Levels", "#0c4a6e"], ["daily", "Daily", "#78350f"], ["studio", "Studio", "#064e3b"], ["trophies", "Badges", "#713f12"]]:
		var tb := _mk_btn(td[1], func(): _open_level_drawer(td[0]), Color(td[2]) if tab == td[0] else Color("#1e293b"), Color("#475569"), Color.WHITE, 20)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(tb)

	if tab == "campaign":
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size = Vector2(0, 480)
		vb.add_child(scroll)
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		scroll.add_child(grid)
		for lvl in LevelRepository.levels:
			var lid := str(lvl["id"])
			var rec: Dictionary = ProgressStore.level_progress.get(lid, {})
			var st := int(rec.get("best_stars", 0))
			var btn := _mk_btn(
				"LVL %s\n%s · %dF" % [lvl["number"], "★".repeat(st) + "☆".repeat(3 - st), int(lvl["max_height"])],
				func(): GameState.load_level_by_id(lid); close_modals(),
				Color("#0c4a6e") if lid == GameState.active_level_id else Color("#1e293b"),
				Color("#38bdf8") if lid == GameState.active_level_id else Color("#475569"),
				Color.WHITE,
				20
			)
			btn.custom_minimum_size = Vector2(188, 76)
			grid.add_child(btn)
	elif tab == "daily":
		var dk := LevelRepository.get_today_date_key()
		var lbl := Label.new()
		lbl.text = "Daily Architect Challenge (%s)\nStreak: %dd · Best: %dd" % [
			dk, int(ProgressStore.daily_progress.get("current_streak", 0)), int(ProgressStore.daily_progress.get("best_streak", 0))
		]
		lbl.add_theme_font_size_override("font_size", 22)
		lbl.add_theme_color_override("font_color", Color("#fde68a"))
		vb.add_child(lbl)
		vb.add_child(_mk_btn("Play Today's Challenge", func(): GameState.load_daily_challenge(dk); close_modals(), Color("#f59e0b"), Color("#fde68a"), Color("#090d16"), 22))
	elif tab == "studio":
		var sl := Label.new()
		sl.text = "Crane Speed: %s" % ProgressStore.crane_speed_mode.to_upper()
		sl.add_theme_font_size_override("font_size", 22)
		vb.add_child(sl)
		var spd := HBoxContainer.new()
		spd.add_theme_constant_override("separation", 10)
		vb.add_child(spd)
		for m in ["cinematic", "brisk", "express"]:
			var sb := _mk_btn(m.capitalize(), func(): ProgressStore.set_crane_speed(m); _open_level_drawer("studio"), Color("#78350f") if ProgressStore.crane_speed_mode == m else Color("#1e293b"), Color("#475569"), Color.WHITE, 20)
			sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			spd.add_child(sb)
		var tl := Label.new()
		tl.text = "Tower Themes (Career: %d)" % ProgressStore.get_career_star_points()
		tl.add_theme_font_size_override("font_size", 22)
		vb.add_child(tl)
		var th_grid := GridContainer.new()
		th_grid.columns = 3
		th_grid.add_theme_constant_override("h_separation", 8)
		th_grid.add_theme_constant_override("v_separation", 8)
		vb.add_child(th_grid)
		for tid in ["cyan", "quartz", "emerald", "amber", "obsidian"]:
			var cfg: Dictionary = LevelRepository.glass_themes.get(tid, {})
			var req := int(cfg.get("unlockStars", 0))
			th_grid.add_child(_mk_btn("%s (%d)" % [tid.capitalize(), req], func(): ProgressStore.set_theme(tid); GameState.state_changed.emit(); _open_level_drawer("studio"), Color("#0c4a6e") if ProgressStore.selected_theme == tid else Color("#1e293b"), Color("#475569"), Color.WHITE, 19))
	else:
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size = Vector2(0, 440)
		vb.add_child(scroll)
		var tlist := VBoxContainer.new()
		tlist.add_theme_constant_override("separation", 10)
		scroll.add_child(tlist)
		for ach in LevelRepository.achievements:
			var got := ProgressStore.unlocked_achievements.has(str(ach["id"]))
			var l := Label.new()
			l.text = "%s %s — %s" % ["[OK]" if got else "[  ]", ach["title"], ach["description"]]
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.add_theme_font_size_override("font_size", 19)
			l.add_theme_color_override("font_color", Color("#fde68a") if got else Color("#94a3b8"))
			tlist.add_child(l)


func _show_field_manual() -> void:
	var vb := _create_modal_card("Field Manual", Color("#38bdf8"), 640)
	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 20)
	body.text = "\n\n".join([
		"• Solid Blocks: Cast shadows. Keep them off sunny/VIP balconies — cool Shade-Seekers!",
		"• Blank Blocks (B): Hollow steel frames let 100% sunlight pass through (Light Tunnels).",
		"• Bridge Plates: Ultra-thin flat steel decks spanning garden gaps. Rotate flat with Y only (no Z-flip!).",
		"• Mirror Blocks: Heliostats that bounce a golden beam north (-Z) to rescue shaded balconies. Drag Rotate Joystick left/right (Y)!",
		"• Rotate Joystick: Drag or tap left/right for Y, up for X, down for Z.",
		"• Auto-Hint (H): Moves a recommended block automatically via the Tower Crane.",
	])
	body.add_theme_color_override("font_color", Color("#e2e8f0"))
	vb.add_child(body)


func _show_out_of_moves_modal() -> void:
	var vb := _create_modal_card("Out of Moves", Color("#ef4444"), 560)
	var lbl := Label.new()
	lbl.text = "You used all %d moves. Undo to re-route or retry." % GameState.max_moves
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 22)
	vb.add_child(lbl)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	var b1 := _mk_btn("Undo", func(): GameState.undo(); close_modals())
	var b2 := _mk_btn("Retry", func(): GameState.reset_level(); close_modals(), Color("#38bdf8"), Color("#7dd3fc"), Color("#090d16"))
	b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(b1)
	row.add_child(b2)


func _show_level_complete_modal(summary: Dictionary) -> void:
	var stars := int(summary.get("stars", 1))
	var vb := _create_modal_card("Cleared! %s" % ("★".repeat(stars) + "☆".repeat(3 - stars)), Color("#10b981"), 600)
	var lt := int(summary.get("light_tunnel_count", 0))
	var mr := int(GameState.win_status.get("mirror_rescued_balconies", []).size())
	var lines := [
		str(GameState.active_level.get("title", "")),
		"Moves: %d / %d Par · Cap: %dF" % [int(summary["moves_count"]), int(summary["par_moves"]), GameState.max_height],
		"Happy Balconies: %d/%d" % [int(GameState.win_status["happy_balconies_count"]), GameState.window_coordinates.size()],
	]
	if lt > 0: lines.append("Light Tunnels: %d" % lt)
	if mr > 0: lines.append("Mirror Rescues: %d" % mr)
	var lbl := Label.new()
	lbl.text = "\n".join(lines)
	lbl.add_theme_font_size_override("font_size", 22)
	lbl.add_theme_color_override("font_color", Color("#d1fae5"))
	vb.add_child(lbl)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vb.add_child(row)
	for bd in [
		["Inspect", close_modals, Color("#1e293b"), Color("#475569"), Color.WHITE],
		["Replay", func(): GameState.reset_level(); close_modals(), Color("#1e293b"), Color("#475569"), Color.WHITE],
		["Next Level", func(): GameState.next_level(); close_modals(), Color("#10b981"), Color("#6ee7b7"), Color("#090d16")],
	]:
		var btn := _mk_btn(bd[0], bd[1], bd[2], bd[3], bd[4], 21)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(btn)

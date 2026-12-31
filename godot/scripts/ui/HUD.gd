class_name HUD
extends CanvasLayer

## Large, thumb-friendly mobile-first HUD for PrismGrid 3D (720×1280 portrait base).
## - Row 1 (Top Header, 84px): [‹] [Lvl 01/40] [›] ...spacer... [Hint 3] [Undo] [☰]
## - Row 2 (Telemetry Strip, 44px): crisp high-contrast block/move/cap/yell status
## - Row 3 (Auto-hide feedback / yell / hint-executed / invalid-action banner)
## - Bottom-Left: Large 216×216 Move D-Pad with Next Block button
## - Bottom-Right: Large 208×208 Circular RotateJoystick (drag or tap Y/X/Z; disables X/Z on Bridge Plates)

var camera_rig: CameraRig
var world_builder: WorldBuilder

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
var _tutorial_badge_box: PanelContainer
var _tutorial_badge: Label
var _tutorial_lbl: Label
var _tutorial_sub_lbl: Label
var _tut_highlight_ring: Panel
var _tut_highlight_target: Control
var _tut_highlight_col: Color = Color("#fde047")
var _tut_level_id: String = ""
var _tut_dismissed_levels: Dictionary = {}
var _tut_pulse_time: float = 0.0
var _tut_top_in: float = 0.0
var _tut_left_in: float = 0.0
var _tut_right_in: float = 0.0
var _tut_did_rotate: bool = false
var _tut_did_undo: bool = false
var _tut_did_hint: bool = false
var _tut_did_menu: bool = false
var _cleared_bar: PanelContainer
var _home_overlay: Control
var _home_hdr: VBoxContainer
var _home_dock: PanelContainer
var _home_rank_lbl: Label
var _home_play_btn: Button
var _modal_layer: Control
var _rot_joy: RotateJoystick
var _hover_feedback: Dictionary = {}
var _toast_msg: String = ""
var _toast_timer: float = 0.0
var _is_home_open: bool = true
var _exit_confirm_open: bool = false
var _last_banner_text: String = ""
var _font_base: Font
var _font_med: Font
var _font_bold: Font
var _font_display: Font
var _ui_theme: Theme


func _init_fonts_and_theme() -> void:
	var path := "res://assets/fonts/Outfit-Variable.ttf"
	if ResourceLoader.exists(path):
		var raw: FontFile = load(path)
		if raw:
			var fm := FontVariation.new()
			fm.base_font = raw
			fm.variation_opentype = {2003265652: 500}
			_font_med = fm
			var fb := FontVariation.new()
			fb.base_font = raw
			fb.variation_opentype = {2003265652: 700}
			_font_bold = fb
			var fd := FontVariation.new()
			fd.base_font = raw
			fd.variation_opentype = {2003265652: 800}
			_font_display = fd
			_font_base = fm
			_ui_theme = Theme.new()
			_ui_theme.default_font = _font_med
			_ui_theme.default_font_size = 20


func _ready() -> void:
	_init_fonts_and_theme()
	_build_hud()
	_build_home_overlay()
	_modal_layer = Control.new()
	_modal_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _ui_theme:
		_modal_layer.theme = _ui_theme
	add_child(_modal_layer)
	call_deferred("_apply_safe_area_insets")
	get_viewport().size_changed.connect(_apply_safe_area_insets)
	GameState.state_changed.connect(refresh)
	GameState.selection_changed.connect(func(_id): _update_tutorial_card(); _update_banner())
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
	if _tut_highlight_ring:
		var show_ring := (
			_tut_highlight_target != null
			and is_instance_valid(_tut_highlight_target)
			and _tut_highlight_target.is_visible_in_tree()
			and _tutorial_panel != null
			and _tutorial_panel.visible
			and not _is_home_open
		)
		_tut_highlight_ring.visible = show_ring
		if show_ring:
			_tut_pulse_time += delta
			var pad := 6.0 + sin(_tut_pulse_time * 6.0) * 4.0
			var rect := _tut_highlight_target.get_global_rect()
			_tut_highlight_ring.global_position = rect.position - Vector2(pad, pad)
			_tut_highlight_ring.size = rect.size + Vector2(pad * 2.0, pad * 2.0)
			var alpha := 0.72 + sin(_tut_pulse_time * 6.0) * 0.28
			var rsb := _tut_highlight_ring.get_theme_stylebox("panel") as StyleBoxFlat
			if rsb:
				rsb.border_color = Color(_tut_highlight_col.r, _tut_highlight_col.g, _tut_highlight_col.b, alpha)
				rsb.bg_color = Color(_tut_highlight_col.r, _tut_highlight_col.g, _tut_highlight_col.b, 0.09)


func _on_invalid_action(msg: String) -> void:
	_toast_msg = msg
	_toast_timer = 2.6
	_update_banner()


func _make_style(bg: Color, border: Color, radius: int = 12, bw: int = 2, pad_x: int = 14, pad_y: int = 10, shadow_sz: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	if shadow_sz > 0:
		sb.shadow_color = Color(0.0, 0.02, 0.06, 0.36)
		sb.shadow_size = shadow_sz
		sb.shadow_offset = Vector2(0, maxf(2.0, float(shadow_sz) * 0.35))
	return sb


func _mk_btn(txt: String, on_press: Callable, bg := Color("#1e293b"), border := Color("#475569"), fg := Color("#f8fafc"), font_sz: int = 22) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = false
	b.custom_minimum_size = Vector2(56, 56)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_font_size_override("font_size", font_sz)
	if _font_bold:
		b.add_theme_font_override("font", _font_bold)
	b.add_theme_stylebox_override("normal", _make_style(bg, border, 14, 2, 14, 8, 4))
	b.add_theme_stylebox_override("hover", _make_style(bg.lightened(0.12), border.lightened(0.22), 14, 2, 14, 8, 5))
	b.add_theme_stylebox_override("pressed", _make_style(bg.darkened(0.14), border, 14, 2, 14, 8, 1))
	b.add_theme_stylebox_override("disabled", _make_style(Color("#0f172a"), Color("#1e293b"), 14, 2, 14, 8, 0))
	b.add_theme_color_override("font_disabled_color", Color("#475569"))
	b.button_down.connect(func():
		b.pivot_offset = b.size * 0.5
		var tw := b.create_tween()
		tw.tween_property(b, "scale", Vector2(0.94, 0.94), 0.06)
	)
	b.button_up.connect(func():
		b.pivot_offset = b.size * 0.5
		var tw := b.create_tween()
		tw.tween_property(b, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	)
	b.pressed.connect(on_press)
	return b


func _build_hud() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _ui_theme:
		root.theme = _ui_theme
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

	# Right cluster: 3 crisp oversized primary buttons
	_hint_btn = _mk_btn("Hint 3", func(): _tut_did_hint = true; GameState.request_blueprint_hint(); _update_tutorial_card(), Color("#083344"), Color("#06b6d4"), Color("#a5f3fc"), 20)
	_hint_btn.custom_minimum_size = Vector2(104, 60)
	hbox.add_child(_hint_btn)

	_undo_btn = _mk_btn("Undo", func(): _tut_did_undo = true; GameState.undo(); _update_tutorial_card(), Color("#1e293b"), Color("#475569"), Color("#bae6fd"), 20)
	_undo_btn.custom_minimum_size = Vector2(96, 60)
	hbox.add_child(_undo_btn)

	_menu_btn = _mk_btn("☰", func(): _tut_did_menu = true; _update_tutorial_card(); _open_tools_menu(), Color("#1e293b"), Color("#64748b"), Color.WHITE, 26)
	_menu_btn.custom_minimum_size = Vector2(64, 60)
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

	# Row 3b: Bold Action-Guided Tutorial Pill (positioned cleanly right under _strip — never cramped at bottom!)
	_tutorial_panel = PanelContainer.new()
	_tutorial_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_tutorial_panel.offset_left = 16
	_tutorial_panel.offset_right = -16
	_tutorial_panel.offset_top = 136
	_tutorial_panel.offset_bottom = 220
	_tutorial_panel.z_index = 10
	_tutorial_panel.visible = false
	_tutorial_panel.add_theme_stylebox_override("panel", _make_style(Color(0.043, 0.086, 0.157, 0.96), Color("#fde047"), 18, 3, 12, 10, 6))
	root.add_child(_tutorial_panel)

	var tut_row := HBoxContainer.new()
	tut_row.add_theme_constant_override("separation", 12)
	tut_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_tutorial_panel.add_child(tut_row)

	_tutorial_badge_box = PanelContainer.new()
	_tutorial_badge_box.custom_minimum_size = Vector2(82, 46)
	_tutorial_badge_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tutorial_badge_box.add_theme_stylebox_override("panel", _make_style(Color("#fde047"), Color("#fef08a"), 12, 0, 10, 6))
	tut_row.add_child(_tutorial_badge_box)

	_tutorial_badge = Label.new()
	_tutorial_badge.text = "TAP"
	_tutorial_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tutorial_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tutorial_badge.add_theme_font_size_override("font_size", 16)
	if _font_display:
		_tutorial_badge.add_theme_font_override("font", _font_display)
	elif _font_bold:
		_tutorial_badge.add_theme_font_override("font", _font_bold)
	_tutorial_badge.add_theme_color_override("font_color", Color("#0b1628"))
	_tutorial_badge_box.add_child(_tutorial_badge)

	var tut_text_vb := VBoxContainer.new()
	tut_text_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tut_text_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tut_text_vb.add_theme_constant_override("separation", 2)
	tut_row.add_child(tut_text_vb)

	_tutorial_lbl = Label.new()
	_tutorial_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tutorial_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tutorial_lbl.clip_text = true
	_tutorial_lbl.add_theme_font_size_override("font_size", 21)
	if _font_bold:
		_tutorial_lbl.add_theme_font_override("font", _font_bold)
	_tutorial_lbl.add_theme_color_override("font_color", Color("#f8fafc"))
	tut_text_vb.add_child(_tutorial_lbl)

	_tutorial_sub_lbl = Label.new()
	_tutorial_sub_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tutorial_sub_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tutorial_sub_lbl.clip_text = true
	_tutorial_sub_lbl.add_theme_font_size_override("font_size", 15)
	_tutorial_sub_lbl.add_theme_color_override("font_color", Color("#bae6fd"))
	tut_text_vb.add_child(_tutorial_sub_lbl)

	var skip_btn := _mk_btn("Skip", _skip_current_tutorial, Color("#1e293b"), Color("#475569"), Color("#cbd5e1"), 16)
	skip_btn.custom_minimum_size = Vector2(66, 44)
	skip_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tut_row.add_child(skip_btn)

	# Pulsing highlight ring framing whichever button/joystick the current tutorial step teaches
	_tut_highlight_ring = Panel.new()
	_tut_highlight_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tut_highlight_ring.visible = false
	var ring_sb := StyleBoxFlat.new()
	ring_sb.bg_color = Color(0.98, 0.80, 0.08, 0.08)
	ring_sb.border_color = Color("#fde047")
	ring_sb.set_border_width_all(4)
	ring_sb.set_corner_radius_all(22)
	_tut_highlight_ring.add_theme_stylebox_override("panel", ring_sb)
	root.add_child(_tut_highlight_ring)

	# Row 4b: Persistent floating bar when a level is cleared & modal was closed (Inspect)
	_cleared_bar = PanelContainer.new()
	_cleared_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_cleared_bar.offset_left = 20
	_cleared_bar.offset_right = -20
	_cleared_bar.offset_top = -346
	_cleared_bar.offset_bottom = -260
	_cleared_bar.visible = false
	_cleared_bar.add_theme_stylebox_override("panel", _make_style(Color(0.02, 0.24, 0.17, 0.96), Color("#10b981"), 18, 2, 16, 10))
	root.add_child(_cleared_bar)

	var clr_row := HBoxContainer.new()
	clr_row.add_theme_constant_override("separation", 10)
	_cleared_bar.add_child(clr_row)
	var clr_lbl := Label.new()
	clr_lbl.text = "Cleared!"
	clr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clr_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	clr_lbl.add_theme_font_size_override("font_size", 22)
	if _font_bold:
		clr_lbl.add_theme_font_override("font", _font_bold)
	clr_lbl.add_theme_color_override("font_color", Color("#a7f3d0"))
	clr_row.add_child(clr_lbl)
	var b_lvls := _mk_btn("Levels", func(): _open_level_drawer("campaign"), Color("#0f172a"), Color("#38bdf8"), Color("#bae6fd"), 20)
	b_lvls.custom_minimum_size = Vector2(118, 52)
	clr_row.add_child(b_lvls)
	var b_nxt := _mk_btn("Next Level ›", func(): GameState.next_level(); close_modals(), Color("#10b981"), Color("#6ee7b7"), Color("#090d16"), 20)
	b_nxt.custom_minimum_size = Vector2(168, 52)
	clr_row.add_child(b_nxt)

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
	_rot_joy.rotate_axis_dir_requested.connect(func(axis: String, dir: int): _tut_did_rotate = true; GameState.rotate_selected_piece(axis, dir))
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

	_telemetry_lbl.text = "%d/%d  ·  Moves %d/%d  ·  %dF  ·  %s  ·  %s%s" % [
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
		var sel_shape := str(sel.get("shape", "")) if not sel.is_empty() else ""
		_rot_joy.has_selection = not sel.is_empty()
		_rot_joy.is_bridge_selected = (not sel.is_empty()) and (PuzzleRules.is_bridge_plate(sel_shape) or PuzzleRules.is_mirror_block(sel_shape))

	_update_banner()
	_update_tutorial_card()
	if _cleared_bar:
		_cleared_bar.visible = GameState.has_won and not _is_home_open and _modal_layer.get_child_count() == 0
	if _home_rank_lbl:
		var rk := ProgressStore.get_architect_rank()
		_home_rank_lbl.text = "%s  ·  %d★  ·  Streak %dd" % [
			rk["title"], ProgressStore.get_total_earned_stars(), int(ProgressStore.daily_progress.get("current_streak", 0))
		]


func _center_overlay_bar(ctrl: Control, max_w: float, side_margin: float, vp_w: float, left_in: float, right_in: float) -> void:
	if ctrl == null:
		return
	var avail_w := maxf(300.0, vp_w - left_in - right_in - side_margin * 2.0)
	var bar_w := minf(avail_w, max_w)
	var left_pad := left_in + (vp_w - left_in - right_in - bar_w) * 0.5
	var right_pad := right_in + (vp_w - left_in - right_in - bar_w) * 0.5
	ctrl.offset_left = left_pad
	ctrl.offset_right = -right_pad


func _apply_safe_area_insets() -> void:
	if _top_bar == null or not is_inside_tree():
		return
	var vp_sz := get_viewport().get_visible_rect().size
	var top_in := 0.0
	var bot_in := 0.0
	var left_in := 0.0
	var right_in := 0.0
	if OS.has_feature("mobile"):
		top_in = 48.0
		bot_in = 22.0
		var win_sz := DisplayServer.window_get_size()
		if win_sz.x > 0 and win_sz.y > 0 and vp_sz.x > 0.0 and vp_sz.y > 0.0:
			var safe := DisplayServer.get_display_safe_area()
			var scale_x := vp_sz.x / float(win_sz.x)
			var scale_y := vp_sz.y / float(win_sz.y)
			var safe_top := float(safe.position.y) * scale_y
			var safe_bot := maxf(0.0, float(win_sz.y - (safe.position.y + safe.size.y)) * scale_y)
			var safe_left := maxf(0.0, float(safe.position.x) * scale_x)
			var safe_right := maxf(0.0, float(win_sz.x - (safe.position.x + safe.size.x)) * scale_x)
			top_in = maxf(44.0, safe_top)
			bot_in = maxf(18.0, safe_bot)
			left_in = safe_left
			right_in = safe_right

	_tut_top_in = top_in
	_tut_left_in = left_in
	_tut_right_in = right_in

	# Fill ALL the way to y=0 and x=0..vp_w behind status bar / landscape cutouts with matching dark bar color!
	var top_style := _make_style(Color(0.035, 0.05, 0.086, 0.98), Color("#1e293b"), 0, 2, 12, 10)
	top_style.content_margin_top = top_in + 10.0
	top_style.content_margin_bottom = 10.0
	top_style.content_margin_left = left_in + 12.0
	top_style.content_margin_right = right_in + 12.0
	_top_bar.add_theme_stylebox_override("panel", top_style)
	_top_bar.offset_top = 0.0
	_top_bar.offset_bottom = top_in + 84.0

	var strip_style := _make_style(Color(0.035, 0.05, 0.086, 0.88), Color("#1e293b"), 0, 1, 12, 5)
	strip_style.content_margin_left = left_in + 12.0
	strip_style.content_margin_right = right_in + 12.0
	_strip.add_theme_stylebox_override("panel", strip_style)
	_strip.offset_top = top_in + 84.0
	_strip.offset_bottom = top_in + 128.0

	# Cap & center floating bars so they stay crisp & readable on wide foldables and landscape tablets!
	_center_overlay_bar(_tutorial_panel, 760.0, 16.0, vp_sz.x, left_in, right_in)
	_tutorial_panel.offset_top = top_in + 136.0
	_tutorial_panel.offset_bottom = top_in + 220.0

	_center_overlay_bar(_banner_panel, 760.0, 20.0, vp_sz.x, left_in, right_in)
	_banner_panel.offset_top = (top_in + 228.0) if _tutorial_panel.visible else (top_in + 136.0)

	# Ergonomic thumb tuck on wide foldables & landscape tablets (keep inside horizontal safe area)
	var wide_pad := 24.0 if vp_sz.x >= 960.0 else 0.0
	_move_bg.offset_left = 22.0 + left_in + wide_pad
	_move_bg.offset_right = 238.0 + left_in + wide_pad
	_move_bg.offset_top = -242.0 - bot_in
	_move_bg.offset_bottom = -26.0 - bot_in

	_rot_joy.offset_left = -230.0 - right_in - wide_pad
	_rot_joy.offset_right = -22.0 - right_in - wide_pad
	_rot_joy.offset_top = -238.0 - bot_in
	_rot_joy.offset_bottom = -30.0 - bot_in

	if _cleared_bar:
		if vp_sz.x - left_in - right_in >= 1200.0:
			# Wide tablet / unfolded landscape: nest Cleared bar neatly between the two joysticks
			_center_overlay_bar(_cleared_bar, 560.0, 20.0, vp_sz.x, left_in, right_in)
			_cleared_bar.offset_top = -124.0 - bot_in
			_cleared_bar.offset_bottom = -38.0 - bot_in
		else:
			_center_overlay_bar(_cleared_bar, 640.0, 20.0, vp_sz.x, left_in, right_in)
			_cleared_bar.offset_top = -346.0 - bot_in
			_cleared_bar.offset_bottom = -260.0 - bot_in

	if _home_hdr:
		_center_overlay_bar(_home_hdr, 760.0, 24.0, vp_sz.x, left_in, right_in)
		_home_hdr.offset_top = top_in + 56.0
	if _home_dock:
		_center_overlay_bar(_home_dock, 560.0, 26.0, vp_sz.x, left_in, right_in)
		_home_dock.offset_bottom = -(bot_in + 26.0)
		_home_dock.offset_top = _home_dock.offset_bottom - 248.0


func _build_home_overlay() -> void:
	_home_overlay = Control.new()
	_home_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	if _ui_theme:
		_home_overlay.theme = _ui_theme
	add_child(_home_overlay)

	# Light atmospheric scrim so the sunlit 3D buildings & moving city shine right through!
	var top_scrim := ColorRect.new()
	top_scrim.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_scrim.offset_bottom = 260
	top_scrim.color = Color(0.03, 0.08, 0.17, 0.34)
	top_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_overlay.add_child(top_scrim)

	var bot_scrim := ColorRect.new()
	bot_scrim.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_scrim.offset_top = -360
	bot_scrim.color = Color(0.02, 0.06, 0.13, 0.56)
	bot_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_overlay.add_child(bot_scrim)

	# Floating hero title pinned cleanly in the upper open sky
	_home_hdr = VBoxContainer.new()
	_home_hdr.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_home_hdr.offset_left = 28
	_home_hdr.offset_right = -28
	_home_hdr.offset_top = 104 if OS.has_feature("mobile") else 72
	_home_hdr.add_theme_constant_override("separation", 6)
	_home_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_overlay.add_child(_home_hdr)

	var title := Label.new()
	title.text = "SOLAR BLOCK"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 54)
	if _font_display:
		title.add_theme_font_override("font", _font_display)
	title.add_theme_color_override("font_color", Color("#ffffff"))
	title.add_theme_color_override("font_shadow_color", Color(0.02, 0.08, 0.18, 0.65))
	title.add_theme_constant_override("shadow_offset_y", 4)
	title.add_theme_constant_override("shadow_outline_size", 8)
	_home_hdr.add_child(title)

	var sub := Label.new()
	sub.text = "RIGHT-TO-LIGHT ARCHITECTURAL PUZZLE"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 18)
	if _font_bold:
		sub.add_theme_font_override("font", _font_bold)
	sub.add_theme_color_override("font_color", Color("#bae6fd"))
	sub.add_theme_color_override("font_shadow_color", Color(0.02, 0.08, 0.18, 0.72))
	sub.add_theme_constant_override("shadow_offset_y", 2)
	_home_hdr.add_child(sub)

	# Sleek bottom action dock leaving the entire central 3D skyline unobstructed
	_home_dock = PanelContainer.new()
	_home_dock.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_home_dock.offset_left = 26
	_home_dock.offset_right = -26
	_home_dock.offset_bottom = -42 if OS.has_feature("mobile") else -32
	_home_dock.offset_top = _home_dock.offset_bottom - 248
	_home_dock.add_theme_stylebox_override("panel", _make_style(Color(0.04, 0.08, 0.15, 0.88), Color(0.22, 0.74, 0.97, 0.72), 26, 2, 24, 20, 12))
	_home_overlay.add_child(_home_dock)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_home_dock.add_child(vb)

	_home_rank_lbl = Label.new()
	_home_rank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_home_rank_lbl.add_theme_font_size_override("font_size", 18)
	_home_rank_lbl.add_theme_color_override("font_color", Color("#fde68a"))
	vb.add_child(_home_rank_lbl)

	_home_play_btn = _mk_btn("PLAY", func():
		var next_id := ProgressStore.get_first_incomplete_level_id()
		if next_id != "" and next_id != GameState.active_level_id:
			GameState.load_level_by_id(next_id)
		_hide_home_screen()
	, Color("#0284c7"), Color("#7dd3fc"), Color.WHITE, 28)
	_home_play_btn.custom_minimum_size = Vector2(0, 74)
	vb.add_child(_home_play_btn)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vb.add_child(row)
	var b_lvl := _mk_btn("LEVELS", func(): _hide_home_screen(); _open_level_drawer("campaign"), Color("#1e293b"), Color("#475569"), Color.WHITE, 20)
	var b_day := _mk_btn("DAILY", func(): _hide_home_screen(); GameState.load_daily_challenge(LevelRepository.get_today_date_key()), Color("#78350f"), Color("#fbbf24"), Color("#fef3c7"), 20)
	var b_set := _mk_btn("SETTINGS", func(): _open_settings_modal(), Color("#1e293b"), Color("#475569"), Color.WHITE, 20)
	for b in [b_lvl, b_day, b_set]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 60)
		row.add_child(b)

	var ver := Label.new()
	ver.text = "v1.0.0  ·  40 Handcrafted Levels  ·  100% Offline"
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_font_size_override("font_size", 15)
	ver.add_theme_color_override("font_color", Color("#94a3b8"))
	vb.add_child(ver)


func _show_home_screen() -> void:
	_is_home_open = true
	if _home_overlay:
		_home_overlay.visible = true
		_home_overlay.modulate.a = 0.0
		var tw := _home_overlay.create_tween()
		tw.tween_property(_home_overlay, "modulate:a", 1.0, 0.24)
	if _home_play_btn:
		_home_play_btn.text = "PLAY" if ProgressStore.level_progress.is_empty() else "CONTINUE"
	if camera_rig:
		camera_rig.set_home_orbit(true)
	_update_tutorial_card()
	_update_banner()
	if _cleared_bar:
		_cleared_bar.visible = false


func _hide_home_screen() -> void:
	_is_home_open = false
	if camera_rig:
		camera_rig.set_home_orbit(false)
	if _home_overlay:
		var tw := _home_overlay.create_tween()
		tw.tween_property(_home_overlay, "modulate:a", 0.0, 0.18)
		tw.tween_callback(func():
			if not _is_home_open and _home_overlay:
				_home_overlay.visible = false
		)
	_update_tutorial_card()
	_update_banner()


func _compute_tutorial_progress() -> Dictionary:
	var total := 0
	var done := 0
	for p in GameState.pieces:
		if not p.has("target_position"):
			continue
		total += 1
		var pose := HintSolver._infer_target_pose(p)
		if HintSolver._is_piece_at_target(p, pose):
			done += 1
	return {"done": done, "total": maxi(1, total)}


func _needs_rotation_for_hint(piece: Dictionary, hint: Dictionary) -> bool:
	var shp := str(piece.get("shape", ""))
	if PuzzleRules.is_mirror_block(shp):
		var cur_dx := PuzzleRules.get_mirror_beam_dx(piece.get("rotation", Vector3.ZERO))
		var tgt_dx := PuzzleRules.get_mirror_beam_dx(hint.get("target_rotation", Vector3.ZERO))
		return cur_dx != tgt_dx
	var tdims: Vector3i = hint.get("target_dims", piece["dims"])
	return piece["dims"] != tdims


func _apply_tutorial_pill(badge: String, accent: Color, badge_fg: Color, headline: String, subline: String, hl_target: Control = null) -> void:
	if _tutorial_badge:
		_tutorial_badge.text = badge
		_tutorial_badge.add_theme_color_override("font_color", badge_fg)
	if _tutorial_badge_box:
		_tutorial_badge_box.add_theme_stylebox_override("panel", _make_style(accent, accent.lightened(0.25), 12, 0, 10, 6))
	if _tutorial_lbl:
		_tutorial_lbl.text = headline
	if _tutorial_sub_lbl:
		_tutorial_sub_lbl.text = subline
		_tutorial_sub_lbl.visible = subline != ""
	if _tutorial_panel:
		_tutorial_panel.add_theme_stylebox_override("panel", _make_style(Color(0.043, 0.086, 0.157, 0.96), accent, 18, 3, 12, 10, 6))
	_tut_highlight_target = hl_target
	_tut_highlight_col = accent


func _short_action_clue(lvl_id: String, piece: Dictionary, hint: Dictionary, mode: String, prog_txt: String) -> String:
	var shp := str(piece.get("shape", ""))
	var act := str(hint.get("action_type", ""))
	var lbl := "L%s" % lvl_id.trim_prefix("lvl-0").trim_prefix("lvl-")
	if lvl_id == "lvl-08":
		if mode == "select":
			return "Mirror · Bounces sun to cold BLUE!"
		if mode == "rotate":
			return "Mirror · Match Rot Y beam angle"
		return "Mirror · Places sun bounce on target"
	if act == "clear-blocker":
		return "%s · %s · Free the lower pad first" % [lbl, prog_txt]
	if shp == "pipe-frame":
		return "%s · %s · Sun passes straight through!" % [lbl, prog_txt]
	if PuzzleRules.is_bridge_plate(shp):
		return "%s · %s · Spans gap & holds blocks!" % [lbl, prog_txt]
	if act == "cool-shade-seeker" or lvl_id == "lvl-01":
		return "%s · %s · %s" % [lbl, prog_txt, "Covers a HOT (red) balcony" if mode == "place" else "Crane lifts it right up"]
	if lvl_id == "lvl-02":
		return "%s · %s · Stack cleanly, keep BLUE sunlit" % [lbl, prog_txt]
	if lvl_id == "lvl-03":
		return "%s · %s · Keep the center sun slot open" % [lbl, prog_txt]
	if lvl_id == "lvl-04":
		var tpos: Vector3i = hint.get("target_pos", Vector3i.ZERO)
		if tpos.y >= 2:
			return "%s · %s · Stack right on top of Bridge!" % [lbl, prog_txt]
		return "%s · %s · Build towers to hold Bridge" % [lbl, prog_txt]
	return "%s · %s" % [lbl, prog_txt]


func _skip_current_tutorial() -> void:
	_tut_dismissed_levels[GameState.active_level_id] = true
	if GameState.active_level_id in ["lvl-01", "lvl-02", "lvl-03", "lvl-04"]:
		ProgressStore.mark_tutorial_completed()
	if world_builder:
		world_builder.set_tutorial_guide({"mode": "none"})
	_update_tutorial_card()
	_update_banner()


func _hide_tutorial_and_guide() -> void:
	if _tutorial_panel:
		_tutorial_panel.visible = false
	_tut_highlight_target = null
	if _tut_highlight_ring:
		_tut_highlight_ring.visible = false
	if world_builder:
		world_builder.set_tutorial_guide({"mode": "none"})
	if _banner_panel:
		_banner_panel.offset_top = _tut_top_in + 136.0


func _update_tutorial_card() -> void:
	if _tutorial_panel == null:
		return
	var lvl_id := GameState.active_level_id
	if lvl_id != _tut_level_id:
		_tut_level_id = lvl_id
		_tut_did_rotate = false
		_tut_did_undo = false
		_tut_did_hint = false
		_tut_did_menu = false

	var is_core_tut := lvl_id in ["lvl-01", "lvl-02", "lvl-03", "lvl-04"]
	var is_mirror_intro := lvl_id == "lvl-08"
	var eligible := (
		not _is_home_open
		and not GameState.has_won
		and not _tut_dismissed_levels.has(lvl_id)
		and ((is_core_tut and not ProgressStore.tutorial_completed) or is_mirror_intro)
	)
	if not eligible:
		_hide_tutorial_and_guide()
		return

	if GameState.is_crane_animating:
		_tutorial_panel.visible = true
		_apply_tutorial_pill("MOVE", Color("#38bdf8"), Color("#082f49"), "Crane is placing block...", "Watch the shadows update!", null)
		if _banner_panel:
			_banner_panel.offset_top = _tut_top_in + 228.0
		if world_builder:
			world_builder.set_tutorial_guide({"mode": "none"})
		return

	var hint := HintSolver.compute_blueprint_hint({
		"pieces": GameState.pieces,
		"window_coordinates": GameState.window_coordinates,
		"allowed_floor_set": GameState.allowed_floor_set,
		"max_height": GameState.max_height,
		"max_allowed_shaded": GameState.max_allowed_shaded,
		"vip_balconies": GameState.vip_balconies,
		"shade_seeker_balconies": GameState.shade_seeker_balconies,
		"sun_position": GameState.sun_position,
	})
	if hint.is_empty():
		_hide_tutorial_and_guide()
		return

	var target_pid := str(hint["piece_id"])
	var target_piece := GameState.get_piece(target_pid)
	if target_piece.is_empty():
		_hide_tutorial_and_guide()
		return

	# On Level 08, only surface the action guide for the Mirror Block itself so the rest remains a puzzle!
	if is_mirror_intro and not PuzzleRules.is_mirror_block(str(target_piece.get("shape", ""))):
		var cur_sel := GameState.get_piece(GameState.selected_piece_id)
		if cur_sel.is_empty() or not PuzzleRules.is_mirror_block(str(cur_sel.get("shape", ""))):
			_hide_tutorial_and_guide()
			return
		# Player picked up the Mirror Block early — give a brief concise Rotate/Aim pill without spoiling a floating target!
		_tutorial_panel.visible = true
		_apply_tutorial_pill("ROT Y", Color("#38bdf8"), Color("#082f49"), "Build bridge, then place Mirror!", "Turn Rot Y to aim Left / Straight / Right", _rot_joy)
		if _banner_panel:
			_banner_panel.offset_top = _tut_top_in + 228.0
		if world_builder:
			world_builder.set_tutorial_guide({"mode": "rotate", "piece_id": str(cur_sel["id"])})
		return

	_tutorial_panel.visible = true
	if _banner_panel:
		_banner_panel.offset_top = _tut_top_in + 228.0

	var prog := _compute_tutorial_progress()
	var step_num := mini(int(prog["done"]) + 1, int(prog["total"]))
	var prog_txt := "Step %d/%d" % [step_num, int(prog["total"])]
	var piece_name := str(hint.get("piece_name", "block"))

	if GameState.selected_piece_id == target_pid:
		if _needs_rotation_for_hint(target_piece, hint):
			var rot_txt := "Turn Rot Y to aim beam!" if PuzzleRules.is_mirror_block(str(target_piece.get("shape", ""))) else "Rotate block to match!"
			_apply_tutorial_pill("ROTATE", Color("#38bdf8"), Color("#082f49"), rot_txt, _short_action_clue(lvl_id, target_piece, hint, "rotate", prog_txt), _rot_joy)
			if world_builder:
				world_builder.set_tutorial_guide({"mode": "rotate", "piece_id": target_pid})
		else:
			_apply_tutorial_pill("PLACE", Color("#10b981"), Color("#052e16"), "Tap the green PLACE spot", _short_action_clue(lvl_id, target_piece, hint, "place", prog_txt), null)
			if world_builder:
				world_builder.set_tutorial_guide({
					"mode": "place",
					"piece_id": target_pid,
					"target_pos": hint["target_pos"],
					"target_dims": hint["target_dims"],
				})
	else:
		var tap_headline := "Tap the glowing %s" % ("block" if piece_name == "Cube" or piece_name == "Block" else piece_name)
		_apply_tutorial_pill("TAP", Color("#fde047"), Color("#0b1628"), tap_headline, _short_action_clue(lvl_id, target_piece, hint, "select", prog_txt), null)
		if world_builder:
			world_builder.set_tutorial_guide({"mode": "select", "piece_id": target_pid})


func _on_level_cleared_ui(summary: Dictionary) -> void:
	if GameState.active_level_id == "lvl-04":
		ProgressStore.mark_tutorial_completed()
	_hide_tutorial_and_guide()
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
		var vb := _create_modal_card("Exit Solar Block?", Color("#64748b"), 520)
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
		if _tutorial_panel and _tutorial_panel.visible:
			_banner_panel.offset_top = _tut_top_in + 228.0
		else:
			_banner_panel.offset_top = _tut_top_in + 136.0
		_show_banner(_toast_msg, Color("#450a0a"), Color("#f59e0b"), Color("#fef3c7"))
		return
	if _tutorial_panel and _tutorial_panel.visible:
		_banner_panel.visible = false
		return
	if not GameState.active_hint.is_empty():
		_show_banner(str(GameState.active_hint.get("reason", "")), Color("#083344"), Color("#22d3ee"), Color("#cffafe"))
	elif not _hover_feedback.is_empty():
		var kind := str(_hover_feedback.get("kind", "safe"))
		var bg := Color("#172554") if kind == "cold" else Color("#450a0a") if kind == "danger" else Color("#042f2e") if kind == "cool" else Color("#422006") if kind == "blank" else Color("#052e16")
		var bd := Color("#3b82f6") if kind == "cold" else Color("#ef4444") if kind == "danger" else Color("#2dd4bf") if kind == "cool" else Color("#fbbf24") if kind == "blank" else Color("#10b981")
		_show_banner(str(_hover_feedback.get("message", "")), bg, bd, Color.WHITE)
	elif int(GameState.win_status.get("angry_balconies_count", 0)) > 0 and GameState.moves_count > 0:
		var hot_n: int = GameState.win_status.get("unsatisfied_shade_seekers", []).size()
		var cold_n: int = GameState.win_status.get("shaded_vip_balconies", []).size() + GameState.win_status.get("shaded_regular_balconies", []).size()
		if hot_n > 0 and cold_n > 0:
			_show_banner("%d HOT (red — shade it!)  ·  %d COLD (blue — keep sunlit!)" % [hot_n, cold_n], Color("#1e1b4b"), Color("#818cf8"), Color("#eef2ff"))
		elif hot_n > 0:
			_show_banner("%d HOT (red) — cover with a solid block!" % hot_n, Color("#450a0a"), Color("#ef4444"), Color("#fee2e2"))
		else:
			_show_banner("%d COLD (blue) — clear shadow or aim Mirror!" % cold_n, Color("#172554"), Color("#3b82f6"), Color("#dbeafe"))
	else:
		_banner_panel.visible = false


func _show_banner(text: String, bg: Color, border: Color, fg: Color) -> void:
	_banner_lbl.text = text
	_banner_lbl.add_theme_color_override("font_color", fg)
	_banner_panel.add_theme_stylebox_override("panel", _make_style(Color(bg.r, bg.g, bg.b, 0.94), border, 16, 2, 18, 10, 6))
	var changed := (not _banner_panel.visible) or (text != _last_banner_text)
	_last_banner_text = text
	_banner_panel.visible = true
	if changed:
		_banner_panel.modulate.a = 0.0
		var tw := _banner_panel.create_tween()
		tw.tween_property(_banner_panel, "modulate:a", 1.0, 0.16)


func close_modals() -> void:
	_exit_confirm_open = false
	for c in _modal_layer.get_children():
		c.queue_free()
	_modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _cleared_bar:
		_cleared_bar.visible = GameState.has_won and not _is_home_open


func _create_modal_card(title: String, border := Color("#475569"), max_w := 640, on_close: Callable = Callable()) -> VBoxContainer:
	close_modals()
	if _cleared_bar:
		_cleared_bar.visible = false
	_modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.01, 0.03, 0.07, 0.72)
	_modal_layer.add_child(dimmer)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.add_child(cc)

	var vp_w := get_viewport().get_visible_rect().size.x
	var card_w := minf(float(max_w), maxf(300.0, vp_w - _tut_left_in - _tut_right_in - 40.0))
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(card_w, 0)
	panel.add_theme_stylebox_override("panel", _make_style(Color("#0f172a"), border, 22, 2, 24, 22, 16))
	cc.add_child(panel)

	# Smooth fade + pop-in animation
	dimmer.modulate.a = 0.0
	panel.scale = Vector2(0.92, 0.92)
	panel.pivot_offset = Vector2(card_w * 0.5, 180.0)
	var tw := panel.create_tween().set_parallel(true)
	tw.tween_property(dimmer, "modulate:a", 1.0, 0.16)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var t_lbl := Label.new()
	t_lbl.text = title
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.add_theme_font_size_override("font_size", 28)
	if _font_bold:
		t_lbl.add_theme_font_override("font", _font_bold)
	t_lbl.add_theme_color_override("font_color", Color.WHITE)
	hdr.add_child(t_lbl)
	var close_cb: Callable = on_close if on_close.is_valid() else close_modals
	hdr.add_child(_mk_btn("Close", close_cb, Color("#1e293b"), Color("#475569"), Color.WHITE, 20))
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
	var b_blank := _mk_btn("Blank Block: %d" % int(ws.get("blank_blocks_in_staging", 0)), func(): GameState.select_next_tool_by_shape("pipe-frame"); close_modals(), Color("#1e293b"), Color("#fbbf24"), Color("#fde68a"), 21)
	var b_bridge := _mk_btn("Bridge Plate: %d" % int(ws.get("bridge_plates_in_staging", 0)), func(): GameState.select_next_tool_by_shape("bridge-plate"); close_modals(), Color("#1e293b"), Color("#f97316"), Color("#fed7aa"), 21)
	var b_mirror := _mk_btn("Mirror Block: %d" % int(ws.get("mirrors_in_staging", 0)), func(): GameState.select_next_tool_by_shape("mirror-block"); close_modals(), Color("#1e293b"), Color("#facc15"), Color("#fef08a"), 21)
	var b_rays := _mk_btn("Sun Rays: %s" % ("ON" if GameState.show_sun_rays else "OFF"), func(): GameState.toggle_sun_rays(); _open_tools_menu(), Color("#78350f") if GameState.show_sun_rays else Color("#1e293b"), Color("#fbbf24"), Color.WHITE, 21)
	var b_cam := _mk_btn("Camera View", func(): if camera_rig: camera_rig.cycle_preset(); close_modals(), Color("#1e293b"), Color("#475569"), Color.WHITE, 21)
	var b_audio := _mk_btn("Mute: %s" % ("ON" if SoundManager.is_muted else "OFF"), func(): SoundManager.toggle_mute(); refresh(); _open_tools_menu(), Color("#7f1d1d") if SoundManager.is_muted else Color("#1e293b"), Color("#10b981"), Color.WHITE, 21)
	var b_levels := _mk_btn("Levels / Daily", func(): _open_level_drawer("campaign"), Color("#0c4a6e"), Color("#38bdf8"), Color.WHITE, 21)
	var b_rules := _mk_btn("How to Play", _show_field_manual, Color("#1e293b"), Color("#475569"), Color.WHITE, 21)

	for btn in [b_home, b_settings, b_blank, b_bridge, b_mirror, b_rays, b_cam, b_audio, b_levels, b_rules]:
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 64)
		grid.add_child(btn)

	var b_restart := _mk_btn(
		"Restart Level",
		func(): GameState.reset_level(); close_modals(),
		Color("#7c2d12"), Color("#f97316"), Color("#ffedd5"), 22
	)
	b_restart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_restart.custom_minimum_size = Vector2(0, 62)
	vb.add_child(b_restart)


func _open_settings_modal() -> void:
	var vb := _create_modal_card("Settings & Audio", Color("#10b981"), 600)
	var sfx_on := bool(ProgressStore.audio_mix.get("crane_sfx_enabled", true))
	var voice_on := bool(ProgressStore.audio_mix.get("voice_enabled", true))
	var amb_on := bool(ProgressStore.audio_mix.get("ambience_enabled", true))
	var hap_on := ProgressStore.haptics_enabled

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	vb.add_child(grid)

	var b_sfx := _mk_btn(
		"SFX: %s" % ("ON" if sfx_on else "OFF"),
		func(): ProgressStore.toggle_audio_channel("crane_sfx_enabled"); _open_settings_modal(),
		Color("#064e3b") if sfx_on else Color("#1e293b"), Color("#10b981") if sfx_on else Color("#475569"), Color.WHITE, 20
	)
	var b_voice := _mk_btn(
		"Voices: %s" % ("ON" if voice_on else "OFF"),
		func(): ProgressStore.toggle_audio_channel("voice_enabled"); _open_settings_modal(),
		Color("#064e3b") if voice_on else Color("#1e293b"), Color("#10b981") if voice_on else Color("#475569"), Color.WHITE, 20
	)
	var b_amb := _mk_btn(
		"Ambience: %s" % ("ON" if amb_on else "OFF"),
		func(): ProgressStore.toggle_audio_channel("ambience_enabled"); _open_settings_modal(),
		Color("#064e3b") if amb_on else Color("#1e293b"), Color("#10b981") if amb_on else Color("#475569"), Color.WHITE, 20
	)
	var b_hap := _mk_btn(
		"Haptics: %s" % ("ON" if hap_on else "OFF"),
		func(): ProgressStore.toggle_haptics(); _open_settings_modal(),
		Color("#064e3b") if hap_on else Color("#1e293b"), Color("#10b981") if hap_on else Color("#475569"), Color.WHITE, 20
	)
	for btn in [b_sfx, b_voice, b_amb, b_hap]:
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 62)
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
		"Replay Tutorial (L1–L4)",
		func():
			ProgressStore.reset_tutorial()
			_tut_dismissed_levels.clear()
			_tut_level_id = ""
			refresh()
			_open_settings_modal(),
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
		var vp_h := get_viewport().get_visible_rect().size.y
		scroll.custom_minimum_size = Vector2(0, minf(480.0, maxf(240.0, vp_h * 0.44)))
		vb.add_child(scroll)
		var sections_root := VBoxContainer.new()
		sections_root.add_theme_constant_override("separation", 12)
		scroll.add_child(sections_root)
		var next_id := ProgressStore.get_first_incomplete_level_id()
		var section_defs := [
			{"label": "FOUNDATIONS · 01–05", "start": 1, "end": 5, "col": "#7dd3fc"},
			{"label": "LIGHT TUNNELS · 06–10", "start": 6, "end": 10, "col": "#fde68a"},
			{"label": "BRIDGES & GAPS · 11–15", "start": 11, "end": 15, "col": "#fdba74"},
			{"label": "SOLAR MIRRORS · 16–25", "start": 16, "end": 25, "col": "#6ee7b7"},
			{"label": "DOUBLE SKYBRIDGES · 26–40", "start": 26, "end": 40, "col": "#f9a8d4"},
		]
		for sec in section_defs:
			var slbl := Label.new()
			slbl.text = str(sec["label"])
			slbl.add_theme_font_size_override("font_size", 15)
			if _font_bold:
				slbl.add_theme_font_override("font", _font_bold)
			slbl.add_theme_color_override("font_color", Color(str(sec["col"])))
			sections_root.add_child(slbl)
			var grid := GridContainer.new()
			grid.columns = 3
			grid.add_theme_constant_override("h_separation", 10)
			grid.add_theme_constant_override("v_separation", 10)
			sections_root.add_child(grid)
			for idx in range(LevelRepository.levels.size()):
				var num := idx + 1
				if num < int(sec["start"]) or num > int(sec["end"]):
					continue
				var lvl: Dictionary = LevelRepository.levels[idx]
				var lid := str(lvl["id"])
				var rec: Dictionary = ProgressStore.level_progress.get(lid, {})
				var st := int(rec.get("best_stars", 0))
				var is_cur := lid == GameState.active_level_id
				var is_next := (lid == next_id and not is_cur)
				var bg := Color("#0c4a6e") if is_cur else Color("#143142") if is_next else Color("#064e3b") if st == 3 else Color("#1e293b")
				var bd := Color("#38bdf8") if is_cur else Color("#fbbf24") if is_next else Color("#10b981") if st == 3 else Color("#475569")
				var btn := _mk_btn(
					"LVL %s\n%s · %dF" % [lvl["number"], "★".repeat(st) + "☆".repeat(3 - st), int(lvl["max_height"])],
					func(): GameState.load_level_by_id(lid); close_modals(),
					bg, bd, Color.WHITE, 19
				)
				btn.custom_minimum_size = Vector2(184, 74)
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
		var vp_h := get_viewport().get_visible_rect().size.y
		scroll.custom_minimum_size = Vector2(0, minf(440.0, maxf(220.0, vp_h * 0.40)))
		vb.add_child(scroll)
		var tlist := VBoxContainer.new()
		tlist.add_theme_constant_override("separation", 10)
		scroll.add_child(tlist)
		for ach in LevelRepository.achievements:
			var got := ProgressStore.unlocked_achievements.has(str(ach["id"]))
			var l := Label.new()
			l.text = "%s %s — %s" % ["★" if got else "○", ach["title"], ach["description"]]
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.add_theme_font_size_override("font_size", 19)
			l.add_theme_color_override("font_color", Color("#fde68a") if got else Color("#94a3b8"))
			tlist.add_child(l)


func _show_field_manual() -> void:
	var vb := _create_modal_card("How to Play", Color("#38bdf8"), 640)
	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 20)
	body.text = "\n\n".join([
		"• Balcony Colors: RED = feeling HOT (cover with a solid block). BLUE = feeling COLD (keep sunlit!). Warm/Teal = happy!",
		"• Solid Blocks cast shadows to cool HOT (red) balconies without chilling sunny or VIP ones.",
		"• Blank Blocks are hollow steel frames that let 100% of sunlight pass straight through (Light Tunnels).",
		"• Bridge Plates span gaps between pads or towers so you can stack on top. Rotate flat with Rot Y.",
		"• Mirror Blocks bounce a golden sunbeam onto cold BLUE balconies. Drag Rotate left/right to aim.",
		"• Hint moves a key blueprint block automatically via the Tower Crane. Rotations cost 0 moves!",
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
	var vb := _create_modal_card("Level Cleared!", Color("#10b981"), 600, func(): _open_level_drawer("campaign"))

	# Big animated star-by-star celebration row
	var star_row := HBoxContainer.new()
	star_row.alignment = BoxContainer.ALIGNMENT_CENTER
	star_row.add_theme_constant_override("separation", 18)
	vb.add_child(star_row)
	for i in range(3):
		var earned := i < stars
		var sl := Label.new()
		sl.text = "★"
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.custom_minimum_size = Vector2(72, 72)
		sl.pivot_offset = Vector2(36, 36)
		sl.add_theme_font_size_override("font_size", 62)
		sl.add_theme_color_override("font_color", Color("#fbbf24") if earned else Color("#334155"))
		star_row.add_child(sl)
		if earned:
			sl.scale = Vector2(0.0, 0.0)
			var tw := sl.create_tween()
			tw.tween_interval(0.14 + float(i) * 0.16)
			tw.tween_property(sl, "scale", Vector2.ONE, 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var lt := int(summary.get("light_tunnel_count", 0))
	var mr := int(GameState.win_status.get("mirror_rescued_balconies", []).size())
	var lines := [
		str(GameState.active_level.get("title", "")),
		"Moves: %d / %d Par  ·  Cap: %dF" % [int(summary["moves_count"]), int(summary["par_moves"]), GameState.max_height],
		"Happy Balconies: %d/%d" % [int(GameState.win_status["happy_balconies_count"]), GameState.window_coordinates.size()],
	]
	if lt > 0: lines.append("Light Tunnels: %d" % lt)
	if mr > 0: lines.append("Mirror Rescues: %d" % mr)
	var lbl := Label.new()
	lbl.text = "\n".join(lines)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 21)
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

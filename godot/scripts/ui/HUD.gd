class_name HUD
extends CanvasLayer

## Clean, non-overlapping native Godot 4 HUD for PrismGrid 3D.
## Layout:
## - Row 1 (Top Header, 50px): [<] [Lvl 01/20] [>]  ...spacer...  [Hint 3] [Undo] [Reset] [Menu]
## - Row 2 (Slim Telemetry Strip, 26px): 3/6 Blks · M 0/8 · 4F · Noon · 1 YELLING!
## - Row 3 (Auto-hide feedback / yell / hint-applied banner)
## - Menu Popover: Blank Block, Bridge Plate, Mirror Block, Sun Rays, Camera, Audio, Rules, Campaign/Daily/Studio/Trophies
## Zero overlapping buttons even on narrow phone viewports!

var camera_rig: CameraRig

var _title_btn: Button
var _telemetry_lbl: Label
var _hint_btn: Button
var _undo_btn: Button
var _menu_btn: Button
var _banner_panel: PanelContainer
var _banner_lbl: Label
var _modal_layer: Control
var _hover_feedback: Dictionary = {}


func _ready() -> void:
	_build_hud()
	GameState.state_changed.connect(refresh)
	GameState.level_loaded.connect(func(_lvl): close_modals(); refresh())
	GameState.level_cleared.connect(_show_level_complete_modal)
	GameState.out_of_moves_triggered.connect(_show_out_of_moves_modal)
	refresh()


func _make_style(bg: Color, border: Color, radius: int = 10, bw: int = 1, pad_x: int = 10, pad_y: int = 6) -> StyleBoxFlat:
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


func _mk_btn(txt: String, on_press: Callable, bg := Color("#1e293b"), border := Color("#475569"), fg := Color("#f8fafc"), font_sz: int = 13) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = false
	b.add_theme_color_override("font_color", fg)
	b.add_theme_font_size_override("font_size", font_sz)
	b.add_theme_stylebox_override("normal", _make_style(bg, border, 8, 1, 9, 5))
	b.add_theme_stylebox_override("hover", _make_style(bg.lightened(0.12), border.lightened(0.2), 8, 1, 9, 5))
	b.add_theme_stylebox_override("pressed", _make_style(bg.darkened(0.12), border, 8, 1, 9, 5))
	b.add_theme_stylebox_override("disabled", _make_style(Color("#0f172a"), Color("#1e293b"), 8, 1, 9, 5))
	b.add_theme_color_override("font_disabled_color", Color("#475569"))
	b.pressed.connect(on_press)
	return b


func _build_hud() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Row 1: Compact, zero-overlap top header bar (50px tall)
	var top_bar := PanelContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_bottom = 50
	top_bar.add_theme_stylebox_override("panel", _make_style(Color(0.035, 0.05, 0.086, 0.96), Color("#1e293b"), 0, 1, 10, 6))
	root.add_child(top_bar)

	var hbox := HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override("separation", 6)
	top_bar.add_child(hbox)

	# Left cluster: Level selector with prev/next
	hbox.add_child(_mk_btn("‹", func(): GameState.prev_level(), Color("#1e293b"), Color("#475569"), Color.WHITE, 14))
	_title_btn = _mk_btn("Lvl 01/20", func(): _open_level_drawer("campaign"), Color("#0c4a6e"), Color("#38bdf8"), Color("#bae6fd"), 13)
	hbox.add_child(_title_btn)
	hbox.add_child(_mk_btn("›", func(): GameState.next_level(), Color("#1e293b"), Color("#475569"), Color.WHITE, 14))

	# Flexible spacer guarantees zero overlap between left & right clusters
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(spacer)

	# Right cluster: Only 4 crisp primary buttons! Everything else lives cleanly in Menu!
	_hint_btn = _mk_btn("Hint 3", func(): GameState.request_blueprint_hint(), Color("#083344"), Color("#06b6d4"), Color("#a5f3fc"), 12)
	hbox.add_child(_hint_btn)
	_undo_btn = _mk_btn("Undo", func(): GameState.undo(), Color("#1e293b"), Color("#475569"), Color("#bae6fd"), 12)
	hbox.add_child(_undo_btn)
	hbox.add_child(_mk_btn("Reset", func(): GameState.reset_level(), Color("#38bdf8"), Color("#7dd3fc"), Color("#090d16"), 12))
	_menu_btn = _mk_btn("Menu", _open_tools_menu, Color("#1e293b"), Color("#64748b"), Color.WHITE, 12)
	hbox.add_child(_menu_btn)

	# Row 2: Slim unboxed status telemetry strip directly under header (never touches Row 1!)
	var strip := PanelContainer.new()
	strip.set_anchors_preset(Control.PRESET_TOP_WIDE)
	strip.offset_top = 50
	strip.offset_bottom = 78
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_theme_stylebox_override("panel", _make_style(Color(0.035, 0.05, 0.086, 0.86), Color("#1e293b"), 0, 1, 10, 3))
	root.add_child(strip)

	_telemetry_lbl = Label.new()
	_telemetry_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_telemetry_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_telemetry_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_telemetry_lbl.clip_text = true
	_telemetry_lbl.add_theme_font_size_override("font_size", 12)
	_telemetry_lbl.add_theme_color_override("font_color", Color("#cbd5e1"))
	strip.add_child(_telemetry_lbl)

	# Row 3: Live top-center feedback / yell alert / hint-executed banner (starts cleanly at y=86)
	var banner_wrap := CenterContainer.new()
	banner_wrap.set_anchors_preset(Control.PRESET_TOP_WIDE)
	banner_wrap.offset_top = 86
	banner_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(banner_wrap)

	_banner_panel = PanelContainer.new()
	_banner_panel.visible = false
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_wrap.add_child(_banner_panel)

	_banner_lbl = Label.new()
	_banner_lbl.add_theme_font_size_override("font_size", 13)
	_banner_panel.add_child(_banner_lbl)

	# Bottom-Left Move Pad (touch + mouse friendly)
	var move_box := GridContainer.new()
	move_box.columns = 3
	move_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	move_box.offset_left = 18
	move_box.offset_top = -148
	move_box.offset_right = 182
	move_box.offset_bottom = -16
	move_box.add_theme_constant_override("h_separation", 4)
	move_box.add_theme_constant_override("v_separation", 4)
	root.add_child(move_box)
	move_box.add_child(Control.new())
	move_box.add_child(_mk_btn("↑", func(): GameState.nudge_selected(Vector3i(0, 0, -1)), Color("#064e3b"), Color("#34d399")))
	move_box.add_child(Control.new())
	move_box.add_child(_mk_btn("←", func(): GameState.nudge_selected(Vector3i(-1, 0, 0)), Color("#064e3b"), Color("#34d399")))
	move_box.add_child(_mk_btn("Tab", func(): GameState.cycle_selected_piece(), Color("#0f172a"), Color("#64748b"), Color("#e2e8f0"), 11))
	move_box.add_child(_mk_btn("→", func(): GameState.nudge_selected(Vector3i(1, 0, 0)), Color("#064e3b"), Color("#34d399")))
	move_box.add_child(Control.new())
	move_box.add_child(_mk_btn("↓", func(): GameState.nudge_selected(Vector3i(0, 0, 1)), Color("#064e3b"), Color("#34d399")))
	move_box.add_child(Control.new())

	# Bottom-Right 3-Axis Rotate Cluster
	var rot_box := HBoxContainer.new()
	rot_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	rot_box.offset_left = -224
	rot_box.offset_top = -62
	rot_box.offset_right = -18
	rot_box.offset_bottom = -18
	rot_box.add_theme_constant_override("separation", 6)
	root.add_child(rot_box)
	rot_box.add_child(_mk_btn("Rot X", func(): GameState.rotate_selected_piece("x"), Color("#0c4a6e"), Color("#38bdf8"), Color("#bae6fd"), 12))
	rot_box.add_child(_mk_btn("Rot Y", func(): GameState.rotate_selected_piece("y"), Color("#0c4a6e"), Color("#38bdf8"), Color("#bae6fd"), 12))
	rot_box.add_child(_mk_btn("Rot Z", func(): GameState.rotate_selected_piece("z"), Color("#0c4a6e"), Color("#38bdf8"), Color("#bae6fd"), 12))

	_modal_layer = Control.new()
	_modal_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_modal_layer)


func set_hover_feedback(fb: Dictionary) -> void:
	_hover_feedback = fb
	_update_banner()


func refresh() -> void:
	if GameState.active_level.is_empty():
		return
	var ws := GameState.win_status
	var lvl_num := str(GameState.active_level.get("number", "01"))
	_title_btn.text = "DAILY" if GameState.is_daily_mode else "Lvl %s/%d" % [lvl_num, LevelRepository.levels.size()]

	var sun_cfg := LevelRepository.get_sun_preset_config(GameState.sun_preset)
	var sun_short := str(sun_cfg.get("shortLabel", "Noon"))
	var angry := int(ws.get("angry_balconies_count", 0))
	var happy := int(ws.get("happy_balconies_count", 0))
	var total_b := GameState.window_coordinates.size()
	var bal_str := ("%d YELLING!" % angry) if angry > 0 else ("%d/%d OK" % [happy, total_b])

	var specials: Array[String] = []
	var blanks_l := int(ws.get("blank_blocks_in_staging", 0))
	var bridges_l := int(ws.get("bridge_plates_in_staging", 0))
	var mirrors_l := int(ws.get("mirrors_in_staging", 0))
	if blanks_l > 0: specials.append("Blank:%d" % blanks_l)
	if bridges_l > 0: specials.append("Bridge:%d" % bridges_l)
	if mirrors_l > 0: specials.append("Mirror:%d" % mirrors_l)
	var spec_txt := ("  ·  " + " ".join(specials)) if specials.size() > 0 else ""

	_telemetry_lbl.text = "%d/%d Blks  ·  M %d/%d  ·  %dF  ·  %s  ·  %s%s" % [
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
	_update_banner()


func _update_banner() -> void:
	if not GameState.active_hint.is_empty():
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
	_banner_panel.add_theme_stylebox_override("panel", _make_style(Color(bg.r, bg.g, bg.b, 0.94), border, 10, 1, 12, 5))
	_banner_panel.visible = true


func close_modals() -> void:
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
	panel.custom_minimum_size = Vector2(minf(float(max_w), 720.0), 0)
	panel.add_theme_stylebox_override("panel", _make_style(Color("#0f172a"), border, 16, 2, 16, 14))
	cc.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var t_lbl := Label.new()
	t_lbl.text = title
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.add_theme_font_size_override("font_size", 18)
	t_lbl.add_theme_color_override("font_color", Color.WHITE)
	hdr.add_child(t_lbl)
	hdr.add_child(_mk_btn("Close", close_modals))
	return vb


func _open_tools_menu() -> void:
	var vb := _create_modal_card("Site Tools & View", Color("#64748b"), 460)
	var ws := GameState.win_status
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(grid)

	var b_blank := _mk_btn("Blank Block (B): %d" % int(ws.get("blank_blocks_in_staging", 0)), func(): GameState.select_next_tool_by_shape("pipe-frame"); close_modals(), Color("#1e293b"), Color("#fbbf24"), Color("#fde68a"))
	var b_bridge := _mk_btn("Bridge Plate: %d" % int(ws.get("bridge_plates_in_staging", 0)), func(): GameState.select_next_tool_by_shape("bridge-plate"); close_modals(), Color("#1e293b"), Color("#f97316"), Color("#fed7aa"))
	var b_mirror := _mk_btn("Mirror Block: %d" % int(ws.get("mirrors_in_staging", 0)), func(): GameState.select_next_tool_by_shape("mirror-block"); close_modals(), Color("#1e293b"), Color("#facc15"), Color("#fef08a"))
	var b_rays := _mk_btn("Sun Rays (V): %s" % ("ON" if GameState.show_sun_rays else "OFF"), func(): GameState.toggle_sun_rays(); _open_tools_menu(), Color("#78350f") if GameState.show_sun_rays else Color("#1e293b"), Color("#fbbf24"))
	var b_cam := _mk_btn("Cycle Camera (G)", func(): if camera_rig: camera_rig.cycle_preset(); close_modals())
	var b_audio := _mk_btn("Audio (M): %s" % ("OFF" if SoundManager.is_muted else "ON"), func(): SoundManager.toggle_mute(); refresh(); _open_tools_menu(), Color("#064e3b") if not SoundManager.is_muted else Color("#1e293b"), Color("#10b981"))
	var b_levels := _mk_btn("Levels / Daily / Studio", func(): _open_level_drawer("campaign"), Color("#0c4a6e"), Color("#38bdf8"))
	var b_rules := _mk_btn("Field Manual (?)", _show_field_manual)

	for btn in [b_blank, b_bridge, b_mirror, b_rays, b_cam, b_audio, b_levels, b_rules]:
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(btn)


func _open_level_drawer(tab: String) -> void:
	var rank := ProgressStore.get_architect_rank()
	var vb := _create_modal_card("PrismGrid 3D — %s (%d★)" % [rank["title"], ProgressStore.get_total_earned_stars()], Color("#38bdf8"), 720)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	vb.add_child(tabs)
	tabs.add_child(_mk_btn("Campaign (20)", func(): _open_level_drawer("campaign"), Color("#0c4a6e") if tab == "campaign" else Color("#1e293b")))
	tabs.add_child(_mk_btn("Daily", func(): _open_level_drawer("daily"), Color("#78350f") if tab == "daily" else Color("#1e293b")))
	tabs.add_child(_mk_btn("Studio", func(): _open_level_drawer("studio"), Color("#064e3b") if tab == "studio" else Color("#1e293b")))
	tabs.add_child(_mk_btn("Trophies", func(): _open_level_drawer("trophies"), Color("#713f12") if tab == "trophies" else Color("#1e293b")))

	if tab == "campaign":
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size = Vector2(0, 300)
		vb.add_child(scroll)
		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		scroll.add_child(grid)
		for lvl in LevelRepository.levels:
			var lid := str(lvl["id"])
			var rec: Dictionary = ProgressStore.level_progress.get(lid, {})
			var st := int(rec.get("best_stars", 0))
			var btn := _mk_btn(
				"LVL %s %s\nCap %dF · Par %d" % [lvl["number"], "★".repeat(st) + "☆".repeat(3 - st), int(lvl["max_height"]), int(lvl["par_moves"])],
				func(): GameState.load_level_by_id(lid); close_modals(),
				Color("#0c4a6e") if lid == GameState.active_level_id else Color("#1e293b")
			)
			btn.custom_minimum_size = Vector2(158, 54)
			grid.add_child(btn)
	elif tab == "daily":
		var dk := LevelRepository.get_today_date_key()
		var lbl := Label.new()
		lbl.text = "Daily Architect Challenge (%s)\nCurrent Streak: %dd · Best: %dd" % [
			dk, int(ProgressStore.daily_progress.get("current_streak", 0)), int(ProgressStore.daily_progress.get("best_streak", 0))
		]
		lbl.add_theme_color_override("font_color", Color("#fde68a"))
		vb.add_child(lbl)
		vb.add_child(_mk_btn("Play Today's Challenge", func(): GameState.load_daily_challenge(dk); close_modals(), Color("#f59e0b"), Color("#fde68a"), Color("#090d16")))
	elif tab == "studio":
		var sl := Label.new()
		sl.text = "Crane Hoist Speed (current: %s)" % ProgressStore.crane_speed_mode.to_upper()
		vb.add_child(sl)
		var spd := HBoxContainer.new()
		vb.add_child(spd)
		for m in ["cinematic", "brisk", "express"]:
			spd.add_child(_mk_btn(m.capitalize(), func(): ProgressStore.set_crane_speed(m); _open_level_drawer("studio"), Color("#78350f") if ProgressStore.crane_speed_mode == m else Color("#1e293b")))
		var tl := Label.new()
		tl.text = "Tower Facade Themes (Career Points: %d)" % ProgressStore.get_career_star_points()
		vb.add_child(tl)
		var th_row := HBoxContainer.new()
		vb.add_child(th_row)
		for tid in ["cyan", "quartz", "emerald", "amber", "obsidian"]:
			var cfg: Dictionary = LevelRepository.glass_themes.get(tid, {})
			var req := int(cfg.get("unlockStars", 0))
			th_row.add_child(_mk_btn("%s (%d)" % [tid.capitalize(), req], func(): ProgressStore.set_theme(tid); GameState.state_changed.emit(); _open_level_drawer("studio"), Color("#0c4a6e") if ProgressStore.selected_theme == tid else Color("#1e293b")))
	else:
		var tgrid := GridContainer.new()
		tgrid.columns = 2
		tgrid.add_theme_constant_override("h_separation", 8)
		tgrid.add_theme_constant_override("v_separation", 8)
		vb.add_child(tgrid)
		for ach in LevelRepository.achievements:
			var got := ProgressStore.unlocked_achievements.has(str(ach["id"]))
			var l := Label.new()
			l.text = "%s %s\n%s" % ["[UNLOCKED]" if got else "[LOCKED]", ach["title"], ach["description"]]
			l.add_theme_color_override("font_color", Color("#fde68a") if got else Color("#94a3b8"))
			tgrid.add_child(l)


func _show_field_manual() -> void:
	var vb := _create_modal_card("Architectural Field Manual", Color("#38bdf8"), 640)
	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.text = "\n".join([
		"• Solid Blocks: Cast shadows. Keep them off sunny/VIP balconies — use them to cool Shade-Seekers!",
		"• Blank Blocks (B): Hollow steel frames let 100% of sunlight pass through to form glowing Light Tunnels.",
		"• Bridge Plates: Flat open-grate steel decks that span courtyard garden gaps so you can build right across them!",
		"• Mirror Blocks: Angled heliostats that bounce a golden sunbeam north (-Z) to rescue shaded balconies. Rotate with Rot Y!",
		"• Yelling Balconies: Shaded residents turn red, shake fists, pop speech bubbles, and yell!",
		"• Auto-Hint (H): Clicking Hint automatically rotates and moves a recommended block via the Tower Crane.",
		"• No Ghost Spots: Normal blocks must sit strictly on real concrete pads (or on top of a Bridge Plate!).",
	])
	body.add_theme_color_override("font_color", Color("#e2e8f0"))
	vb.add_child(body)


func _show_out_of_moves_modal() -> void:
	var vb := _create_modal_card("Out of Crane Moves", Color("#ef4444"), 460)
	var lbl := Label.new()
	lbl.text = "You used all %d moves. Undo to re-route your tower or retry cleanly." % GameState.max_moves
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(lbl)
	var row := HBoxContainer.new()
	vb.add_child(row)
	row.add_child(_mk_btn("Undo Move", func(): GameState.undo(); close_modals()))
	row.add_child(_mk_btn("Retry Level", func(): GameState.reset_level(); close_modals(), Color("#38bdf8"), Color("#7dd3fc"), Color("#090d16")))


func _show_level_complete_modal(summary: Dictionary) -> void:
	var stars := int(summary.get("stars", 1))
	var vb := _create_modal_card("Level Cleared!  %s" % ("★".repeat(stars) + "☆".repeat(3 - stars)), Color("#10b981"), 520)
	var lt := int(summary.get("light_tunnel_count", 0))
	var mr := int(GameState.win_status.get("mirror_rescued_balconies", []).size())
	var lines := [
		str(GameState.active_level.get("title", "")),
		"Moves: %d / %d Par  ·  Cap: %dF" % [int(summary["moves_count"]), int(summary["par_moves"]), GameState.max_height],
		"Balconies Happy: %d/%d" % [int(GameState.win_status["happy_balconies_count"]), GameState.window_coordinates.size()],
	]
	if lt > 0: lines.append("Light Tunnels via Blank Blocks: %d!" % lt)
	if mr > 0: lines.append("Balconies Rescued by Mirror Beams: %d!" % mr)
	var lbl := Label.new()
	lbl.text = "\n".join(lines)
	lbl.add_theme_color_override("font_color", Color("#d1fae5"))
	vb.add_child(lbl)

	var row := HBoxContainer.new()
	vb.add_child(row)
	row.add_child(_mk_btn("Inspect", close_modals))
	row.add_child(_mk_btn("Share", func():
		var sun_cfg := LevelRepository.get_sun_preset_config(GameState.sun_preset)
		DisplayServer.clipboard_set(ProgressStore.build_share_scorecard_text({
			"level_title": GameState.active_level.get("title", ""),
			"earned_stars": stars,
			"moves_count": summary["moves_count"],
			"par_moves": summary["par_moves"],
			"max_height": GameState.max_height,
			"sun_label": sun_cfg.get("shortLabel", "Noon"),
			"happy_balconies": GameState.win_status["happy_balconies_count"],
			"total_balconies": GameState.window_coordinates.size(),
		}))
	))
	row.add_child(_mk_btn("Replay", func(): GameState.reset_level(); close_modals()))
	row.add_child(_mk_btn("Next Level", func(): GameState.next_level(); close_modals(), Color("#10b981"), Color("#6ee7b7"), Color("#090d16")))

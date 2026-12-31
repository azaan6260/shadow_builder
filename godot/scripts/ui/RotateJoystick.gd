class_name RotateJoystick
extends Control

## Circular thumb-joystick control for 3-axis block rotation on mobile:
## - Drag or flick knob LEFT / RIGHT -> Rot Y (works for all blocks, Mirrors, & Bridge Plates)
## - Drag or flick knob UP / DOWN -> Rot X (blocked on flat Bridge Plates)
## - Tap ring labels (Y, X, or Z) or drag diagonally for quick one-hand rotating!
## Automatically dims X and Z when a flat Bridge Plate is selected.

signal rotate_axis_requested(axis: String)
signal rotate_axis_dir_requested(axis: String, dir: int)

const RADIUS := 104.0
const KNOB_RADIUS := 36.0
const DRAG_THRESHOLD := 38.0

var is_bridge_selected: bool = false:
	set(v):
		is_bridge_selected = v
		queue_redraw()

var has_selection: bool = false:
	set(v):
		has_selection = v
		queue_redraw()

var _knob_offset := Vector2.ZERO
var _dragging := false
var _triggered := false
var _active_touch_id := -1


func _init() -> void:
	custom_minimum_size = Vector2(RADIUS * 2.0, RADIUS * 2.0)
	size = Vector2(RADIUS * 2.0, RADIUS * 2.0)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _draw() -> void:
	var c := size * 0.5
	var base_alpha := 0.92 if has_selection else 0.62
	var accent := Color("#38bdf8") if has_selection else Color("#64748b")

	# Outer dark glass disc
	draw_circle(c, RADIUS, Color(0.035, 0.055, 0.10, base_alpha))
	draw_arc(c, RADIUS - 2.0, 0.0, TAU, 48, accent, 3.0, true)
	draw_arc(c, RADIUS * 0.56, 0.0, TAU, 36, Color(accent.r, accent.g, accent.b, 0.25), 2.0, true)

	# Directional labels around the ring
	var font := get_theme_default_font()
	if font:
		var y_col := Color("#fde047") if is_bridge_selected else Color("#e0f2fe")
		var x_col := Color("#475569") if is_bridge_selected else (Color("#bae6fd") if has_selection else Color("#94a3b8"))
		var z_col := Color("#475569") if is_bridge_selected else (Color("#7dd3fc") if has_selection else Color("#94a3b8"))
		draw_string(font, c + Vector2(-8, -RADIUS + 28), "X", HORIZONTAL_ALIGNMENT_CENTER, -1, 22, x_col)
		draw_string(font, c + Vector2(-RADIUS + 10, 8), "‹Y", HORIZONTAL_ALIGNMENT_CENTER, -1, 21, y_col)
		draw_string(font, c + Vector2(RADIUS - 34, 8), "Y›", HORIZONTAL_ALIGNMENT_CENTER, -1, 21, y_col)
		draw_string(font, c + Vector2(-8, RADIUS - 12), "Z", HORIZONTAL_ALIGNMENT_CENTER, -1, 22, z_col)

	# Draw connecting stem line
	draw_line(c, c + _knob_offset, Color(accent.r, accent.g, accent.b, 0.45), 5.0, true)

	# Movable thumb knob
	var kp := c + _knob_offset
	var k_col := Color("#0284c7") if _dragging else Color("#0c4a6e")
	var k_border := Color("#7dd3fc") if has_selection else Color("#475569")
	draw_circle(kp, KNOB_RADIUS, k_col)
	draw_arc(kp, KNOB_RADIUS - 1.5, 0.0, TAU, 32, k_border, 3.0, true)
	if font:
		draw_string(font, kp + Vector2(-20, 8), "ROT", HORIZONTAL_ALIGNMENT_CENTER, -1, 18, Color.WHITE)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION or _active_touch_id != -1:
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_begin_input(mb.position)
			else:
				_end_input(mb.position)
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION or _active_touch_id != -1:
			accept_event()
			return
		if _dragging:
			_update_input(mm.position)
			accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and _active_touch_id == -1:
			_active_touch_id = st.index
			_begin_input(st.position)
			accept_event()
		elif not st.pressed and st.index == _active_touch_id:
			_active_touch_id = -1
			_end_input(st.position)
			accept_event()
	elif event is InputEventScreenDrag and (event as InputEventScreenDrag).index == _active_touch_id:
		_update_input((event as InputEventScreenDrag).position)
		accept_event()


func _emit_from_delta(delta: Vector2) -> void:
	if delta.length() < 26.0:
		rotate_axis_requested.emit("y")
		rotate_axis_dir_requested.emit("y", 1)
	elif absf(delta.x) >= absf(delta.y):
		var dir := -1 if delta.x < 0.0 else 1
		rotate_axis_requested.emit("y")
		rotate_axis_dir_requested.emit("y", dir)
	elif delta.y < 0.0:
		rotate_axis_requested.emit("x")
		rotate_axis_dir_requested.emit("x", 1)
	else:
		rotate_axis_requested.emit("z")
		rotate_axis_dir_requested.emit("z", 1)


func _begin_input(local_pos: Vector2) -> void:
	_dragging = true
	_triggered = false
	_update_input(local_pos)


func _update_input(local_pos: Vector2) -> void:
	var c := size * 0.5
	var delta := local_pos - c
	var max_travel := RADIUS - KNOB_RADIUS - 8.0
	if delta.length() > max_travel:
		_knob_offset = delta.normalized() * max_travel
	else:
		_knob_offset = delta
	queue_redraw()

	if not _triggered and delta.length() >= DRAG_THRESHOLD:
		_triggered = true
		_emit_from_delta(delta)


func _end_input(local_pos: Vector2) -> void:
	if _dragging and not _triggered:
		var delta := local_pos - size * 0.5
		_emit_from_delta(delta)
	_dragging = false
	_triggered = false
	_knob_offset = Vector2.ZERO
	queue_redraw()

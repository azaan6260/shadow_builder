class_name CameraRig
extends Node3D

## Smooth isometric orthographic Camera3D rig supporting orbit drag, wheel/pinch zoom,
## responsive portrait/landscape framing, and preset camera cycling (G).

const CYCLE_ORDER := ["iso-ne", "iso-nw", "front", "top"]
const PRESET_VECTORS := {
	"iso-ne": {"pos": Vector3(12.0, 10.5, 13.0), "size": 9.2},
	"iso-nw": {"pos": Vector3(-12.0, 10.5, 13.0), "size": 9.2},
	"iso-se": {"pos": Vector3(12.0, 10.5, -12.0), "size": 9.2},
	"front": {"pos": Vector3(0.0, 0.5, 16.0), "size": 8.4},
	"top": {"pos": Vector3(0.01, 16.0, 0.8), "size": 9.0},
	"side": {"pos": Vector3(16.0, 0.5, 0.8), "size": 8.8},
}

var camera: Camera3D
var target := Vector3(0.0, 0.1, 0.2)
var current_preset := "iso-ne"
var _desired_pos := Vector3(12.0, 10.5, 13.0)
var _desired_size := 9.2
var _dragging := false
var _yaw := 0.74
var _pitch := 0.56
var _dist := 20.6
var _is_orbiting := false
var _touch_points := {}
var _prev_pinch_dist := 0.0
var drag_distance := 0.0
var home_orbit_active := false
var _home_base_yaw := 0.74
var _home_orbit_t := 0.0


func _ready() -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = _desired_size
	camera.near = 0.1
	camera.far = 200.0
	camera.position = _desired_pos
	add_child(camera)
	camera.look_at(target, Vector3.UP)
	_sync_angles_from_pos(_desired_pos)


func set_home_orbit(active: bool) -> void:
	home_orbit_active = active
	if active:
		_home_base_yaw = _yaw
		_home_orbit_t = 0.0
	else:
		set_preset(current_preset)


func cycle_preset() -> String:
	var idx := CYCLE_ORDER.find(current_preset)
	current_preset = CYCLE_ORDER[(idx + 1) % CYCLE_ORDER.size()]
	set_preset(current_preset)
	return current_preset


func set_preset(preset_id: String) -> void:
	var cfg: Dictionary = PRESET_VECTORS.get(preset_id, PRESET_VECTORS["iso-ne"])
	current_preset = preset_id
	_is_orbiting = false
	_desired_pos = cfg["pos"]
	_desired_size = float(cfg["size"])
	_sync_angles_from_pos(_desired_pos)


func _sync_angles_from_pos(pos: Vector3) -> void:
	var rel := pos - target
	_dist = maxf(6.0, rel.length())
	_pitch = clampf(asin(clampf(rel.y / _dist, -0.98, 0.98)), 0.12, 1.48)
	_yaw = atan2(rel.x, rel.z)


func _unhandled_input(event: InputEvent) -> void:
	if home_orbit_active:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_desired_size = maxf(3.8, _desired_size * 0.9)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_desired_size = minf(18.0, _desired_size * 1.1)
		elif mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
			if mb.pressed:
				drag_distance = 0.0
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION:
			return
		drag_distance += mm.relative.length()
		if drag_distance > 5.0:
			_is_orbiting = true
			_yaw -= mm.relative.x * 0.008
			_pitch = clampf(_pitch + mm.relative.y * 0.008, 0.15, 1.46)
			_update_orbit_desired()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touch_points[st.index] = st.position
			if _touch_points.size() == 1:
				drag_distance = 0.0
			elif _touch_points.size() == 2:
				var pts := _touch_points.values()
				_prev_pinch_dist = pts[0].distance_to(pts[1])
		else:
			_touch_points.erase(st.index)
			if _touch_points.size() < 2:
				_prev_pinch_dist = 0.0
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touch_points[sd.index] = sd.position
		if _touch_points.size() == 2:
			var pts := _touch_points.values()
			var d: float = pts[0].distance_to(pts[1])
			if _prev_pinch_dist > 1.0:
				_desired_size = clampf(_desired_size * (_prev_pinch_dist / maxf(1.0, d)), 3.8, 18.0)
			_prev_pinch_dist = d
		elif _touch_points.size() == 1:
			drag_distance += sd.relative.length()
			if drag_distance > 6.0:
				_is_orbiting = true
				_yaw -= sd.relative.x * 0.008
				_pitch = clampf(_pitch + sd.relative.y * 0.008, 0.15, 1.46)
				_update_orbit_desired()


func _update_orbit_desired() -> void:
	_desired_pos = target + Vector3(
		_dist * cos(_pitch) * sin(_yaw),
		_dist * sin(_pitch),
		_dist * cos(_pitch) * cos(_yaw)
	)


func _process(delta: float) -> void:
	if home_orbit_active:
		_home_orbit_t += delta
		_yaw = _home_base_yaw + sin(_home_orbit_t * 0.24) * 0.28
		_update_orbit_desired()
	var t := minf(1.0, delta * (3.0 if home_orbit_active else 9.0))
	camera.position = camera.position.lerp(_desired_pos, t)
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(1.0, vp.y)
	# Ensure full 7-unit tower span fits horizontally on narrow foldable covers (~0.39) without extreme zoom-out;
	# on square foldables (~0.83) and landscape tablets (>= 1.0), keep hero framing at 1.0x.
	var portrait_boost := clampf((7.3 / maxf(0.35, aspect)) / 9.2, 1.0, 2.02) if aspect < 1.0 else 1.0
	camera.size = lerpf(camera.size, _desired_size * portrait_boost, t)
	camera.look_at(target, Vector3.UP)

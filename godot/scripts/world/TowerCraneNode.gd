class_name TowerCraneNode
extends Node3D

## Physical 3D Hammerhead Tower Crane synchronized in lockstep with hoisted blocks.
## Supports Cinematic (1x), Brisk (1.8x), and Express (3x) speed modes.

const CRANE_JIB_Y := 5.45
const CRANE_REST_Y := 4.45
const CRANE_PIVOT_X := -2.75
const CRANE_PIVOT_Z := 0.25

signal transfer_finished(piece_id: String, landing_pos: Vector3, radius: float)

var _slew_group: Node3D
var _trolley_group: Node3D
var _cable_l: MeshInstance3D
var _cable_r: MeshInstance3D
var _hook_block: MeshInstance3D
var _hook_pos := Vector3(0.0, CRANE_REST_Y, 1.5)
var _active_tween: Tween


func _ready() -> void:
	_build_crane_geometry()
	_apply_hook_transform(_hook_pos)


func _build_crane_geometry() -> void:
	var yellow := StandardMaterial3D.new()
	yellow.albedo_color = Color("#eab308")
	yellow.roughness = 0.45
	yellow.metallic = 0.35

	var dark_steel := StandardMaterial3D.new()
	dark_steel.albedo_color = Color("#1e293b")
	dark_steel.roughness = 0.4
	dark_steel.metallic = 0.72

	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color("#64748b")
	concrete.roughness = 0.85

	var mast_root := Node3D.new()
	mast_root.position = Vector3(CRANE_PIVOT_X, 0.0, CRANE_PIVOT_Z)
	add_child(mast_root)

	# Concrete footing
	var foot := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(1.15, 0.28, 1.15)
	foot.mesh = fm
	foot.material_override = concrete
	foot.position = Vector3(0.0, PuzzleRules.FLOOR_WORLD_Y + 0.14, 0.0)
	mast_root.add_child(foot)

	# 4 Vertical mast chords
	var mast_h := CRANE_JIB_Y - PuzzleRules.FLOOR_WORLD_Y
	var mast_mid_y := (CRANE_JIB_Y + PuzzleRules.FLOOR_WORLD_Y) * 0.5
	var chord_mesh := BoxMesh.new()
	chord_mesh.size = Vector3(0.08, mast_h, 0.08)
	for cx in [-0.26, 0.26]:
		for cz in [-0.26, 0.26]:
			var ch := MeshInstance3D.new()
			ch.mesh = chord_mesh
			ch.material_override = yellow
			ch.position = Vector3(cx, mast_mid_y, cz)
			ch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mast_root.add_child(ch)

	# Slewing upper assembly
	_slew_group = Node3D.new()
	_slew_group.position = Vector3(0.0, CRANE_JIB_Y, 0.0)
	mast_root.add_child(_slew_group)

	# Operator cab
	var cab := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.62, 0.56, 0.46)
	cab.mesh = cm
	var cab_mat := StandardMaterial3D.new()
	cab_mat.albedo_color = Color("#f8fafc")
	cab.material_override = cab_mat
	cab.position = Vector3(0.25, -0.05, 0.48)
	_slew_group.add_child(cab)

	# Forward Jib Boom (+X)
	var jib := MeshInstance3D.new()
	var jm := BoxMesh.new()
	jm.size = Vector3(8.8, 0.26, 0.44)
	jib.mesh = jm
	jib.material_override = yellow
	jib.position = Vector3(4.4, 0.14, 0.0)
	jib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_slew_group.add_child(jib)

	# Counter-Jib + Counterweights (-X)
	var cjib := MeshInstance3D.new()
	var cjm := BoxMesh.new()
	cjm.size = Vector3(2.6, 0.22, 0.46)
	cjib.mesh = cjm
	cjib.material_override = yellow
	cjib.position = Vector3(-1.3, 0.08, 0.0)
	_slew_group.add_child(cjib)

	var cw_mesh := BoxMesh.new()
	cw_mesh.size = Vector3(0.28, 0.58, 0.62)
	for wx in [-2.25, -1.9, -1.55]:
		var cw := MeshInstance3D.new()
		cw.mesh = cw_mesh
		cw.material_override = concrete
		cw.position = Vector3(wx, 0.28, 0.0)
		_slew_group.add_child(cw)

	# Peak Apex
	var peak := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.48, 1.45, 0.48)
	peak.mesh = pm
	peak.material_override = yellow
	peak.position = Vector3(0.0, 0.72, 0.0)
	_slew_group.add_child(peak)

	# Sliding Trolley
	_trolley_group = Node3D.new()
	_slew_group.add_child(_trolley_group)

	var cart := MeshInstance3D.new()
	var cart_m := BoxMesh.new()
	cart_m.size = Vector3(0.58, 0.16, 0.52)
	cart.mesh = cart_m
	cart.material_override = dark_steel
	cart.position = Vector3(0.0, -0.06, 0.0)
	_trolley_group.add_child(cart)

	var cable_mat := StandardMaterial3D.new()
	cable_mat.albedo_color = Color("#334155")
	var cable_m := CylinderMesh.new()
	cable_m.top_radius = 0.02
	cable_m.bottom_radius = 0.02
	cable_m.height = 1.0

	_cable_l = MeshInstance3D.new()
	_cable_l.mesh = cable_m
	_cable_l.material_override = cable_mat
	_cable_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trolley_group.add_child(_cable_l)

	_cable_r = MeshInstance3D.new()
	_cable_r.mesh = cable_m
	_cable_r.material_override = cable_mat
	_cable_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trolley_group.add_child(_cable_r)

	_hook_block = MeshInstance3D.new()
	var hbm := BoxMesh.new()
	hbm.size = Vector3(0.32, 0.18, 0.24)
	_hook_block.mesh = hbm
	_hook_block.material_override = yellow
	_hook_block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trolley_group.add_child(_hook_block)


const HOLD_LIFT_HEIGHT := 0.92

var _held_piece_id: String = ""
var _held_piece_node: Node3D = null
var _held_half_h: float = 0.28
var _held_base_center: Vector3 = Vector3.ZERO
var _is_bobbing_hold: bool = false
var _is_latched: bool = false
var _bob_time: float = 0.0


func _process(delta: float) -> void:
	if _is_bobbing_hold and _is_latched and _held_piece_node and is_instance_valid(_held_piece_node):
		_bob_time += delta
		var target_c := Vector3(
			_held_base_center.x,
			_held_base_center.y + HOLD_LIFT_HEIGHT + sin(_bob_time * 2.6) * 0.04,
			_held_base_center.z
		)
		var hook_y := target_c.y + _held_half_h + 0.12
		_apply_hook_transform(Vector3(target_c.x, hook_y, target_c.z))
		_held_piece_node.position = target_c


func is_holding(piece_id: String) -> bool:
	return _held_piece_id != "" and _held_piece_id == piece_id


func get_held_world_center() -> Vector3:
	if not _is_latched:
		return _held_base_center
	return Vector3(_hook_pos.x, _hook_pos.y - _held_half_h - 0.12, _hook_pos.z)


func rebind_held_node(piece_node: Node3D, half_h: float) -> void:
	_held_piece_node = piece_node
	_held_half_h = half_h
	if is_instance_valid(piece_node):
		piece_node.position = get_held_world_center()


func cancel_hold_immediate() -> void:
	if _active_tween and _active_tween.is_valid():
		_active_tween.kill()
	_is_bobbing_hold = false
	_is_latched = false
	_held_piece_id = ""
	_held_piece_node = null
	SoundManager.stop_crane_motor()


func pick_up_and_hold(piece_id: String, piece_node: Node3D, base_center: Vector3, half_h: float, speed_mode: String) -> void:
	if _active_tween and _active_tween.is_valid():
		_active_tween.kill()
	# If switching directly from another suspended block, snap the old one cleanly down before grabbing the new one
	if _held_piece_node and is_instance_valid(_held_piece_node) and _held_piece_id != piece_id:
		_held_piece_node.position = _held_base_center

	_is_bobbing_hold = false
	_is_latched = false
	_held_piece_id = piece_id
	_held_piece_node = piece_node
	_held_base_center = base_center
	_held_half_h = half_h
	_bob_time = 0.0

	var s := 0.42 if speed_mode == "express" else 0.65 if speed_mode == "brisk" else 1.0
	var latch_hook := Vector3(base_center.x, base_center.y + half_h + 0.12, base_center.z)
	var hold_center := Vector3(base_center.x, base_center.y + HOLD_LIFT_HEIGHT, base_center.z)
	var hold_hook := Vector3(hold_center.x, hold_center.y + half_h + 0.12, hold_center.z)

	_active_tween = create_tween()
	_active_tween.tween_callback(func(): SoundManager.start_crane_motor(0.92))
	_active_tween.tween_method(_apply_hook_transform, _hook_pos, Vector3(base_center.x, maxf(CRANE_REST_Y, hold_hook.y + 0.4), base_center.z), 0.20 * s).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_active_tween.tween_callback(func(): SoundManager.set_crane_motor_pitch(0.84))
	_active_tween.tween_method(_apply_hook_transform, Vector3(base_center.x, maxf(CRANE_REST_Y, hold_hook.y + 0.4), base_center.z), latch_hook, 0.14 * s)
	_active_tween.tween_callback(func():
		_is_latched = true
		SoundManager.play_crane_latch()
		SoundManager.set_crane_motor_pitch(1.28)
	)
	_active_tween.tween_method(func(v: Vector3):
		_apply_hook_transform(v)
		if _held_piece_node and is_instance_valid(_held_piece_node):
			_held_piece_node.position = Vector3(v.x, v.y - _held_half_h - 0.12, v.z)
	, latch_hook, hold_hook, 0.22 * s).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_active_tween.tween_callback(func():
		SoundManager.stop_crane_motor()
		_is_bobbing_hold = true
	)


func release_held(speed_mode: String) -> void:
	if _held_piece_id == "":
		return
	var was_latched := _is_latched
	if _active_tween and _active_tween.is_valid():
		_active_tween.kill()
	_is_bobbing_hold = false
	_is_latched = false
	var rel_node := _held_piece_node
	var rel_base := _held_base_center
	var rel_hh := _held_half_h
	_held_piece_id = ""
	_held_piece_node = null
	if not was_latched:
		if rel_node and is_instance_valid(rel_node):
			rel_node.position = rel_base
		SoundManager.stop_crane_motor()
		return

	var s := 0.42 if speed_mode == "express" else 0.65 if speed_mode == "brisk" else 1.0
	var start_hook := _hook_pos
	var drop_hook := Vector3(rel_base.x, rel_base.y + rel_hh + 0.12, rel_base.z)

	_active_tween = create_tween()
	_active_tween.tween_callback(func(): SoundManager.start_crane_motor(0.84))
	_active_tween.tween_method(func(v: Vector3):
		_apply_hook_transform(v)
		if rel_node and is_instance_valid(rel_node):
			rel_node.position = Vector3(v.x, v.y - rel_hh - 0.12, v.z)
	, start_hook, drop_hook, 0.18 * s).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_active_tween.tween_callback(func():
		SoundManager.play_crane_drop_thud()
		SoundManager.set_crane_motor_pitch(1.12)
		if rel_node and is_instance_valid(rel_node):
			rel_node.position = rel_base
	)
	_active_tween.tween_method(_apply_hook_transform, drop_hook, Vector3(rel_base.x, CRANE_REST_Y, rel_base.z), 0.16 * s)
	_active_tween.tween_callback(func(): SoundManager.stop_crane_motor())


func hover_above(world_center: Vector3) -> void:
	if _active_tween and _active_tween.is_valid():
		return
	if _held_piece_id != "":
		return
	var tw := create_tween()
	tw.tween_method(_apply_hook_transform, _hook_pos, Vector3(world_center.x, CRANE_REST_Y, world_center.z), 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func run_transfer(piece_node: Node3D, op: Dictionary, speed_mode: String) -> void:
	var target_pid := str(op["piece_id"])
	var already_held := (_held_piece_id != "" and _held_piece_id == target_pid and _is_latched)
	if _active_tween and _active_tween.is_valid():
		_active_tween.kill()
	# If transferring a different block (e.g., auto-Hint), settle the old suspended block cleanly first
	if not already_held and _held_piece_node and is_instance_valid(_held_piece_node):
		_held_piece_node.position = _held_base_center
	_is_bobbing_hold = false
	_is_latched = false
	_held_piece_id = ""
	_held_piece_node = null

	var spacing := PuzzleRules.BLOCK_SPACING
	var dims: Vector3i = op["dims"]
	var from_c: Vector3 = op.get("from_visual_center", PuzzleRules.get_piece_world_center(op["from_pos"], dims, spacing))
	var to_c: Vector3 = op.get("to_visual_center", PuzzleRules.get_piece_world_center(op["to_pos"], dims, spacing))
	var half_h := float(op.get("visual_half_h", float(dims.y) * spacing * 0.5))
	var s := 0.36 if speed_mode == "express" else 0.58 if speed_mode == "brisk" else 1.0
	var lift_y := maxf(from_c.y + (HOLD_LIFT_HEIGHT if already_held else 0.0), to_c.y) + (0.95 if speed_mode == "express" else 1.3 if speed_mode == "brisk" else 1.75)

	_active_tween = create_tween()
	var start_center := Vector3(_hook_pos.x, _hook_pos.y - half_h - 0.12, _hook_pos.z) if already_held else from_c
	piece_node.position = start_center

	if already_held:
		# Already suspended on the hook — hoist straight up from midair and slew directly to target!
		var cur_hook := Vector3(start_center.x, start_center.y + half_h + 0.12, start_center.z)
		var top_hook_y := maxf(cur_hook.y, lift_y + half_h + 0.12)
		var top_from_hook := Vector3(cur_hook.x, top_hook_y, cur_hook.z)
		_active_tween.tween_callback(func(): SoundManager.start_crane_motor(1.26))
		_active_tween.tween_method(func(v: Vector3):
			_apply_hook_transform(v)
			if is_instance_valid(piece_node):
				piece_node.position = Vector3(v.x, v.y - half_h - 0.12, v.z)
		, cur_hook, top_from_hook, 0.16 * s)
	else:
		# Full pickup sequence (e.g., auto-executed Hint or D-pad jump)
		_active_tween.tween_callback(func(): SoundManager.start_crane_motor(0.94))
		_active_tween.tween_method(_apply_hook_transform, _hook_pos, Vector3(from_c.x, CRANE_REST_Y, from_c.z), 0.24 * s).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_active_tween.tween_callback(func(): SoundManager.set_crane_motor_pitch(0.84))
		_active_tween.tween_method(_apply_hook_transform, Vector3(from_c.x, CRANE_REST_Y, from_c.z), Vector3(from_c.x, from_c.y + half_h + 0.12, from_c.z), 0.16 * s)
		_active_tween.tween_callback(func():
			SoundManager.play_crane_latch()
			SoundManager.set_crane_motor_pitch(1.34)
		)
		_active_tween.tween_method(func(v: Vector3):
			_apply_hook_transform(v)
			if is_instance_valid(piece_node):
				piece_node.position = Vector3(v.x, v.y - half_h - 0.12, v.z)
		, Vector3(from_c.x, from_c.y + half_h + 0.12, from_c.z), Vector3(from_c.x, lift_y + half_h + 0.12, from_c.z), 0.22 * s)

	# 4. Slew horizontally with block
	_active_tween.tween_callback(func(): SoundManager.set_crane_motor_pitch(1.12))
	_active_tween.tween_method(func(v: Vector3):
		_apply_hook_transform(v)
		if is_instance_valid(piece_node):
			piece_node.position = Vector3(v.x, v.y - half_h - 0.12, v.z)
	, Vector3(from_c.x, lift_y + half_h + 0.12, from_c.z), Vector3(to_c.x, lift_y + half_h + 0.12, to_c.z), 0.30 * s).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	# 5. Lower to final flush gravity-settled position
	_active_tween.tween_callback(func(): SoundManager.set_crane_motor_pitch(0.84))
	_active_tween.tween_method(func(v: Vector3):
		_apply_hook_transform(v)
		if is_instance_valid(piece_node):
			piece_node.position = Vector3(v.x, v.y - half_h - 0.12, v.z)
	, Vector3(to_c.x, lift_y + half_h + 0.12, to_c.z), Vector3(to_c.x, to_c.y + half_h + 0.12, to_c.z), 0.24 * s).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# 6. Landing thud + callback
	_active_tween.tween_callback(func():
		SoundManager.play_crane_drop_thud()
		SoundManager.set_crane_motor_pitch(1.16)
		if is_instance_valid(piece_node):
			piece_node.position = to_c
		transfer_finished.emit(str(op["piece_id"]), Vector3(to_c.x, to_c.y - half_h, to_c.z), float(maxi(dims.x, dims.z)) * spacing * 0.72)
	)
	# 7. Retract empty hook & wind down motor whine
	_active_tween.tween_method(_apply_hook_transform, Vector3(to_c.x, to_c.y + half_h + 0.12, to_c.z), Vector3(to_c.x, CRANE_REST_Y, to_c.z), 0.18 * s)
	_active_tween.tween_callback(func(): SoundManager.stop_crane_motor())


func _apply_hook_transform(world_pos: Vector3) -> void:
	_hook_pos = world_pos
	if _slew_group == null:
		return
	var dx := world_pos.x - CRANE_PIVOT_X
	var dz := world_pos.z - CRANE_PIVOT_Z
	_slew_group.rotation.y = atan2(-dz, dx)
	_trolley_group.position = Vector3(sqrt(dx * dx + dz * dz), 0.0, 0.0)
	var cable_len := maxf(0.1, CRANE_JIB_Y - world_pos.y)
	_cable_l.position = Vector3(-0.1, -cable_len * 0.5, 0.0)
	_cable_l.scale = Vector3(1.0, cable_len, 1.0)
	_cable_r.position = Vector3(0.1, -cable_len * 0.5, 0.0)
	_cable_r.scale = Vector3(1.0, cable_len, 1.0)
	_hook_block.position = Vector3(0.0, -cable_len, 0.0)

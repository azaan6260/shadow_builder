class_name WorldBuilder
extends Node3D

## Builds & updates the full native 3D PrismGrid scene:
## - Dynamic Sun DirectionalLight3D + Sky/Fog atmosphere (Morning E / Noon / Golden W)
## - Neighboring Residential Towers with yelling BalconyNodes & volumetric sun-ray corridors
## - Buildable concrete pads vs restricted courtyard gardens + staging apron
## - Zoning height cap laser plane
## - Exact 4-corner angled parallelogram floor shadows & pre-lock hover previews
## - Golden pass-through preview rays for hollow Blank Blocks ('pipe-frame')
## - TowerCraneNode with lockstep hoisting & landing shockwave ring

signal hover_shadow_feedback(feedback: Dictionary)

const WALL_Z := -3.22 * PuzzleRules.BLOCK_SPACING

var camera_rig: CameraRig
var _env_node: WorldEnvironment
var _sun_light: DirectionalLight3D
var _sun_beacon: MeshInstance3D
var _crane: TowerCraneNode

var _static_stage_root: Node3D
var _balconies_root: Node3D
var _rays_root: Node3D
var _pieces_root: Node3D
var _shadows_root: Node3D
var _preview_root: Node3D
var _mirror_beams_root: Node3D
var _tutorial_root: Node3D
var _tut_guide: Dictionary = {}
var _tut_arrow: Node3D
var _tut_ring: MeshInstance3D
var _tut_label: Label3D
var _tut_time: float = 0.0
var _tut_base_y: float = 0.0

var _balcony_nodes: Dictionary = {} # "x-y" -> BalconyNode
var _piece_nodes: Dictionary = {}   # piece_id -> Node3D
var _hovered_col: Vector2i = Vector2i(-999, -999)
var _hovered_prefer_left: bool = false
var _hovered_prefer_back: bool = false
var _active_transfer_piece_id: String = ""


func _ready() -> void:
	_setup_environment()
	_static_stage_root = Node3D.new(); add_child(_static_stage_root)
	_balconies_root = Node3D.new(); add_child(_balconies_root)
	_rays_root = Node3D.new(); add_child(_rays_root)
	_mirror_beams_root = Node3D.new(); add_child(_mirror_beams_root)
	_shadows_root = Node3D.new(); add_child(_shadows_root)
	_preview_root = Node3D.new(); add_child(_preview_root)
	_pieces_root = Node3D.new(); add_child(_pieces_root)
	_tutorial_root = Node3D.new(); add_child(_tutorial_root)

	var city := CityEnvironment.new()
	add_child(city)

	_crane = TowerCraneNode.new()
	_crane.transfer_finished.connect(_on_crane_transfer_finished)
	add_child(_crane)

	GameState.level_loaded.connect(func(_lvl): rebuild_all())
	GameState.state_changed.connect(_on_game_state_changed)
	GameState.crane_transfer_requested.connect(_on_crane_transfer_requested)
	GameState.selection_changed.connect(_on_selection_changed)
	GameState.level_cleared.connect(func(_s): set_tutorial_guide({"mode": "none"}); _spawn_confetti_burst())

	rebuild_all()


var _sky_mat: ProceduralSkyMaterial
var _fill_light: DirectionalLight3D


func _setup_environment() -> void:
	_env_node = WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sky_top_color = Color("#1d6fd6")
	_sky_mat.sky_horizon_color = Color("#93d5fb")
	_sky_mat.ground_horizon_color = Color("#cbd5e1")
	_sky_mat.ground_bottom_color = Color("#4d6b53")
	_sky_mat.sun_angle_max = 18.0
	_sky_mat.sun_curve = 0.08
	sky.sky_material = _sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.85
	env.ambient_light_energy = 0.36
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# Keep fog OFF so orthographic camera angles never wash colors out to grey!
	env.fog_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.72
	_env_node.environment = env
	add_child(_env_node)

	_sun_light = DirectionalLight3D.new()
	_sun_light.shadow_enabled = true
	_sun_light.directional_shadow_max_distance = 24.0
	_sun_light.shadow_bias = 0.008
	_sun_light.shadow_normal_bias = 0.35
	_sun_light.light_energy = 1.0
	add_child(_sun_light)

	# Gentle sky-blue bounce fill from back-left so shaded faces stay rich & readable, never muddy grey
	_fill_light = DirectionalLight3D.new()
	_fill_light.shadow_enabled = false
	_fill_light.light_color = Color("#93c5fd")
	_fill_light.light_energy = 0.26
	_fill_light.look_at_from_position(Vector3(-12.0, 9.0, -10.0), Vector3.ZERO, Vector3.UP)
	add_child(_fill_light)

	_sun_beacon = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.35
	sm.height = 2.7
	_sun_beacon.mesh = sm
	var s_mat := StandardMaterial3D.new()
	s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s_mat.albedo_color = Color("#fef08a")
	_sun_beacon.material_override = s_mat
	_sun_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sun_beacon)


func _apply_sun_atmosphere() -> void:
	var cfg := LevelRepository.get_sun_preset_config(GameState.sun_preset)
	var sun_col := Color(str(cfg.get("sunColor", "#fffbeb")))
	if _sky_mat:
		if GameState.sun_preset == "afternoon":
			_sky_mat.sky_top_color = Color("#2563eb")
			_sky_mat.sky_horizon_color = Color("#fdba74")
			_sky_mat.ground_horizon_color = Color("#fed7aa")
			_fill_light.light_color = Color("#c4b5fd")
			_fill_light.light_energy = 0.28
		elif GameState.sun_preset == "morning":
			_sky_mat.sky_top_color = Color("#1e6fe0")
			_sky_mat.sky_horizon_color = Color("#bfdbfe")
			_sky_mat.ground_horizon_color = Color("#e0f2fe")
			_fill_light.light_color = Color("#bae6fd")
			_fill_light.light_energy = 0.28
		else:
			_sky_mat.sky_top_color = Color("#1d6fd6")
			_sky_mat.sky_horizon_color = Color("#93d5fb")
			_sky_mat.ground_horizon_color = Color("#dbeafe")
			_fill_light.light_color = Color("#93c5fd")
			_fill_light.light_energy = 0.26

	_sun_light.light_color = sun_col
	_sun_light.light_energy = float(cfg.get("sunIntensity", 2.0)) * 0.56
	var sun_pos := GameState.sun_position
	_sun_light.look_at_from_position(sun_pos, Vector3.ZERO, Vector3.UP)
	_sun_beacon.position = sun_pos.normalized() * 28.0
	_sun_beacon.position.y = maxf(8.2, _sun_beacon.position.y)


var _last_balcony_sig: String = ""


func _compute_balcony_sig() -> String:
	var ws := GameState.win_status
	return "%s|%s|%s|%s|%s|%s|%s" % [
		GameState.active_level_id,
		str(GameState.show_sun_rays),
		str(ws.get("blocked_window_set", {}).keys().size()),
		str(ws.get("angry_balcony_set", {}).keys()),
		str(ws.get("light_tunnel_balcony_set", {}).keys()),
		str(ws.get("mirror_rescued_set", {}).keys()),
		str(GameState.sun_preset),
	]


func rebuild_all() -> void:
	_crane.cancel_hold_immediate()
	_apply_sun_atmosphere()
	_rebuild_stage()
	_rebuild_balconies_and_rays()
	_last_balcony_sig = _compute_balcony_sig()
	_rebuild_pieces()
	_rebuild_shadows()
	_rebuild_mirror_beams()
	_update_preview()


func _on_game_state_changed() -> void:
	var sig := _compute_balcony_sig()
	if sig != _last_balcony_sig:
		_last_balcony_sig = sig
		_rebuild_balconies_and_rays()
	if _active_transfer_piece_id == "":
		_rebuild_pieces()
	_rebuild_shadows()
	_rebuild_mirror_beams()
	_update_preview()


func _on_selection_changed(piece_id: String) -> void:
	if piece_id != "":
		var p := GameState.get_piece(piece_id)
		if not p.is_empty():
			# Ensure freshly rebuilt node exists (with selected electric cyan highlight) before lifting!
			if _active_transfer_piece_id == "":
				_rebuild_pieces()
			var node: Node3D = _piece_nodes.get(piece_id, null)
			if node and is_instance_valid(node):
				var vis_centers := PuzzleRules.compute_all_piece_visual_centers(GameState.pieces)
				var base_c: Vector3 = vis_centers.get(piece_id, PuzzleRules.get_piece_world_center(p["position"], p["dims"]))
				var half_h := PuzzleRules.get_piece_visual_height(p) * 0.5
				_crane.pick_up_and_hold(piece_id, node, base_c, half_h, ProgressStore.crane_speed_mode)
	else:
		if _active_transfer_piece_id == "":
			_crane.release_held(ProgressStore.crane_speed_mode)
	_update_preview()


func _on_crane_transfer_requested(op: Dictionary) -> void:
	var pid := str(op["piece_id"])
	_active_transfer_piece_id = pid
	if _tutorial_root:
		_tutorial_root.visible = false
	var node: Node3D = _piece_nodes.get(pid, null)
	if node == null or not is_instance_valid(node):
		_rebuild_pieces()
		node = _piece_nodes.get(pid, null)
	if node:
		_crane.run_transfer(node, op, ProgressStore.crane_speed_mode)
	else:
		_active_transfer_piece_id = ""
		GameState.notify_crane_transfer_complete()


func _on_crane_transfer_finished(_piece_id: String, landing_pos: Vector3, radius: float) -> void:
	_active_transfer_piece_id = ""
	_spawn_landing_ring(landing_pos, radius)
	_spawn_landing_dust(landing_pos, radius)
	_rebuild_pieces()
	GameState.notify_crane_transfer_complete()
	if _tutorial_root:
		_tutorial_root.visible = true
	if not _tut_guide.is_empty():
		_rebuild_tutorial_guide()


func _process(delta: float) -> void:
	if _tutorial_root == null or not _tutorial_root.visible or _tut_guide.is_empty():
		return
	_tut_time += delta
	var bob := sin(_tut_time * 4.4) * 0.14
	var pulse := 1.0 + sin(_tut_time * 5.2) * 0.10
	if _tut_arrow and is_instance_valid(_tut_arrow):
		_tut_arrow.position.y = _tut_base_y + bob
	if _tut_label and is_instance_valid(_tut_label):
		_tut_label.position.y = _tut_base_y + 0.62 + bob
	if _tut_ring and is_instance_valid(_tut_ring):
		_tut_ring.scale = Vector3(pulse, 1.0, pulse)


func set_tutorial_guide(guide: Dictionary) -> void:
	_tut_guide = guide.duplicate(true)
	_rebuild_tutorial_guide()


func _rebuild_tutorial_guide() -> void:
	if _tutorial_root == null:
		return
	_clear_children(_tutorial_root)
	_tut_arrow = null
	_tut_ring = null
	_tut_label = null
	_tut_time = 0.0

	var mode := str(_tut_guide.get("mode", "none"))
	if mode == "none" or mode == "" or GameState.is_crane_animating or _active_transfer_piece_id != "":
		_tutorial_root.visible = false
		return

	var pid := str(_tut_guide.get("piece_id", ""))
	var piece := GameState.get_piece(pid)
	if piece.is_empty():
		_tutorial_root.visible = false
		return

	_tutorial_root.visible = true
	var sp := PuzzleRules.BLOCK_SPACING

	if mode == "select" or mode == "rotate":
		var vis_centers := PuzzleRules.compute_all_piece_visual_centers(GameState.pieces)
		var center: Vector3 = vis_centers.get(pid, PuzzleRules.get_piece_world_center(piece["position"], piece["dims"]))
		var dims: Vector3i = piece["dims"]
		var vh := PuzzleRules.get_piece_visual_height(piece)
		var col := Color("#fde047") if mode == "select" else Color("#38bdf8")
		var badge := "TAP" if mode == "select" else "ROTATE"
		var outline_col := Color("#0b1628") if mode == "select" else Color("#082f49")
		var fg_col := Color("#fef9c3") if mode == "select" else Color("#e0f2fe")

		# Ground/base pulsing ring
		var ring_r := maxf(float(maxi(dims.x, dims.z)) * sp * 0.62, 0.56)
		_tut_ring = _create_tut_ring(ring_r, col)
		_tut_ring.position = Vector3(center.x, center.y - vh * 0.5 + 0.04, center.z)
		_tutorial_root.add_child(_tut_ring)

		# Crisp corner-highlight wire box around the target block
		var wire := BlockMeshFactory._create_wire_box(
			Vector3(float(dims.x) * sp * 0.98 + 0.08, vh + 0.08, float(dims.z) * sp * 0.98 + 0.08),
			col, col, 0.22
		)
		wire.position = center
		for c in wire.get_children():
			if c is MeshInstance3D:
				c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var bm := c.material_override as StandardMaterial3D
				if bm:
					bm.no_depth_test = true
					bm.render_priority = 20
		_tutorial_root.add_child(wire)

		# Bouncing arrow + label floating above block
		_tut_base_y = center.y + vh * 0.5 + 0.52
		_tut_arrow = _create_tut_arrow(col)
		_tut_arrow.position = Vector3(center.x, _tut_base_y, center.z)
		_tutorial_root.add_child(_tut_arrow)

		_tut_label = _create_tut_label(badge, fg_col, outline_col)
		_tut_label.position = Vector3(center.x, _tut_base_y + 0.62, center.z)
		_tutorial_root.add_child(_tut_label)

		# Generous tap helper collider on the floating arrow/beacon so small blocks are effortless to tap
		if mode == "select":
			var sb := StaticBody3D.new()
			sb.set_meta("tutorial_select_piece_id", pid)
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(maxf(float(dims.x) * sp * 1.15, 0.95), vh + 1.5, maxf(float(dims.z) * sp * 1.15, 0.95))
			cs.shape = bs
			sb.add_child(cs)
			sb.position = Vector3(center.x, center.y + 0.55, center.z)
			_tutorial_root.add_child(sb)
		return

	if mode == "place":
		var tpos: Vector3i = _tut_guide.get("target_pos", piece["position"])
		var tdims: Vector3i = _tut_guide.get("target_dims", piece["dims"])
		var sim_pieces: Array[Dictionary] = []
		for p in GameState.pieces:
			if p["id"] == pid:
				var np: Dictionary = p.duplicate(true)
				np["position"] = tpos
				np["dims"] = tdims
				sim_pieces.append(np)
			else:
				sim_pieces.append(p)
		var settled_sim := PuzzleRules.settle_pieces_with_gravity(sim_pieces)
		var sim_vis := PuzzleRules.compute_all_piece_visual_centers(settled_sim)
		var sim_p := {}
		for sp_item in settled_sim:
			if sp_item["id"] == pid:
				sim_p = sp_item
				break
		var ghost_dims: Vector3i = sim_p.get("dims", tdims)
		var ghost_h := PuzzleRules.get_piece_visual_height({"shape": piece["shape"], "dims": ghost_dims})
		var ghost_pos: Vector3 = sim_vis.get(pid, PuzzleRules.get_piece_world_center(tpos, ghost_dims))

		var col := Color("#10b981")
		var hi_col := Color("#6ee7b7")

		# Glowing translucent emerald ghost box
		var ghost := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = Vector3(float(ghost_dims.x) * sp * 0.94, ghost_h, float(ghost_dims.z) * sp * 0.94)
		ghost.mesh = gm
		var gmat := StandardMaterial3D.new()
		gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		gmat.no_depth_test = true
		gmat.render_priority = 18
		gmat.albedo_color = Color(col.r, col.g, col.b, 0.34)
		ghost.material_override = gmat
		ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost.position = ghost_pos
		_tutorial_root.add_child(ghost)

		# Crisp bright outline around target slot
		var wire := BlockMeshFactory._create_wire_box(gm.size + Vector3(0.05, 0.05, 0.05), hi_col, col, 0.30)
		wire.position = ghost_pos
		for c in wire.get_children():
			if c is MeshInstance3D:
				c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var wm := c.material_override as StandardMaterial3D
				if wm:
					wm.no_depth_test = true
					wm.render_priority = 19
		_tutorial_root.add_child(wire)

		# Base pulsing target ring
		var ring_r := maxf(float(maxi(ghost_dims.x, ghost_dims.z)) * sp * 0.58, 0.52)
		_tut_ring = _create_tut_ring(ring_r, hi_col)
		_tut_ring.position = Vector3(ghost_pos.x, ghost_pos.y - ghost_h * 0.5 + 0.04, ghost_pos.z)
		_tutorial_root.add_child(_tut_ring)

		# Bouncing downward arrow + PLACE badge
		_tut_base_y = ghost_pos.y + ghost_h * 0.5 + 0.50
		_tut_arrow = _create_tut_arrow(hi_col)
		_tut_arrow.position = Vector3(ghost_pos.x, _tut_base_y, ghost_pos.z)
		_tutorial_root.add_child(_tut_arrow)

		_tut_label = _create_tut_label("PLACE", Color("#ecfdf5"), Color("#064e3b"))
		_tut_label.position = Vector3(ghost_pos.x, _tut_base_y + 0.62, ghost_pos.z)
		_tutorial_root.add_child(_tut_label)

		# Generous clickable collider covering ghost box + arrow column so taps always drop accurately
		var sb := StaticBody3D.new()
		sb.set_meta("tutorial_target_pos", tpos)
		sb.set_meta("tutorial_piece_id", pid)
		sb.set_meta("tutorial_target_dims", ghost_dims)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(maxf(float(ghost_dims.x) * sp * 1.12, 0.96), ghost_h + 1.5, maxf(float(ghost_dims.z) * sp * 1.12, 0.96))
		cs.shape = bs
		sb.add_child(cs)
		sb.position = Vector3(ghost_pos.x, ghost_pos.y + 0.52, ghost_pos.z)
		_tutorial_root.add_child(sb)


func _create_tut_ring(radius: float, col: Color) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = maxf(0.28, radius - 0.08)
	tm.outer_radius = radius
	tm.rings = 32
	tm.ring_segments = 12
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.render_priority = 21
	mat.albedo_color = Color(col.r, col.g, col.b, 0.92)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _create_tut_arrow(col: Color) -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = true
	mat.render_priority = 22
	mat.albedo_color = col

	var shaft := MeshInstance3D.new()
	var scm := CylinderMesh.new()
	scm.top_radius = 0.08
	scm.bottom_radius = 0.08
	scm.height = 0.34
	scm.radial_segments = 12
	shaft.mesh = scm
	shaft.material_override = mat
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shaft.position = Vector3(0.0, 0.14, 0.0)
	root.add_child(shaft)

	var head := MeshInstance3D.new()
	var hcm := CylinderMesh.new()
	hcm.top_radius = 0.24
	hcm.bottom_radius = 0.01
	hcm.height = 0.32
	hcm.radial_segments = 16
	head.mesh = hcm
	head.material_override = mat
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.position = Vector3(0.0, -0.18, 0.0)
	root.add_child(head)
	return root


func _create_tut_label(text: String, fg_col: Color, outline_col: Color) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 38
	lbl.pixel_size = 0.0052
	lbl.outline_size = 14
	lbl.modulate = fg_col
	lbl.outline_modulate = outline_col
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.render_priority = 25
	lbl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return lbl



func _spawn_landing_ring(pos: Vector3, radius: float) -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.54
	tm.rings = 24
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.position = pos + Vector3(0.0, 0.02, 0.0)
	mi.scale = Vector3(radius * 0.7, 1.0, radius * 0.7)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.89, 0.91, 0.94, 0.55)
	mi.material_override = mat
	add_child(mi)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius * 1.9, 1.0, radius * 1.9), 0.48)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.48)
	tw.chain().tween_callback(mi.queue_free)


func _spawn_landing_dust(pos: Vector3, radius: float) -> void:
	var p := CPUParticles3D.new()
	p.position = pos + Vector3(0.0, 0.06, 0.0)
	p.emitting = true
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = 14
	p.lifetime = 0.55
	var sm := SphereMesh.new()
	sm.radius = 0.075
	sm.height = 0.15
	sm.radial_segments = 6
	sm.rings = 4
	p.mesh = sm
	var pm := StandardMaterial3D.new()
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.albedo_color = Color(0.92, 0.89, 0.82, 0.58)
	p.material_override = pm
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = maxf(0.18, radius * 0.48)
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 82.0
	p.initial_velocity_min = 0.65
	p.initial_velocity_max = 1.65
	p.gravity = Vector3(0.0, -0.8, 0.0)
	p.scale_amount_min = 0.55
	p.scale_amount_max = 1.45
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	get_tree().create_timer(0.95).timeout.connect(func():
		if is_instance_valid(p):
			p.queue_free()
	)


func _spawn_confetti_burst() -> void:
	var cols := [Color("#38bdf8"), Color("#fbbf24"), Color("#34d399"), Color("#f472b6"), Color("#fef08a")]
	for i in range(cols.size()):
		var p := CPUParticles3D.new()
		p.position = Vector3((float(i) - 2.0) * 0.75, PuzzleRules.FLOOR_WORLD_Y + 3.2, -0.6)
		p.emitting = true
		p.one_shot = true
		p.explosiveness = 0.88
		p.amount = 14
		p.lifetime = 1.65
		var bm := BoxMesh.new()
		bm.size = Vector3(0.14, 0.04, 0.10)
		p.mesh = bm
		var pm := StandardMaterial3D.new()
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.albedo_color = cols[i]
		p.material_override = pm
		p.direction = Vector3(0.0, 1.0, 0.15)
		p.spread = 65.0
		p.initial_velocity_min = 3.2
		p.initial_velocity_max = 6.0
		p.gravity = Vector3(0.0, -5.8, 0.0)
		p.angular_velocity_min = -240.0
		p.angular_velocity_max = 240.0
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		get_tree().create_timer(2.1).timeout.connect(func():
			if is_instance_valid(p):
				p.queue_free()
		)


func _clear_children(node: Node) -> void:
	for c in node.get_children():
		c.queue_free()


func _add_stage_box(size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_static_stage_root.add_child(mi)


func _facade_hash(a: int, b: int, seed_val: int) -> float:
	var n := (a * 374761393 + b * 668265263 + seed_val * 1442695041) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n & 0xFFFF) / 65535.0


func _has_balcony_near(bay_x: float, floor_idx: int, spacing: float) -> bool:
	if floor_idx > 2:
		return false
	for wc in GameState.window_coordinates:
		if wc.y == floor_idx:
			var off := PuzzleRules.get_balcony_offset(wc.x, wc.y)
			var bx := (float(wc.x) + off.x) * spacing
			if absf(bx - bay_x) < 0.34:
				return true
	return false


## Builds a REAL 3D recessed window inside a masonry opening (zero flat painted poster textures!).
## Local +Z faces outward from the facade; rotate node around Y for side walls.
func _add_recessed_window_3d(
	batcher: MeshBatcher,
	local_pos: Vector3,
	win_w: float,
	win_h: float,
	recess_depth: float,
	mats: Dictionary,
	seed_a: int,
	seed_b: int,
	seed_val: int,
	allow_ac: bool = true,
	rot_y: float = 0.0,
	add_outer_casing: bool = false
) -> void:
	var r_val := _facade_hash(seed_a, seed_b, seed_val)
	var glass_mat: Material = mats["glass_warm"] if r_val > 0.74 else mats["glass_sky"]
	var frame_mat: Material = mats["frame"]
	var sill_mat: Material = mats["trim"]
	var recess_mat: Material = mats["recess_dark"]
	var rot_v := Vector3(0.0, rot_y, 0.0)
	var rb := Basis.from_euler(rot_v) if rot_y != 0.0 else Basis.IDENTITY

	var mi_add := func(sz: Vector3, p: Vector3, m: Material):
		batcher.add_box(sz, local_pos + rb * p, m, rot_v)

	# Local Z=0 is the OUTER masonry wall face; glass sits recessed at Z = -recess_depth (for open-cavity front walls)
	# or at Z = +0.012 with protruding stone jambs (for solid side walls).
	var glass_z := 0.014 if add_outer_casing else (-recess_depth + 0.014)
	var outer_z := (recess_depth * 0.85) if add_outer_casing else 0.0

	# Deep recessed glass pane
	mi_add.call(Vector3(win_w - 0.02, win_h - 0.02, 0.018), Vector3(0.0, 0.0, glass_z), glass_mat)

	# Optional recessed interior linen curtains or half-lowered blind behind glass
	if r_val < 0.28:
		for sx in [-1.0, 1.0]:
			mi_add.call(Vector3(win_w * 0.19, win_h - 0.06, 0.014), Vector3(sx * (win_w * 0.36), 0.0, glass_z + 0.012), mats["curtain"])
	elif r_val >= 0.28 and r_val < 0.44:
		mi_add.call(Vector3(win_w - 0.05, win_h * 0.36, 0.014), Vector3(0.0, win_h * 0.28, glass_z + 0.012), mats["blind"])

	# Dark inner reveal jambs lining the cavity depth (unmistakable real 3D pocket shadows)
	var reveal_z := (glass_z + outer_z) * 0.5
	var reveal_d := maxf(0.04, absf(outer_z - glass_z))
	mi_add.call(Vector3(win_w, 0.024, reveal_d), Vector3(0.0, win_h * 0.5 - 0.012, reveal_z), recess_mat)
	mi_add.call(Vector3(win_w, 0.020, reveal_d), Vector3(0.0, -win_h * 0.5 + 0.010, reveal_z), recess_mat)
	mi_add.call(Vector3(0.022, win_h, reveal_d), Vector3(-win_w * 0.5 + 0.011, 0.0, reveal_z), recess_mat)
	mi_add.call(Vector3(0.022, win_h, reveal_d), Vector3(win_w * 0.5 - 0.011, 0.0, reveal_z), recess_mat)

	# Outer protruding trim jambs on solid side walls so side windows also have real 3D recessed pockets
	if add_outer_casing:
		mi_add.call(Vector3(0.048, win_h + 0.06, reveal_d + 0.01), Vector3(-win_w * 0.5 - 0.022, 0.0, reveal_z), sill_mat)
		mi_add.call(Vector3(0.048, win_h + 0.06, reveal_d + 0.01), Vector3(win_w * 0.5 + 0.022, 0.0, reveal_z), sill_mat)

	# Projecting 3D anodized charcoal window frame + center mullion + upper transom
	var fz := glass_z + 0.032
	mi_add.call(Vector3(win_w, 0.026, 0.030), Vector3(0.0, win_h * 0.5 - 0.013, fz), frame_mat)
	mi_add.call(Vector3(win_w, 0.026, 0.030), Vector3(0.0, -win_h * 0.5 + 0.013, fz), frame_mat)
	mi_add.call(Vector3(0.024, win_h, 0.030), Vector3(-win_w * 0.5 + 0.012, 0.0, fz), frame_mat)
	mi_add.call(Vector3(0.024, win_h, 0.030), Vector3(win_w * 0.5 - 0.012, 0.0, fz), frame_mat)
	mi_add.call(Vector3(0.020, win_h - 0.04, 0.028), Vector3(0.0, 0.0, fz + 0.004), frame_mat)
	mi_add.call(Vector3(win_w - 0.04, 0.020, 0.028), Vector3(0.0, win_h * 0.16, fz + 0.004), frame_mat)

	# Projecting 3D stone lintel header & window sill (real physical overhang!)
	mi_add.call(Vector3(win_w + 0.11, 0.052, 0.078), Vector3(0.0, win_h * 0.5 + 0.026, outer_z + 0.024), sill_mat)
	mi_add.call(Vector3(win_w + 0.13, 0.042, 0.104), Vector3(0.0, -win_h * 0.5 - 0.021, outer_z + 0.038), sill_mat)

	# Occasional real 3D exterior AC condenser unit with recessed dark fan grille
	if allow_ac and _facade_hash(seed_a, seed_b, seed_val + 91) > 0.80:
		var ac_y := -win_h * 0.5 - 0.16
		mi_add.call(Vector3(0.24, 0.16, 0.14), Vector3(win_w * 0.18, ac_y, outer_z + 0.068), mats["hvac"])
		mi_add.call(Vector3(0.11, 0.11, 0.02), Vector3(win_w * 0.13, ac_y, outer_z + 0.136), mats["recess_dark"])


## Builds a REAL 3D double glass lobby entrance door protruding with stone portico alcove & canopy.
func _add_lobby_door_3d(
	batcher: MeshBatcher,
	local_pos: Vector3,
	rot_y: float,
	door_w: float,
	door_h: float,
	mats: Dictionary,
	awning_mat: Material
) -> void:
	var rot_v := Vector3(0.0, rot_y, 0.0)
	var rb := Basis.from_euler(rot_v) if rot_y != 0.0 else Basis.IDENTITY
	var mi_add := func(sz: Vector3, p: Vector3, m: Material, r := Vector3.ZERO):
		var combined_r := rot_v + r
		batcher.add_box(sz, local_pos + rb * p, m, combined_r)

	# Deep stone portico jambs & header extending outward around the glass entrance doors (never clipped in core!)
	mi_add.call(Vector3(0.09, door_h + 0.10, 0.19), Vector3(-door_w * 0.5 - 0.045, door_h * 0.5, 0.095), mats["trim"])
	mi_add.call(Vector3(0.09, door_h + 0.10, 0.19), Vector3(door_w * 0.5 + 0.045, door_h * 0.5, 0.095), mats["trim"])
	mi_add.call(Vector3(door_w + 0.26, 0.11, 0.22), Vector3(0.0, door_h + 0.09, 0.11), mats["trim"])

	# Recessed warm glowing glass double doors seated against the exterior stone wall
	mi_add.call(Vector3(door_w, door_h, 0.025), Vector3(0.0, door_h * 0.5, 0.022), mats["glass_warm"])
	# Door frame stiles & center astragal
	mi_add.call(Vector3(0.036, door_h, 0.055), Vector3(0.0, door_h * 0.5, 0.048), mats["frame"])
	mi_add.call(Vector3(door_w, 0.038, 0.055), Vector3(0.0, door_h * 0.78, 0.048), mats["frame"])
	mi_add.call(Vector3(door_w, 0.048, 0.055), Vector3(0.0, 0.024, 0.048), mats["frame"])
	# Brass vertical pull handles
	for sx in [-1.0, 1.0]:
		mi_add.call(Vector3(0.020, 0.18, 0.044), Vector3(sx * 0.055, door_h * 0.42, 0.078), mats["brass"])

	# Projecting angled entrance canopy + stone entry step threshold
	mi_add.call(Vector3(door_w + 0.30, 0.065, 0.44), Vector3(0.0, door_h + 0.04, 0.28), awning_mat, Vector3(0.14, 0.0, 0.0))
	mi_add.call(Vector3(door_w + 0.26, 0.07, 0.30), Vector3(0.0, 0.035, 0.15), mats["trim"])


func _build_hero_towers_3d(spacing: float, floor_y: float) -> void:
	var tower_specs := [
		{
			"x": -2.06 * spacing, "w": 3.16 * spacing, "h": 7.96, "cols": 3, "side": -1,
			"wall": Color("#c4b59e"), "is_brick": false, "trim": Color("#d9d0c1"),
			"awning": Color("#2a5473"), "seed": 101
		},
		{
			"x": 1.64 * spacing, "w": 4.18 * spacing, "h": 7.96, "cols": 4, "side": 1,
			"wall": Color("#b86b52"), "is_brick": true, "trim": Color("#d9cfc0"),
			"awning": Color("#3b4a5e"), "seed": 203
		},
	]

	var shared_frame := StandardMaterial3D.new()
	shared_frame.albedo_color = Color("#242b34")
	shared_frame.roughness = 0.40
	shared_frame.metallic = 0.62

	var shared_recess := StandardMaterial3D.new()
	shared_recess.albedo_color = Color("#1e242c")
	shared_recess.roughness = 0.88

	var shared_glass_sky := StandardMaterial3D.new()
	shared_glass_sky.albedo_color = Color("#2c5878")
	shared_glass_sky.roughness = 0.08
	shared_glass_sky.metallic = 0.58

	var shared_glass_warm := StandardMaterial3D.new()
	shared_glass_warm.albedo_color = Color("#4a4236")
	shared_glass_warm.emission_enabled = true
	shared_glass_warm.emission = Color("#f4c472")
	shared_glass_warm.emission_energy_multiplier = 0.34
	shared_glass_warm.roughness = 0.14
	shared_glass_warm.metallic = 0.35

	var shared_curtain := StandardMaterial3D.new()
	shared_curtain.albedo_color = Color("#e8e1d5")
	shared_curtain.roughness = 0.92

	var shared_blind := StandardMaterial3D.new()
	shared_blind.albedo_color = Color("#cdc6b8")
	shared_blind.roughness = 0.86

	var shared_brass := StandardMaterial3D.new()
	shared_brass.albedo_color = Color("#d4a44c")
	shared_brass.roughness = 0.28
	shared_brass.metallic = 0.85

	var roof_deck_mat := StandardMaterial3D.new()
	roof_deck_mat.albedo_color = Color("#4c5765")
	roof_deck_mat.roughness = 0.92

	var hvac_mat := StandardMaterial3D.new()
	hvac_mat.albedo_color = Color("#b3bec9")
	hvac_mat.roughness = 0.58
	hvac_mat.metallic = 0.32

	var tank_wood := StandardMaterial3D.new()
	tank_wood.albedo_color = Color("#8f5b3c")
	tank_wood.roughness = 0.84

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color("#3b4654")
	steel_mat.roughness = 0.42
	steel_mat.metallic = 0.68

	var floor_step := PuzzleRules.BUILDING_FLOOR_BLOCK_RATIO * spacing # 1.12 — matches BalconyNode exact floors!
	var recess_depth := 0.12
	var front_floors := 7 # wy = 0..6 (y=0.12 to y=7.96)

	for td in tower_specs:
		var tw_w := float(td["w"])
		var tw_h := float(td["h"])
		var tw_x := float(td["x"])
		var tw_d := 1.72
		var tw_z := WALL_Z - tw_d * 0.5
		var cols := int(td["cols"])
		var seed_val := int(td["seed"])
		var is_brick := bool(td["is_brick"])

		var wall_mat := StandardMaterial3D.new()
		if is_brick:
			wall_mat.albedo_texture = ProceduralTextures.get_brick_texture(td["wall"], Color("#d8d0c4"), seed_val)
			wall_mat.roughness = 0.84
		else:
			wall_mat.albedo_texture = ProceduralTextures.get_stucco_texture(td["wall"], seed_val)
			wall_mat.roughness = 0.80
		var wall_uv_scale := 0.85 if is_brick else 0.65

		var plinth_mat := StandardMaterial3D.new()
		plinth_mat.albedo_texture = ProceduralTextures.get_lobby_stone_texture(Color("#c4baa9") if not is_brick else Color("#9e8f82"), seed_val + 11)
		plinth_mat.roughness = 0.84

		var trim_mat := StandardMaterial3D.new()
		trim_mat.albedo_color = td["trim"]
		trim_mat.roughness = 0.76

		var awning_mat := StandardMaterial3D.new()
		awning_mat.albedo_color = td["awning"]
		awning_mat.roughness = 0.42
		awning_mat.metallic = 0.20

		var mats := {
			"frame": shared_frame,
			"recess_dark": shared_recess,
			"glass_sky": shared_glass_sky,
			"glass_warm": shared_glass_warm,
			"curtain": shared_curtain,
			"blind": shared_blind,
			"trim": trim_mat,
			"hvac": hvac_mat,
			"brass": shared_brass,
		}

		var troot := Node3D.new()
		troot.position = Vector3(tw_x, floor_y, WALL_Z)
		_static_stage_root.add_child(troot)
		var batcher := MeshBatcher.new()

		# Solid structural masonry core recessed back by `recess_depth` so front window cavities are GENUINELY OPEN 3D pockets!
		var core_d := tw_d - recess_depth
		batcher.add_box(Vector3(tw_w, tw_h, core_d), Vector3(0.0, tw_h * 0.5, -recess_depth - core_d * 0.5), wall_mat, Vector3.ZERO, wall_uv_scale)

		# Dressed-stone ground plinth base wrapping lower 0.22 m cleanly under wy=0 balcony slabs
		batcher.add_box(Vector3(tw_w + 0.10, 0.22, tw_d + 0.08), Vector3(0.0, 0.11, -tw_d * 0.5), plinth_mat, Vector3.ZERO, 0.95)

		# Vertical corner pilasters framing the facade relief
		for px_s in [-1.0, 1.0]:
			batcher.add_box(Vector3(0.12, tw_h, 0.15), Vector3(px_s * (tw_w * 0.5 - 0.04), tw_h * 0.5, 0.005), trim_mat)

		# Projecting 3D concrete floor cornice belt ledges aligned EXACTLY with BalconyNode floor levels!
		var base_ledge_y := 0.12
		for fi in range(1, front_floors + 1):
			var ly := base_ledge_y + float(fi) * floor_step
			if ly <= tw_h + 0.05:
				batcher.add_box(Vector3(tw_w + 0.14, 0.075, tw_d + 0.14), Vector3(0.0, ly, -tw_d * 0.5), trim_mat)

		# Real 3D thick masonry front facade grid (spandrel bands + vertical column piers)
		# projecting forward from z = -recess_depth to z = 0.0 around every window cavity!
		var bay_w := (tw_w - 0.18) / float(cols)
		var win_w := minf(0.36, bay_w * 0.60)
		var win_h := 0.54
		var add_pier := func(sz: Vector3, lp: Vector3):
			batcher.add_box(sz, lp, wall_mat, Vector3.ZERO, wall_uv_scale)

		var face_z := -recess_depth * 0.5
		# Outer left/right & intermediate vertical masonry piers spanning full tower height
		var edge_w := 0.09 + (bay_w - win_w) * 0.5
		add_pier.call(Vector3(edge_w, tw_h, recess_depth), Vector3(-tw_w * 0.5 + edge_w * 0.5, tw_h * 0.5, face_z))
		add_pier.call(Vector3(edge_w, tw_h, recess_depth), Vector3(tw_w * 0.5 - edge_w * 0.5, tw_h * 0.5, face_z))
		var inner_pier_w := maxf(0.06, bay_w - win_w)
		for ci in range(1, cols):
			var px := -tw_w * 0.5 + 0.09 + float(ci) * bay_w
			add_pier.call(Vector3(inner_pier_w, tw_h, recess_depth), Vector3(px, tw_h * 0.5, face_z))

		for fi in range(front_floors):
			var wy_center := base_ledge_y + (float(fi) + 0.52) * floor_step
			var f_bot := base_ledge_y + float(fi) * floor_step
			var f_top := minf(tw_h, base_ledge_y + float(fi + 1) * floor_step)
			if wy_center + win_h * 0.5 > tw_h - 0.12:
				add_pier.call(Vector3(tw_w, f_top - f_bot, recess_depth), Vector3(0.0, (f_bot + f_top) * 0.5, face_z))
				continue
			# Solid horizontal spandrel wall below and above every window row
			var win_bot := wy_center - win_h * 0.5
			var win_top := wy_center + win_h * 0.5
			if win_bot > f_bot:
				add_pier.call(Vector3(tw_w, win_bot - f_bot, recess_depth), Vector3(0.0, (f_bot + win_bot) * 0.5, face_z))
			if f_top > win_top:
				add_pier.call(Vector3(tw_w, f_top - win_top, recess_depth), Vector3(0.0, (win_top + f_top) * 0.5, face_z))

			for ci in range(cols):
				var local_x := -tw_w * 0.5 + 0.09 + (float(ci) + 0.5) * bay_w
				var world_bx := tw_x + local_x
				if _has_balcony_near(world_bx, fi, spacing):
					# Seal active BalconyNode cavity flush so the balcony patio door sits cleanly on masonry
					add_pier.call(Vector3(win_w + 0.02, win_h + 0.02, recess_depth), Vector3(local_x, wy_center, face_z))
					continue
				_add_recessed_window_3d(
					batcher,
					Vector3(local_x, wy_center, 0.0),
					win_w,
					win_h,
					recess_depth,
					mats,
					ci,
					fi,
					seed_val,
					fi >= 2,
					0.0,
					false
				)

		# Real 3D outer side wall windows + ground-floor recessed lobby entrance door!
		var outer_side := float(td["side"])
		var side_x := outer_side * (tw_w * 0.5)
		var side_rot_y := -PI * 0.5 if outer_side < 0.0 else PI * 0.5
		_add_lobby_door_3d(batcher, Vector3(side_x, 0.0, -tw_d * 0.5), side_rot_y, 0.54, 0.86, mats, awning_mat)
		for fi in range(1, front_floors):
			var wy_center := base_ledge_y + (float(fi) + 0.52) * floor_step
			if wy_center + win_h * 0.5 > tw_h - 0.12:
				continue
			for sz_i in [0, 1]:
				var local_z := -tw_d * (0.28 + float(sz_i) * 0.44)
				_add_recessed_window_3d(
					batcher,
					Vector3(side_x, wy_center, local_z),
					0.32,
					0.50,
					0.09,
					mats,
					sz_i + 11,
					fi,
					seed_val + 33,
					false,
					side_rot_y,
					true
				)

		# Flush all batched tower geometry into ~10 draw calls total!
		batcher.build_into(troot, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

		# True 3D perimeter parapet walls surrounding a genuinely recessed tar roof deck
		var parapet_h := 0.28
		var parapet_t := 0.14
		var roof_y := floor_y + tw_h
		_add_stage_box(Vector3(tw_w + 0.18, parapet_h, parapet_t), Vector3(tw_x, roof_y + parapet_h * 0.5, WALL_Z - 0.02), trim_mat)
		_add_stage_box(Vector3(tw_w + 0.18, parapet_h, parapet_t), Vector3(tw_x, roof_y + parapet_h * 0.5, WALL_Z - tw_d + 0.05), trim_mat)
		_add_stage_box(Vector3(parapet_t, parapet_h, tw_d + 0.10), Vector3(tw_x - tw_w * 0.5 + 0.02, roof_y + parapet_h * 0.5, tw_z), trim_mat)
		_add_stage_box(Vector3(parapet_t, parapet_h, tw_d + 0.10), Vector3(tw_x + tw_w * 0.5 - 0.02, roof_y + parapet_h * 0.5, tw_z), trim_mat)
		_add_stage_box(Vector3(tw_w - 0.14, 0.06, tw_d - 0.14), Vector3(tw_x, roof_y + 0.03, tw_z), roof_deck_mat)

		# Rooftop elevator penthouse with real recessed steel roof-access door & louver vent
		var ph_x := tw_x - tw_w * 0.18
		var ph_z := tw_z - 0.06
		_add_stage_box(Vector3(tw_w * 0.34, 0.64, 0.78), Vector3(ph_x, roof_y + 0.32, ph_z), trim_mat)
		_add_stage_box(Vector3(tw_w * 0.38, 0.08, 0.84), Vector3(ph_x, roof_y + 0.66, ph_z), roof_deck_mat)
		_add_stage_box(Vector3(0.22, 0.42, 0.04), Vector3(ph_x, roof_y + 0.24, ph_z + 0.39), steel_mat)
		# HVAC condenser units with dark fan grille openings
		_add_stage_box(Vector3(0.46, 0.26, 0.34), Vector3(tw_x + tw_w * 0.18, roof_y + 0.18, tw_z + 0.22), hvac_mat)
		_add_stage_box(Vector3(0.16, 0.16, 0.03), Vector3(tw_x + tw_w * 0.12, roof_y + 0.18, tw_z + 0.39), shared_recess)

		if seed_val == 101:
			# West cedar water tank on steel legs with dark iron hoops
			var tk := MeshInstance3D.new()
			var tkm := CylinderMesh.new()
			tkm.top_radius = 0.28
			tkm.bottom_radius = 0.28
			tkm.height = 0.44
			tkm.radial_segments = 12
			tk.mesh = tkm
			tk.material_override = tank_wood
			tk.position = Vector3(tw_x + tw_w * 0.22, roof_y + 0.46, tw_z - 0.24)
			tk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_static_stage_root.add_child(tk)
			for hy in [0.34, 0.56]:
				var hoop := MeshInstance3D.new()
				var hm := CylinderMesh.new()
				hm.top_radius = 0.288
				hm.bottom_radius = 0.288
				hm.height = 0.03
				hm.radial_segments = 12
				hoop.mesh = hm
				hoop.material_override = steel_mat
				hoop.position = Vector3(tw_x + tw_w * 0.22, roof_y + hy, tw_z - 0.24)
				hoop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_static_stage_root.add_child(hoop)
			var cap := MeshInstance3D.new()
			var cpm := CylinderMesh.new()
			cpm.top_radius = 0.02
			cpm.bottom_radius = 0.31
			cpm.height = 0.20
			cpm.radial_segments = 12
			cap.mesh = cpm
			cap.material_override = steel_mat
			cap.position = Vector3(tw_x + tw_w * 0.22, roof_y + 0.78, tw_z - 0.24)
			cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_static_stage_root.add_child(cap)
		else:
			# East rooftop timber pergola
			for lx in [-0.42, 0.42]:
				for lz in [-0.24, 0.24]:
					_add_stage_box(Vector3(0.055, 0.48, 0.055), Vector3(tw_x + tw_w * 0.22 + lx, roof_y + 0.24, tw_z - 0.22 + lz), tank_wood)
			for slat_i in range(-2, 3):
				_add_stage_box(Vector3(0.96, 0.04, 0.07), Vector3(tw_x + tw_w * 0.22, roof_y + 0.50, tw_z - 0.22 + float(slat_i) * 0.12), tank_wood)

	# Vertical steel expansion drainpipe between the two towers
	_add_stage_box(Vector3(0.055, 7.96, 0.055), Vector3(-0.26, floor_y + 3.98, WALL_Z + 0.03), steel_mat)


func _rebuild_stage() -> void:
	_clear_children(_static_stage_root)
	var spacing := PuzzleRules.BLOCK_SPACING
	var floor_y := PuzzleRules.FLOOR_WORLD_Y

	# Expansive sunlit urban plaza ground plane (warm paved limestone, never flat grey!)
	var ground := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(84.0, 0.08, 84.0)
	ground.mesh = gm
	var g_mat := StandardMaterial3D.new()
	g_mat.albedo_texture = ProceduralTextures.get_paver_texture(Color("#c9bfa9"), Color("#a29782"), 4)
	g_mat.uv1_scale = Vector3(26.0, 26.0, 1.0)
	g_mat.roughness = 0.90
	ground.material_override = g_mat
	ground.position = Vector3(0.0, floor_y - 0.08, 0.0)
	_static_stage_root.add_child(ground)

	# West & East Hero Residential Apartment Towers — TRUE 3D architecture (no painted poster windows!)
	_build_hero_towers_3d(spacing, floor_y)

	# Central Building Zone concrete base sub-slab
	var base := MeshInstance3D.new()
	var bsm := BoxMesh.new()
	bsm.size = Vector3(7.45 * spacing, 0.04, 5.45 * spacing)
	base.mesh = bsm
	var b_mat := StandardMaterial3D.new()
	b_mat.albedo_texture = ProceduralTextures.get_paver_texture(Color("#94a3b8"), Color("#64748b"), 6)
	b_mat.uv1_scale = Vector3(4.0, 3.0, 1.0)
	b_mat.roughness = 0.88
	base.material_override = b_mat
	base.position = Vector3(0.0, floor_y - 0.02, 0.0)
	_static_stage_root.add_child(base)

	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_texture = ProceduralTextures.get_paver_texture(Color("#ece5d8"), Color("#b8ad99"), 2)
	pad_mat.roughness = 0.78

	var garden_mat := StandardMaterial3D.new()
	garden_mat.albedo_texture = ProceduralTextures.get_grass_texture()
	garden_mat.roughness = 0.94

	# Buildable travertine concrete pads vs lush restricted courtyard gardens
	for x in range(PuzzleRules.GRID_MIN, PuzzleRules.GRID_MAX + 1):
		for z in range(PuzzleRules.GRID_Z_MIN, PuzzleRules.GRID_Z_MAX + 1):
			var allowed := GameState.allowed_floor_set.is_empty() or GameState.allowed_floor_set.has("%d,%d" % [x, z])
			var cell := MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = Vector3(0.94 * spacing, 0.036 if allowed else 0.068, 0.94 * spacing)
			cell.mesh = cm
			cell.material_override = pad_mat if allowed else garden_mat
			cell.position = Vector3(float(x) * spacing, floor_y + (0.008 if allowed else 0.024), float(z) * spacing)
			_static_stage_root.add_child(cell)

			# Clickable floor cell collider (so anchored Bridge Plates can snap cleanly across garden edges)
			var sb := StaticBody3D.new()
			sb.set_meta("floor_cell", Vector2i(x, z))
			var col := CollisionShape3D.new()
			var cs := BoxShape3D.new()
			cs.size = Vector3(spacing, 0.1, spacing)
			col.shape = cs
			sb.add_child(col)
			sb.position = Vector3(float(x) * spacing, floor_y + 0.01, float(z) * spacing)
			_static_stage_root.add_child(sb)

	# Staging Area Apron (Z = 3..4) — textured construction yard deck
	var stage_apron := MeshInstance3D.new()
	var sam := BoxMesh.new()
	sam.size = Vector3(7.45 * spacing, 0.04, 2.25 * spacing)
	stage_apron.mesh = sam
	var sa_mat := StandardMaterial3D.new()
	sa_mat.albedo_texture = ProceduralTextures.get_paver_texture(Color("#6b7280"), Color("#4b5563"), 4)
	sa_mat.uv1_scale = Vector3(5.0, 2.0, 1.0)
	sa_mat.roughness = 0.88
	stage_apron.material_override = sa_mat
	stage_apron.position = Vector3(0.0, floor_y - 0.015, 3.5 * spacing)
	_static_stage_root.add_child(stage_apron)

	# Zoning Height Cap translucent laser ceiling
	var cap_y := floor_y + float(GameState.max_height) * spacing
	var cap := BlockMeshFactory._create_wire_box(
		Vector3(7.12 * spacing, 0.02, 5.12 * spacing),
		Color("#38bdf8"),
		Color("#38bdf8"),
		0.07
	)
	cap.position = Vector3(0.0, cap_y, 0.0)
	_static_stage_root.add_child(cap)


func _rebuild_balconies_and_rays() -> void:
	_clear_children(_balconies_root)
	_clear_children(_rays_root)
	_balcony_nodes.clear()

	var ws := GameState.win_status
	var blocked_set: Dictionary = ws.get("blocked_window_set", {})
	var angry_set: Dictionary = ws.get("angry_balcony_set", {})
	var vip_set: Dictionary = ws.get("vip_balcony_set", {})
	var seeker_set: Dictionary = ws.get("shade_seeker_set", {})
	var tunnel_set: Dictionary = ws.get("light_tunnel_balcony_set", {})
	var mirror_rescued_set: Dictionary = ws.get("mirror_rescued_set", {})
	var spacing := PuzzleRules.BLOCK_SPACING
	var sun_dir := GameState.sun_position.normalized()

	# Pick up to 2 well-spaced priority yelling balconies for full short tags (rest show crisp '!' so text NEVER collides!)
	var full_label_keys: Dictionary = {}
	var chosen_coords: Array[Vector2i] = []
	var angry_candidates: Array[Dictionary] = []
	for wc in GameState.window_coordinates:
		var k := "%d-%d" % [wc.x, wc.y]
		if angry_set.has(k):
			var prio := 3 if vip_set.has(k) else 2 if seeker_set.has(k) else 1
			angry_candidates.append({"wc": wc, "key": k, "prio": prio})
	angry_candidates.sort_custom(func(a, b):
		if int(a["prio"]) != int(b["prio"]):
			return int(a["prio"]) > int(b["prio"])
		return a["wc"].x < b["wc"].x
	)
	for cand in angry_candidates:
		if chosen_coords.size() >= 2:
			break
		var cwc: Vector2i = cand["wc"]
		var too_close := false
		for prev_wc in chosen_coords:
			if absf(float(cwc.x - prev_wc.x)) < 2.0 and absf(float(cwc.y - prev_wc.y)) <= 1.0:
				too_close = true
				break
		if not too_close:
			full_label_keys[str(cand["key"])] = true
			chosen_coords.append(cwc)

	for wc in GameState.window_coordinates:
		var key := "%d-%d" % [wc.x, wc.y]
		var role := "vip" if vip_set.has(key) else "shade-seeker" if seeker_set.has(key) else "regular"
		var is_shaded := blocked_set.has(key)
		var is_angry := angry_set.has(key)
		var bn := BalconyNode.new()
		bn.setup(wc.x, wc.y, role, is_shaded, is_angry, tunnel_set.has(key), WALL_Z, mirror_rescued_set.has(key), full_label_keys.has(key))
		_balconies_root.add_child(bn)
		_balcony_nodes[key] = bn

		if GameState.show_sun_rays:
			var ray_len := 6.2
			var ray_mesh := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.04
			cm.bottom_radius = 0.11
			cm.height = ray_len
			cm.radial_segments = 8
			ray_mesh.mesh = cm
			var r_mat := StandardMaterial3D.new()
			r_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			r_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			r_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			var rcol := Color("#ef4444") if (is_angry and role == "shade-seeker") else Color("#3b82f6") if is_angry else Color("#2dd4bf") if role == "shade-seeker" else Color("#fbbf24") if role == "vip" else Color("#fde047")
			var ralpha := 0.25 if is_angry else 0.16 if role != "regular" else 0.10
			r_mat.albedo_color = Color(rcol.r, rcol.g, rcol.b, ralpha)
			ray_mesh.material_override = r_mat
			ray_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var origin := bn.position
			var mid := origin + sun_dir * (ray_len * 0.5)
			var quat := Quaternion(Vector3.UP, sun_dir)
			ray_mesh.transform = Transform3D(Basis(quat), mid)
			_rays_root.add_child(ray_mesh)


func _rebuild_pieces() -> void:
	_clear_children(_pieces_root)
	_piece_nodes.clear()
	var theme_cfg: Dictionary = LevelRepository.glass_themes.get(ProgressStore.selected_theme, LevelRepository.glass_themes.get("cyan", {}))
	var tunnel_pipes: Dictionary = GameState.win_status.get("light_tunnel_pipe_keys", {})
	var vis_centers := PuzzleRules.compute_all_piece_visual_centers(GameState.pieces)

	for p in GameState.pieces:
		var pid := str(p["id"])
		var pos: Vector3i = p["position"]
		var is_tunnel := str(p["shape"]) == "pipe-frame" and tunnel_pipes.has("%d,%d,%d" % [pos.x, pos.y, pos.z])
		var node := BlockMeshFactory.create_piece_node(p, theme_cfg, pid == GameState.selected_piece_id, is_tunnel)
		if _crane and _crane.is_holding(pid):
			node.position = _crane.get_held_world_center()
			_crane.rebind_held_node(node, PuzzleRules.get_piece_visual_height(p) * 0.5)
		else:
			node.position = vis_centers.get(pid, PuzzleRules.get_piece_world_center(pos, p["dims"]))
		_pieces_root.add_child(node)
		_piece_nodes[pid] = node


func _project_shadow_point(wx: float, wy: float, wz: float, cot_x: float, cot_z: float) -> Vector3:
	var floor_y := PuzzleRules.FLOOR_WORLD_Y
	var dy := maxf(0.0, wy - floor_y)
	var raw_z := wz - dy * cot_z
	var wall_face := WALL_Z + 0.04
	if raw_z < wall_face and cot_z > 0.001:
		var t_wall := clampf((wz - wall_face) / (dy * cot_z), 0.0, 1.0)
		return Vector3(wx - dy * cot_x * t_wall, maxf(floor_y + 0.03, wy - dy * t_wall), wall_face)
	return Vector3(wx - dy * cot_x, floor_y + 0.028, raw_z)


func _project_floor_corner(wx: float, wy: float, wz: float, cot_x: float, cot_z: float) -> Vector3:
	var floor_y := PuzzleRules.FLOOR_WORLD_Y
	var dy := maxf(0.0, wy - floor_y)
	var raw_z := wz - dy * cot_z
	var wall_face := WALL_Z + 0.04
	var t := clampf((wz - wall_face) / maxf(0.001, dy * cot_z), 0.0, 1.0) if (raw_z < wall_face and cot_z > 0.001) else 1.0
	return Vector3(wx - dy * cot_x * t, floor_y + 0.028, maxf(wall_face, wz - dy * cot_z * t))


func _add_edge_strip(parent: Node3D, a: Vector3, b: Vector3, thickness: float, mat: Material) -> void:
	var delta := b - a
	var length := delta.length()
	if length < 0.02:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(thickness, 0.014, length)
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = (a + b) * 0.5 + Vector3(0.0, 0.006, 0.0)
	mi.rotation.y = atan2(delta.x, delta.z)
	parent.add_child(mi)


func _add_angled_shadow_quad(
	parent: Node3D,
	pos: Vector3i,
	dims: Vector3i,
	fill_col: Color,
	edge_col: Color,
	alpha: float,
	vis_center_override: Vector3 = Vector3(0, -9999, 0),
	vis_h_override: float = -1.0
) -> void:
	var sp := PuzzleRules.BLOCK_SPACING
	var cot_x := GameState.sun_position.x / maxf(0.01, GameState.sun_position.y)
	var cot_z := GameState.sun_position.z / maxf(0.01, GameState.sun_position.y)
	var min_x := (float(pos.x) - 0.48) * sp
	var max_x := (float(pos.x + dims.x) - 0.52) * sp
	var min_z := (float(pos.z) - 0.48) * sp
	var max_z := (float(pos.z + dims.z) - 0.52) * sp
	var bot_y := maxf(PuzzleRules.FLOOR_WORLD_Y, PuzzleRules.FLOOR_WORLD_Y + float(pos.y) * sp)
	var top_y := PuzzleRules.FLOOR_WORLD_Y + float(pos.y + dims.y) * sp
	if vis_center_override.y > -999.0 and vis_h_override > 0.0:
		bot_y = maxf(PuzzleRules.FLOOR_WORLD_Y, vis_center_override.y - vis_h_override * 0.5)
		top_y = vis_center_override.y + vis_h_override * 0.5

	# Accurate ground footprint using true block visual bottom & top height
	var fl := _project_floor_corner(min_x, bot_y, max_z, cot_x, cot_z)
	var fr := _project_floor_corner(max_x, bot_y, max_z, cot_x, cot_z)
	var bl := _project_floor_corner(min_x, top_y, min_z, cot_x, cot_z)
	var br := _project_floor_corner(max_x, top_y, min_z, cot_x, cot_z)

	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [fl, fr, br, fl, br, bl]:
		im.surface_add_vertex(v)
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(fill_col.r, fill_col.g, fill_col.b, alpha)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

	# Solid visible outline strips (clearly legible on high-DPI phones!)
	var edge_mat := StandardMaterial3D.new()
	edge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	edge_mat.albedo_color = edge_col
	for pair in [[fl, fr], [fr, br], [br, bl], [bl, fl]]:
		_add_edge_strip(parent, pair[0], pair[1], 0.026, edge_mat)

	# If the sun ray climbs onto the balcony facade wall (WALL_Z), draw a matching wall-hit shadow patch!
	var w_bl := _project_shadow_point(min_x, bot_y, min_z, cot_x, cot_z)
	var w_br := _project_shadow_point(max_x, bot_y, min_z, cot_x, cot_z)
	var w_tl := _project_shadow_point(min_x, top_y, min_z, cot_x, cot_z)
	var w_tr := _project_shadow_point(max_x, top_y, min_z, cot_x, cot_z)
	if w_tl.y > PuzzleRules.FLOOR_WORLD_Y + 0.06 and absf(w_tl.z - (WALL_Z + 0.04)) < 0.05:
		var wm := ImmediateMesh.new()
		wm.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for v in [w_bl, w_br, w_tr, w_bl, w_tr, w_tl]:
			wm.surface_add_vertex(v + Vector3(0.0, 0.0, 0.015))
		wm.surface_end()
		var wmi := MeshInstance3D.new()
		wmi.mesh = wm
		wmi.material_override = mat
		wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(wmi)


func _rebuild_shadows() -> void:
	_clear_children(_shadows_root)
	var ws := GameState.win_status
	var seeker_set: Dictionary = ws.get("shade_seeker_set", {})
	var vis_centers := PuzzleRules.compute_all_piece_visual_centers(GameState.pieces)
	for p in GameState.pieces:
		if not PuzzleRules.does_shape_block_sun(p["shape"]):
			continue
		var pblocks := PuzzleRules.derive_blocks_from_pieces([p]).filter(func(b): return b["z"] >= PuzzleRules.GRID_Z_MIN and b["z"] <= PuzzleRules.GRID_Z_MAX)
		var hits_prot := false
		var hits_seeker := false
		for wc in GameState.window_coordinates:
			if PuzzleRules.is_balcony_shaded_by_blocks(wc.x, wc.y, pblocks, GameState.sun_position):
				if seeker_set.has("%d-%d" % [wc.x, wc.y]):
					hits_seeker = true
				else:
					hits_prot = true
		var is_br := PuzzleRules.is_bridge_plate(str(p["shape"]))
		var fc := Color("#991b1b") if hits_prot else Color("#0e7490") if hits_seeker else Color("#090d16")
		var ec := Color("#f87171") if hits_prot else Color("#22d3ee") if hits_seeker else Color("#1e293b")
		var vc: Vector3 = vis_centers.get(p["id"], PuzzleRules.get_piece_world_center(p["position"], p["dims"]))
		var vh := PuzzleRules.get_piece_visual_height(p)
		var alpha := 0.64 if hits_prot else 0.56 if hits_seeker else 0.42 if is_br else 0.56
		_add_angled_shadow_quad(_shadows_root, p["position"], p["dims"], fc, ec, alpha, vc, vh)


func _add_beam_cylinder(parent: Node3D, start_pt: Vector3, end_pt: Vector3, radius: float, color: Color, alpha: float) -> void:
	var delta := end_pt - start_pt
	var dist := delta.length()
	if dist < 0.05:
		return
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius * 0.8
	cm.bottom_radius = radius
	cm.height = dist
	cm.radial_segments = 10
	mi.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quat := Quaternion(Vector3.UP, delta / dist)
	mi.transform = Transform3D(Basis(quat), (start_pt + end_pt) * 0.5)
	parent.add_child(mi)


func _add_glint_disc(parent: Node3D, world_pos: Vector3, normal: Vector3, radius: float, col: Color, alpha: float) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 0.014
	cm.radial_segments = 16
	mi.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(col.r, col.g, col.b, alpha)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quat := Quaternion(Vector3.UP, normal.normalized())
	mi.transform = Transform3D(Basis(quat), world_pos)
	parent.add_child(mi)


func _align_mirror_dish(piece_node: Node3D, dish_pos: Vector3, target_pos: Vector3) -> Vector3:
	var n_world := PuzzleRules.compute_mirror_normal(GameState.sun_position, dish_pos, target_pos)
	if piece_node:
		var dish := piece_node.find_child("MirrorDish", true, false) as Node3D
		if dish:
			# Preserve dish scale while aligning local +Y strictly with the exact Law-of-Reflection half-vector
			var s := dish.scale
			dish.global_basis = Basis(Quaternion(Vector3.UP, n_world)).scaled(s)
	return n_world


func _rebuild_mirror_beams() -> void:
	_clear_children(_mirror_beams_root)
	var links: Array = GameState.win_status.get("mirror_beam_links", [])
	var sun_dir := GameState.sun_position.normalized()
	var vis_centers := PuzzleRules.compute_all_piece_visual_centers(GameState.pieces)
	var linked_ids := {}

	for link in links:
		var from_gp: Vector3i = link["from"]
		var to_wc: Vector2i = link["to"]
		var rescued := bool(link.get("rescued", false))
		var key := "%d-%d" % [to_wc.x, to_wc.y]
		if not _balcony_nodes.has(key):
			continue
		var mirror_piece := {}
		for p in GameState.pieces:
			if PuzzleRules.is_mirror_block(str(p.get("shape", ""))) and p["position"] == from_gp:
				mirror_piece = p
				break
		var mirror_center := PuzzleRules.get_piece_world_center(from_gp, Vector3i(1, 1, 1))
		var m_node: Node3D = null
		if not mirror_piece.is_empty():
			var mpid := str(mirror_piece["id"])
			linked_ids[mpid] = true
			mirror_center = vis_centers.get(mpid, mirror_center)
			m_node = _piece_nodes.get(mpid, null)
		var dish_pos := mirror_center + Vector3(0.0, 0.08, 0.0)
		var target_pos: Vector3 = (_balcony_nodes[key] as Node3D).position + Vector3(0.0, 0.08, 0.08)
		var n_world := _align_mirror_dish(m_node, dish_pos, target_pos)
		var out_dir := PuzzleRules.compute_reflected_ray(GameState.sun_position, n_world)
		var beam_len := (target_pos - dish_pos).length()
		var beam_end := dish_pos + out_dir * beam_len

		# Incoming sunlight ray into mirror face + specular reflection glint + exact Law-of-Reflection bounced beam
		_add_beam_cylinder(_mirror_beams_root, dish_pos + sun_dir * 3.2, dish_pos, 0.028, Color("#fef08a"), 0.24)
		_add_glint_disc(_mirror_beams_root, dish_pos + n_world * 0.022, n_world, 0.14, Color("#fef9c3"), 0.78)
		_add_beam_cylinder(
			_mirror_beams_root,
			dish_pos,
			beam_end,
			0.056 if rescued else 0.036,
			Color("#facc15") if rescued else Color("#fde68a"),
			0.72 if rescued else 0.36
		)
		_add_glint_disc(_mirror_beams_root, beam_end, Vector3(0.0, 0.0, 1.0), 0.20 if rescued else 0.12, Color("#fde047"), 0.58 if rescued else 0.30)

	# Also orient unlinked mirrors (e.g., sitting in staging or not yet hitting a balcony) so their reflective face
	# visibly obeys the sun angle + current Rot Y aim direction!
	var sp := PuzzleRules.BLOCK_SPACING
	for p in GameState.pieces:
		if not PuzzleRules.is_mirror_block(str(p.get("shape", ""))):
			continue
		var pid := str(p["id"])
		if linked_ids.has(pid):
			continue
		var dx := PuzzleRules.get_mirror_beam_dx(p.get("rotation", Vector3.ZERO))
		var mc: Vector3 = vis_centers.get(pid, PuzzleRules.get_piece_world_center(p["position"], Vector3i(1, 1, 1)))
		var dish_pos := mc + Vector3(0.0, 0.08, 0.0)
		var virtual_target := dish_pos + Vector3(float(dx) * sp, 0.08, -2.0 * sp)
		var n_world := _align_mirror_dish(_piece_nodes.get(pid, null), dish_pos, virtual_target)
		# Show live aiming ray when selected so player sees Law-of-Reflection bounce immediately while rotating!
		if pid == GameState.selected_piece_id:
			var out_dir := PuzzleRules.compute_reflected_ray(GameState.sun_position, n_world)
			_add_beam_cylinder(_mirror_beams_root, dish_pos + sun_dir * 2.4, dish_pos, 0.022, Color("#fef08a"), 0.22)
			_add_glint_disc(_mirror_beams_root, dish_pos + n_world * 0.022, n_world, 0.11, Color("#fef9c3"), 0.65)
			_add_beam_cylinder(_mirror_beams_root, dish_pos, dish_pos + out_dir * (1.8 * sp), 0.026, Color("#fde047"), 0.42)


func _add_flat_pad_outline(parent: Node3D, gp: Vector3i, dims: Vector3i, edge_col: Color, surf_y_override: float = -9999.0) -> void:
	var sp := PuzzleRules.BLOCK_SPACING
	var min_x := (float(gp.x) - 0.46) * sp
	var max_x := (float(gp.x + dims.x) - 0.54) * sp
	var min_z := (float(gp.z) - 0.46) * sp
	var max_z := (float(gp.z + dims.z) - 0.54) * sp
	var surf_y := (PuzzleRules.FLOOR_WORLD_Y + float(gp.y) * sp + 0.035) if surf_y_override < -999.0 else (surf_y_override + 0.025)

	var corners := [
		Vector3(min_x, surf_y, min_z),
		Vector3(max_x, surf_y, min_z),
		Vector3(max_x, surf_y, max_z),
		Vector3(min_x, surf_y, max_z),
	]
	var em := ImmediateMesh.new()
	em.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in range(4):
		em.surface_add_vertex(corners[i])
		em.surface_add_vertex(corners[(i + 1) % 4])
	em.surface_end()
	var emi := MeshInstance3D.new()
	emi.mesh = em
	var emat := StandardMaterial3D.new()
	emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emat.albedo_color = edge_col
	emi.material_override = emat
	emi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(emi)


func _update_preview() -> void:
	_clear_children(_preview_root)
	for bn in _balcony_nodes.values():
		bn.set_preview_hit("")

	if GameState.selected_piece_id == "":
		hover_shadow_feedback.emit({})
		return
	var piece := GameState.get_piece(GameState.selected_piece_id)
	if piece.is_empty():
		hover_shadow_feedback.emit({})
		return

	var shp := str(piece["shape"])
	var is_pipe := shp == "pipe-frame"
	var is_bridge := PuzzleRules.is_bridge_plate(shp)
	var is_mirror := PuzzleRules.is_mirror_block(shp)

	if _hovered_col.x == -999:
		if is_pipe:
			hover_shadow_feedback.emit({"kind": "blank", "message": "Blank Block: 100% sunlight passes straight through — ideal stilt!"})
		elif is_bridge:
			hover_shadow_feedback.emit({"kind": "blank", "message": "Bridge Plate: Anchor on a pad to span garden gaps & support blocks on top."})
		elif is_mirror:
			hover_shadow_feedback.emit({"kind": "blank", "message": "Mirror Block: Press Rot Y to aim Left / Straight / Right."})
		else:
			hover_shadow_feedback.emit({})
		return

	var res := PuzzleRules.resolve_best_placement_anchor(
		piece, _hovered_col.x, _hovered_col.y, GameState.pieces, GameState.allowed_floor_set,
		_hovered_prefer_left, _hovered_prefer_back, true, GameState.max_height
	)
	var gp: Vector3i = res["grid_pos"]
	var is_valid := bool(res["is_valid"])

	if not is_valid:
		hover_shadow_feedback.emit({"kind": "danger", "message": "Not a valid buildable spot (use a Bridge Plate or pick a concrete pad)."})
		return

	var preview_pieces: Array[Dictionary] = []
	for p in GameState.pieces:
		if p["id"] != piece["id"]:
			preview_pieces.append(p)
	var p_ghost: Dictionary = piece.duplicate(true)
	p_ghost["position"] = gp
	preview_pieces.append(p_ghost)
	var p_vis_centers := PuzzleRules.compute_all_piece_visual_centers(preview_pieces)
	var p_vis_center: Vector3 = p_vis_centers.get(piece["id"], PuzzleRules.get_piece_world_center(gp, piece["dims"]))
	var p_surf_y := p_vis_center.y - PuzzleRules.get_piece_visual_height(p_ghost) * 0.5

	if is_pipe:
		_add_flat_pad_outline(_preview_root, gp, piece["dims"], Color("#eab308"), p_surf_y)
		# Golden sun-through beam line
		var c := p_vis_center
		var dir := GameState.sun_position.normalized()
		var bm := ImmediateMesh.new()
		bm.surface_begin(Mesh.PRIMITIVE_LINES)
		for ox in [-0.12, 0.0, 0.12]:
			bm.surface_add_vertex(c + Vector3(ox, 0.0, 0.0) + dir * 2.4)
			bm.surface_add_vertex(c + Vector3(ox, 0.0, 0.0) - dir * 2.8)
		bm.surface_end()
		var bmi := MeshInstance3D.new()
		bmi.mesh = bm
		var bmat := StandardMaterial3D.new()
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.albedo_color = Color("#facc15")
		bmi.material_override = bmat
		_preview_root.add_child(bmi)
		hover_shadow_feedback.emit({"kind": "blank", "message": "Blank Block: 100% sunlight passes straight through — ideal stilt!"})
		return

	if is_bridge:
		_add_flat_pad_outline(_preview_root, gp, piece["dims"], Color("#f59e0b"), p_surf_y)
		_add_angled_shadow_quad(_preview_root, gp, piece["dims"], Color("#090d16"), Color("#f59e0b"), 0.42, p_vis_center, PuzzleRules.get_piece_visual_height(p_ghost))
		hover_shadow_feedback.emit({"kind": "blank", "message": "Bridge Plate ready — casts a thin shadow & supports blocks on top."})
		return

	if is_mirror:
		_add_flat_pad_outline(_preview_root, gp, piece["dims"], Color("#fde047"), p_surf_y)
		var dish_pos := p_vis_center + Vector3(0.0, 0.08, 0.0)
		var dx := PuzzleRules.get_mirror_beam_dx(piece.get("rotation", Vector3.ZERO))
		var target_x := clampi(gp.x + dx, PuzzleRules.GRID_MIN, PuzzleRules.GRID_MAX)
		var aim_label := "LEFT" if dx < 0 else ("RIGHT" if dx > 0 else "STRAIGHT")
		var sun_dir := GameState.sun_position.normalized()
		# Check which balcony this mirror placement physically reflects sunlight onto
		var sim_status := PuzzleRules.check_win_condition(preview_pieces, GameState.window_coordinates, GameState.allowed_floor_set, {
			"max_height": GameState.max_height,
			"max_allowed_shaded": GameState.max_allowed_shaded,
			"vip_balconies": GameState.vip_balconies,
			"shade_seeker_balconies": GameState.shade_seeker_balconies,
			"sun_position": GameState.sun_position,
		})
		var hit_pos := Vector3(float(target_x) * PuzzleRules.BLOCK_SPACING, dish_pos.y + 0.14, WALL_Z + 0.25)
		var rescues_balcony := false
		for link in sim_status.get("mirror_beam_links", []):
			if link["from"] == gp:
				var tk := "%d-%d" % [link["to"].x, link["to"].y]
				if _balcony_nodes.has(tk):
					hit_pos = (_balcony_nodes[tk] as Node3D).position + Vector3(0.0, 0.08, 0.08)
					rescues_balcony = bool(link.get("rescued", false))
					_balcony_nodes[tk].set_preview_hit("cool")
				break
		var n_world := PuzzleRules.compute_mirror_normal(GameState.sun_position, dish_pos, hit_pos)
		var out_dir := PuzzleRules.compute_reflected_ray(GameState.sun_position, n_world)
		var end_pt := dish_pos + out_dir * (hit_pos - dish_pos).length()
		_add_beam_cylinder(_preview_root, dish_pos + sun_dir * 2.8, dish_pos, 0.026, Color("#fef08a"), 0.28)
		_add_glint_disc(_preview_root, dish_pos + n_world * 0.022, n_world, 0.13, Color("#fef9c3"), 0.78)
		_add_beam_cylinder(_preview_root, dish_pos, end_pt, 0.048 if rescues_balcony else 0.032, Color("#facc15") if rescues_balcony else Color("#fde047"), 0.68 if rescues_balcony else 0.44)
		_add_glint_disc(_preview_root, end_pt, Vector3(0.0, 0.0, 1.0), 0.18 if rescues_balcony else 0.11, Color("#fde047"), 0.60 if rescues_balcony else 0.32)
		var msg := ("Mirror (%s): rescues shaded balcony!" if rescues_balcony else "Mirror aimed %s (Rot Y to re-aim).") % aim_label
		hover_shadow_feedback.emit({"kind": "cool" if rescues_balcony else "blank", "message": msg})
		return

	# Solid block: crisp flat pad outline + exact angled ground/wall shadow projection!
	var pblocks := PuzzleRules.derive_blocks_from_pieces([{"id": piece["id"], "shape": piece["shape"], "position": gp, "dims": piece["dims"]}]).filter(func(b): return b["z"] >= PuzzleRules.GRID_Z_MIN and b["z"] <= PuzzleRules.GRID_Z_MAX)
	var vip_set: Dictionary = GameState.win_status.get("vip_balcony_set", {})
	var seeker_set: Dictionary = GameState.win_status.get("shade_seeker_set", {})
	var hit_vips := 0
	var hit_reg := 0
	var hit_cool := 0
	for wc in GameState.window_coordinates:
		if PuzzleRules.is_balcony_shaded_by_blocks(wc.x, wc.y, pblocks, GameState.sun_position):
			var key := "%d-%d" % [wc.x, wc.y]
			if seeker_set.has(key):
				hit_cool += 1
				if _balcony_nodes.has(key):
					_balcony_nodes[key].set_preview_hit("cool")
			else:
				if vip_set.has(key):
					hit_vips += 1
				else:
					hit_reg += 1
				if _balcony_nodes.has(key):
					_balcony_nodes[key].set_preview_hit("danger")

	var danger := hit_vips > 0 or hit_reg > 0
	var cool := (not danger) and hit_cool > 0
	var fill_col := Color("#2563eb") if danger else Color("#0d9488") if cool else Color("#059669")
	var edge_col := Color("#93c5fd") if danger else Color("#5eead4") if cool else Color("#6ee7b7")
	_add_flat_pad_outline(_preview_root, gp, piece["dims"], edge_col, p_surf_y)
	_add_angled_shadow_quad(_preview_root, gp, piece["dims"], fill_col, edge_col, 0.50, p_vis_center, PuzzleRules.get_piece_visual_height(p_ghost))

	if hit_vips > 0:
		hover_shadow_feedback.emit({"kind": "cold", "message": "VIP balcony will turn COLD (blue) if placed here!"})
	elif hit_reg > 0:
		hover_shadow_feedback.emit({"kind": "cold", "message": "Shadow turns %d %s COLD (blue)!" % [hit_reg, "balconies" if hit_reg > 1 else "balcony"]})
	elif hit_cool > 0:
		hover_shadow_feedback.emit({"kind": "cool", "message": "Perfect! Shades %d HOT (red) balcony!" % hit_cool})
	else:
		hover_shadow_feedback.emit({"kind": "safe", "message": "Trace clear — shadow misses every sunny balcony."})


func _raycast_screen(screen_pos: Vector2) -> Dictionary:
	if camera_rig == null or camera_rig.camera == null:
		return {}
	var cam := camera_rig.camera
	var from := cam.project_ray_origin(screen_pos)
	var to := from + cam.project_ray_normal(screen_pos) * 120.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	return get_world_3d().direct_space_state.intersect_ray(query)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hit := _raycast_screen((event as InputEventMouseMotion).position)
		if hit.is_empty():
			if _hovered_col.x != -999:
				_hovered_col = Vector2i(-999, -999)
				_update_preview()
			return
		var col_obj: Object = hit["collider"]
		var hit_pos: Vector3 = hit["position"]
		var sp := PuzzleRules.BLOCK_SPACING
		if col_obj.has_meta("tutorial_target_pos") and GameState.selected_piece_id != "":
			var tpos: Vector3i = col_obj.get_meta("tutorial_target_pos")
			_hovered_col = Vector2i(tpos.x, tpos.z)
			_hovered_prefer_left = true
			_hovered_prefer_back = true
			_update_preview()
		elif col_obj.has_meta("floor_cell"):
			var fc: Vector2i = col_obj.get_meta("floor_cell")
			_hovered_col = fc
			_hovered_prefer_left = (hit_pos.x / sp - float(fc.x)) < 0.0
			_hovered_prefer_back = (hit_pos.z / sp - float(fc.y)) < 0.0
			_update_preview()
		elif col_obj.has_meta("piece_id"):
			var pid := str(col_obj.get_meta("piece_id"))
			if pid != GameState.selected_piece_id:
				var raw_x := roundi(hit_pos.x / sp)
				var raw_z := roundi(hit_pos.z / sp)
				_hovered_col = Vector2i(raw_x, raw_z)
				_hovered_prefer_left = (hit_pos.x / sp - float(raw_x)) < 0.0
				_hovered_prefer_back = (hit_pos.z / sp - float(raw_z)) < 0.0
				_update_preview()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and camera_rig.drag_distance < 8.0:
			if GameState.is_crane_animating:
				return
			var hit := _raycast_screen(mb.position)
			if hit.is_empty():
				return
			var col_obj: Object = hit["collider"]
			var hit_pos: Vector3 = hit["position"]
			var sp := PuzzleRules.BLOCK_SPACING
			if col_obj.has_meta("tutorial_target_pos") and GameState.selected_piece_id != "":
				var tpos: Vector3i = col_obj.get_meta("tutorial_target_pos")
				var tpid := str(col_obj.get_meta("tutorial_piece_id", ""))
				if tpid == "" or GameState.selected_piece_id == tpid:
					GameState.move_selected_with_gravity(tpos.x, tpos.z, true, true)
					_hovered_col = Vector2i(-999, -999)
					_update_preview()
					return
			if col_obj.has_meta("tutorial_select_piece_id"):
				var spid := str(col_obj.get_meta("tutorial_select_piece_id"))
				if GameState.selected_piece_id != spid:
					GameState.select_piece(spid)
					return
			if col_obj.has_meta("piece_id"):
				var pid := str(col_obj.get_meta("piece_id"))
				if GameState.selected_piece_id != "" and GameState.selected_piece_id != pid:
					var raw_x := roundi(hit_pos.x / sp)
					var raw_z := roundi(hit_pos.z / sp)
					if GameState.move_selected_with_gravity(raw_x, raw_z, (hit_pos.x / sp - float(raw_x)) < 0.0, (hit_pos.z / sp - float(raw_z)) < 0.0):
						return
				GameState.select_piece("" if GameState.selected_piece_id == pid else pid)
			elif col_obj.has_meta("floor_cell") and GameState.selected_piece_id != "":
				var fc: Vector2i = col_obj.get_meta("floor_cell")
				GameState.move_selected_with_gravity(fc.x, fc.y, (hit_pos.x / sp - float(fc.x)) < 0.0, (hit_pos.z / sp - float(fc.y)) < 0.0)
				_hovered_col = Vector2i(-999, -999)
				_update_preview()

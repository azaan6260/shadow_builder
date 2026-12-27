class_name BlockMeshFactory
extends RefCounted

## Builds crisp 3D modular building units for PrismGrid 3D.
## Blank blocks ('pipe-frame') are built as open hollow steel cages with zero solid core,
## no shadow casting, and a radiant sun-through aura when active in a Light Tunnel.

const PIPE_OFFSETS := [
	Vector2(-0.42, -0.42),
	Vector2(0.42, -0.42),
	Vector2(-0.42, 0.42),
	Vector2(0.42, 0.42),
]


static func create_piece_node(
	piece: Dictionary,
	theme_cfg: Dictionary,
	is_selected: bool,
	is_light_tunnel_active: bool
) -> Node3D:
	var root := Node3D.new()
	root.name = str(piece["id"])

	var shape: String = piece["shape"]
	var base_dims: Vector3i = piece.get("base_dims", piece["dims"])
	var dims: Vector3i = piece["dims"]
	var rot: Vector3 = piece.get("rotation", Vector3.ZERO)
	var is_locked := bool(piece.get("is_locked", false))
	var is_pipe := shape == "pipe-frame"
	var is_bridge := PuzzleRules.is_bridge_plate(shape)
	var is_mirror := PuzzleRules.is_mirror_block(shape)
	var is_special := is_pipe or is_bridge or is_mirror
	var spacing := PuzzleRules.BLOCK_SPACING

	var vis_h := (PuzzleRules.BRIDGE_PLATE_THICKNESS if is_bridge else float(dims.y)) * spacing
	var rot_holder := Node3D.new()
	rot_holder.rotation = rot
	rot_holder.scale = Vector3(spacing, spacing, spacing)
	root.add_child(rot_holder)

	if is_pipe:
		_build_pipe_frame(rot_holder, is_selected, is_light_tunnel_active)
	elif is_bridge:
		_build_bridge_plate(rot_holder, base_dims, is_selected)
	elif is_mirror:
		_build_mirror_block(rot_holder, is_selected)
	else:
		_build_solid_shape(rot_holder, shape, base_dims, theme_cfg, is_selected, is_locked)

	# Unmistakable bright glowing 3D selection frame (thick BoxMesh bars — visible on every phone DPI!)
	if is_selected:
		var sel := _create_thick_selection_frame(
			Vector3(dims.x * spacing + 0.045, vis_h + 0.04, dims.z * spacing + 0.045),
			Color("#e0f2fe"),
			Color("#00c8ff")
		)
		root.add_child(sel)

	# Locked concrete core hazard collars
	if is_locked:
		for y_sign in [-0.46, 0.46]:
			var band := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(dims.x * spacing * 1.005, spacing * 0.075, dims.z * spacing * 1.005)
			band.mesh = bm
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("#f59e0b")
			mat.emission_enabled = true
			mat.emission = Color("#b45309")
			mat.emission_energy_multiplier = 0.35
			mat.roughness = 0.4
			mat.metallic = 0.55
			band.material_override = mat
			band.position = Vector3(0.0, y_sign * vis_h, 0.0)
			band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(band)

	# Physics click/hover collider (matches exact visual volume)
	var body := StaticBody3D.new()
	body.set_meta("piece_id", piece["id"])
	var col := CollisionShape3D.new()
	var box_col := BoxShape3D.new()
	box_col.size = Vector3(dims.x * spacing, maxf(0.14, vis_h), dims.z * spacing)
	col.shape = box_col
	body.add_child(col)
	root.add_child(body)

	return root


static func _build_pipe_frame(parent: Node3D, is_selected: bool, is_tunnel: bool) -> void:
	var pipe_mat := StandardMaterial3D.new()
	pipe_mat.albedo_color = Color("#00e5ff") if is_selected else Color("#22d3ee") if is_tunnel else Color("#cbd5e1")
	pipe_mat.metallic = 0.35 if is_selected else 0.72
	pipe_mat.roughness = 0.22 if is_selected else 0.25
	if is_tunnel or is_selected:
		pipe_mat.emission_enabled = true
		pipe_mat.emission = Color("#00c8ff") if is_selected else Color("#0891b2")
		pipe_mat.emission_energy_multiplier = 0.75 if is_selected else 0.65

	var cyl_mesh := CylinderMesh.new()
	cyl_mesh.top_radius = 0.048
	cyl_mesh.bottom_radius = 0.048
	cyl_mesh.height = 0.86
	cyl_mesh.radial_segments = 10

	# 4 vertical pipes (Y)
	for off in PIPE_OFFSETS:
		var m := MeshInstance3D.new()
		m.mesh = cyl_mesh
		m.position = Vector3(off.x, 0.0, off.y)
		m.material_override = pipe_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(m)

	# 4 horizontal pipes (X)
	for off in PIPE_OFFSETS:
		var m := MeshInstance3D.new()
		m.mesh = cyl_mesh
		m.position = Vector3(0.0, off.x, off.y)
		m.rotation = Vector3(0.0, 0.0, PI * 0.5)
		m.material_override = pipe_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(m)

	# 4 horizontal pipes (Z)
	for off in PIPE_OFFSETS:
		var m := MeshInstance3D.new()
		m.mesh = cyl_mesh
		m.position = Vector3(off.x, off.y, 0.0)
		m.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		m.material_override = pipe_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(m)

	# 8 corner welded couplings
	var j_mat := StandardMaterial3D.new()
	j_mat.albedo_color = Color("#fde047") if is_tunnel else Color("#0284c7") if is_selected else Color("#38bdf8")
	j_mat.metallic = 0.65
	j_mat.roughness = 0.28
	if is_tunnel:
		j_mat.emission_enabled = true
		j_mat.emission = Color("#facc15")
		j_mat.emission_energy_multiplier = 0.75
	var sphere := SphereMesh.new()
	sphere.radius = 0.068
	sphere.height = 0.136
	sphere.radial_segments = 10
	sphere.rings = 6
	for sx in [-0.42, 0.42]:
		for sy in [-0.42, 0.42]:
			for sz in [-0.42, 0.42]:
				var jm := MeshInstance3D.new()
				jm.mesh = sphere
				jm.position = Vector3(sx, sy, sz)
				jm.material_override = j_mat
				jm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				parent.add_child(jm)

	# Radiant translucent cavity shimmer when active Light Tunnel or selected
	if is_tunnel or is_selected:
		var aura := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.76, 0.76, 0.76)
		aura.mesh = bm
		var amat := StandardMaterial3D.new()
		amat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		amat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		amat.albedo_color = Color(0.99, 0.94, 0.54, 0.22) if is_tunnel else Color(0.49, 0.83, 0.99, 0.12)
		amat.no_depth_test = false
		aura.material_override = amat
		aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(aura)


static func _build_bridge_plate(parent: Node3D, base_dims: Vector3i, is_selected: bool) -> void:
	# Ultra-thin open-grate steel bridge plate (thickness = BRIDGE_PLATE_THICKNESS = 0.12).
	# Centered at local Y=0 so compute_all_piece_visual_centers seats any block directly flush on top!
	var w := maxf(0.96, float(base_dims.x) - 0.02)
	var d := maxf(0.96, float(base_dims.z) - 0.02)
	var t := PuzzleRules.BRIDGE_PLATE_THICKNESS

	var deck_mat := StandardMaterial3D.new()
	deck_mat.albedo_color = Color("#00c8ff") if is_selected else Color("#475569")
	deck_mat.metallic = 0.32 if is_selected else 0.78
	deck_mat.roughness = 0.28 if is_selected else 0.34
	if is_selected:
		deck_mat.emission_enabled = true
		deck_mat.emission = Color("#00b4ff")
		deck_mat.emission_energy_multiplier = 0.55

	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color("#e0f2fe") if is_selected else Color("#f59e0b")
	rail_mat.metallic = 0.45
	rail_mat.roughness = 0.30
	rail_mat.emission_enabled = true
	rail_mat.emission = Color("#38bdf8") if is_selected else Color("#d97706")
	rail_mat.emission_energy_multiplier = 0.65 if is_selected else 0.22

	# Slim bearing steel plate occupying [-t/2 .. +t/2]
	var plate := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(w, t * 0.85, d)
	plate.mesh = pm
	plate.position = Vector3(0.0, 0.0, 0.0)
	plate.material_override = deck_mat
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(plate)

	# Flush yellow hazard edge trim along the long sides (exact thickness t so nothing pokes into upper blocks!)
	if base_dims.x >= base_dims.z:
		for sz in [-d * 0.47, d * 0.47]:
			var rail := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(w, t, 0.065)
			rail.mesh = rm
			rail.position = Vector3(0.0, 0.0, sz)
			rail.material_override = rail_mat
			rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			parent.add_child(rail)
	else:
		for sx in [-w * 0.47, w * 0.47]:
			var rail := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(0.065, t, d)
			rail.mesh = rm
			rail.position = Vector3(sx, 0.0, 0.0)
			rail.material_override = rail_mat
			rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			parent.add_child(rail)

	# Subtle dark steel truss stripes across deck top for clear readability
	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = Color("#1e293b")
	stripe_mat.metallic = 0.8
	stripe_mat.roughness = 0.4
	var num_ribs := maxi(3, maxi(base_dims.x, base_dims.z) * 2 + 1)
	for i in range(num_ribs):
		var frac := float(i) / float(num_ribs - 1) - 0.5
		var rib := MeshInstance3D.new()
		var rbm := BoxMesh.new()
		if base_dims.x >= base_dims.z:
			rbm.size = Vector3(0.055, t * 0.92, d * 0.88)
			rib.position = Vector3(frac * w * 0.84, 0.0, 0.0)
		else:
			rbm.size = Vector3(w * 0.88, t * 0.92, 0.055)
			rib.position = Vector3(0.0, 0.0, frac * d * 0.84)
		rib.mesh = rbm
		rib.material_override = stripe_mat
		rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(rib)


static func _build_mirror_block(parent: Node3D, is_selected: bool) -> void:
	# Precision dual-axis gimbal heliostat solar mirror:
	# - Steel base collar + U-yoke arms (rotates horizontally with Rot Y)
	# - Named 'MirrorDish' child whose local +Y normal is dynamically aligned by WorldBuilder
	#   to the EXACT Law-of-Reflection half-vector N = normalize(to_sun + to_target)!
	# - Crisp golden directional arrow shows the outgoing horizontal aim column (Left / Center / Right).
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color("#334155")
	steel_mat.metallic = 0.78
	steel_mat.roughness = 0.30

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color("#00c8ff") if is_selected else Color("#d9a441")
	brass_mat.metallic = 0.55 if is_selected else 0.88
	brass_mat.roughness = 0.24
	if is_selected:
		brass_mat.emission_enabled = true
		brass_mat.emission = Color("#00b4ff")
		brass_mat.emission_energy_multiplier = 0.65

	# Weighted circular tripod plinth & turntable collar
	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.24
	bm.bottom_radius = 0.35
	bm.height = 0.14
	bm.radial_segments = 16
	base.mesh = bm
	base.position = Vector3(0.0, -0.42, 0.0)
	base.material_override = steel_mat
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(base)

	var post := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.055
	pm.bottom_radius = 0.075
	pm.height = 0.32
	pm.radial_segments = 12
	post.mesh = pm
	post.position = Vector3(0.0, -0.22, 0.0)
	post.material_override = steel_mat
	post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(post)

	# U-shaped gimbal yoke cradling the tilting MirrorDish
	var yoke_bar := MeshInstance3D.new()
	var ybm := BoxMesh.new()
	ybm.size = Vector3(0.68, 0.055, 0.09)
	yoke_bar.mesh = ybm
	yoke_bar.position = Vector3(0.0, -0.07, 0.0)
	yoke_bar.material_override = steel_mat
	yoke_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(yoke_bar)

	for sx in [-1.0, 1.0]:
		var arm := MeshInstance3D.new()
		var am := BoxMesh.new()
		am.size = Vector3(0.055, 0.28, 0.08)
		arm.mesh = am
		arm.position = Vector3(sx * 0.32, 0.05, 0.0)
		arm.material_override = steel_mat
		arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(arm)

	# Tilting MirrorDish pivot — local +Y is the true polished reflective surface normal!
	# WorldBuilder updates MirrorDish.basis every frame/rebuild to match N = normalize(to_sun + to_balcony).
	var dish := Node3D.new()
	dish.name = "MirrorDish"
	dish.position = Vector3(0.0, 0.14, 0.0)
	# Default camera-readable tilt facing sunward & slightly north until WorldBuilder binds exact N
	dish.basis = Basis(Quaternion(Vector3.UP, Vector3(0.0, 0.85, 0.52).normalized()))
	parent.add_child(dish)

	var bezel := MeshInstance3D.new()
	var bzm := CylinderMesh.new()
	bzm.top_radius = 0.34
	bzm.bottom_radius = 0.35
	bzm.height = 0.055
	bzm.radial_segments = 20
	bezel.mesh = bzm
	bezel.material_override = brass_mat
	bezel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dish.add_child(bezel)

	# Polished silver-gold reflective mirror face (top/+Y of dish, bright & unmistakable from camera!)
	var glass := MeshInstance3D.new()
	var gm := CylinderMesh.new()
	gm.top_radius = 0.295
	gm.bottom_radius = 0.295
	gm.height = 0.022
	gm.radial_segments = 20
	glass.mesh = gm
	glass.position = Vector3(0.0, 0.022, 0.0)
	var g_mat := StandardMaterial3D.new()
	g_mat.albedo_color = Color("#f8fafc")
	g_mat.metallic = 0.96
	g_mat.roughness = 0.05
	g_mat.emission_enabled = true
	g_mat.emission = Color("#fde047")
	g_mat.emission_energy_multiplier = 0.62 if is_selected else 0.38
	glass.material_override = g_mat
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dish.add_child(glass)

	# Tiny crisp brass center optical bullseye cap on underside / structural back rib
	var hub := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.09
	hm.bottom_radius = 0.11
	hm.height = 0.045
	hm.radial_segments = 12
	hub.mesh = hm
	hub.position = Vector3(0.0, -0.036, 0.0)
	hub.material_override = steel_mat
	hub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dish.add_child(hub)

	# Crisp golden directional aim pointer cone on base pointing toward reflected target (-Z local)
	var arrow := MeshInstance3D.new()
	var arw := CylinderMesh.new()
	arw.top_radius = 0.0
	arw.bottom_radius = 0.085
	arw.height = 0.22
	arw.radial_segments = 8
	arrow.mesh = arw
	arrow.position = Vector3(0.0, -0.26, -0.34)
	arrow.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	var a_mat := StandardMaterial3D.new()
	a_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	a_mat.albedo_color = Color("#fde047")
	arrow.material_override = a_mat
	arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(arrow)


static func _build_solid_shape(
	parent: Node3D,
	shape: String,
	base_dims: Vector3i,
	theme_cfg: Dictionary,
	is_selected: bool,
	is_locked: bool
) -> void:
	var mi := MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	match shape:
		"prism":
			var cm := CylinderMesh.new()
			cm.top_radius = 0.48
			cm.bottom_radius = 0.48
			cm.height = 0.96
			cm.radial_segments = 3
			mi.mesh = cm
			mi.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		"pyramid":
			var pm := CylinderMesh.new()
			pm.top_radius = 0.0
			pm.bottom_radius = 0.68
			pm.height = 0.96
			pm.radial_segments = 4
			mi.mesh = pm
			mi.rotation = Vector3(0.0, PI * 0.25, 0.0)
		"cylinder":
			var col := CylinderMesh.new()
			col.top_radius = 0.45
			col.bottom_radius = 0.45
			col.height = float(base_dims.y)
			col.radial_segments = 24
			mi.mesh = col
		"sphere":
			var sp := SphereMesh.new()
			sp.radius = 0.50
			sp.height = 1.0
			mi.mesh = sp
		"octahedron":
			var oc := SphereMesh.new()
			oc.radius = 0.50
			oc.height = 1.0
			oc.radial_segments = 4
			oc.rings = 2
			mi.mesh = oc
		_:
			var bm := BoxMesh.new()
			bm.size = Vector3(
				float(base_dims.x) - 0.008,
				float(base_dims.y) - 0.008,
				float(base_dims.z) - 0.008
			)
			mi.mesh = bm

	var mat := StandardMaterial3D.new()
	var base_hex := "#525866" if is_locked else "#00c8ff" if is_selected else str(theme_cfg.get("glassColor", "#e8d7bc"))
	var col := Color(base_hex)
	if is_selected and not is_locked:
		mat.albedo_color = col
		mat.roughness = 0.28
		mat.metallic = 0.14
		mat.emission_enabled = true
		mat.emission = Color("#00aaff")
		mat.emission_energy_multiplier = 0.50
	elif shape in ["cube", "cube-small", "cube-large", "beam-wide", "pillar-tall", "beam-deep"]:
		# Use WHITE albedo_color so the procedural texture color is NOT squared/darkened!
		mat.albedo_color = Color.WHITE
		mat.albedo_texture = ProceduralTextures.get_paver_texture(col, col.darkened(0.20), 2)
		mat.roughness = 0.88 if is_locked else float(theme_cfg.get("roughness", 0.54))
		mat.metallic = 0.28 if is_locked else float(theme_cfg.get("metalness", 0.12))
	else:
		mat.albedo_color = col
		mat.roughness = 0.88 if is_locked else float(theme_cfg.get("roughness", 0.54))
		mat.metallic = 0.28 if is_locked else float(theme_cfg.get("metalness", 0.12))
	mi.material_override = mat
	parent.add_child(mi)

	# Crisp architectural outline edges
	if shape in ["cube", "cube-small", "cube-large", "beam-wide", "pillar-tall", "beam-deep", "wedge"]:
		var edge_color := Color("#f59e0b") if is_locked else Color("#0284c7") if is_selected else Color(str(theme_cfg.get("edgeColor", "#1e293b")))
		var wire := _create_wire_edges(
			Vector3(
				float(base_dims.x) - 0.004,
				float(base_dims.y) - 0.004,
				float(base_dims.z) - 0.004
			),
			edge_color
		)
		parent.add_child(wire)


static func _create_wire_box(size: Vector3, edge_col: Color, fill_col: Color, alpha: float) -> Node3D:
	var g := Node3D.new()
	var fill := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	fill.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(fill_col.r, fill_col.g, fill_col.b, alpha)
	fill.material_override = mat
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(fill)
	g.add_child(_create_wire_edges(size, edge_col))
	return g


static func _create_thick_selection_frame(size: Vector3, edge_col: Color, glow_col: Color) -> Node3D:
	var g := Node3D.new()
	var t := 0.028
	var bar_mat := StandardMaterial3D.new()
	bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bar_mat.albedo_color = edge_col
	var glow_mat := StandardMaterial3D.new()
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.albedo_color = Color(glow_col.r, glow_col.g, glow_col.b, 0.20)

	var fill := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = size
	fill.mesh = fm
	fill.material_override = glow_mat
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(fill)

	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var mx_x := BoxMesh.new(); mx_x.size = Vector3(size.x + t, t, t)
	var mx_y := BoxMesh.new(); mx_y.size = Vector3(t, size.y + t, t)
	var mx_z := BoxMesh.new(); mx_z.size = Vector3(t, t, size.z + t)
	for sy in [-hy, hy]:
		for sz in [-hz, hz]:
			var b := MeshInstance3D.new(); b.mesh = mx_x; b.material_override = bar_mat; b.position = Vector3(0.0, sy, sz); b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; g.add_child(b)
	for sx in [-hx, hx]:
		for sz in [-hz, hz]:
			var b := MeshInstance3D.new(); b.mesh = mx_y; b.material_override = bar_mat; b.position = Vector3(sx, 0.0, sz); b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; g.add_child(b)
	for sx in [-hx, hx]:
		for sy in [-hy, hy]:
			var b := MeshInstance3D.new(); b.mesh = mx_z; b.material_override = bar_mat; b.position = Vector3(sx, sy, 0.0); b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; g.add_child(b)
	return g


static func _create_wire_edges(size: Vector3, color: Color) -> MeshInstance3D:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var corners := [
		Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz),
		Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz),
		Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz),
		Vector3(hx, hy, hz), Vector3(-hx, hy, hz),
	]
	var pairs := [
		[0, 1], [1, 2], [2, 3], [3, 0],
		[4, 5], [5, 6], [6, 7], [7, 4],
		[0, 4], [1, 5], [2, 6], [3, 7],
	]
	var st := ImmediateMesh.new()
	st.surface_begin(Mesh.PRIMITIVE_LINES)
	for pr in pairs:
		st.surface_add_vertex(corners[pr[0]])
		st.surface_add_vertex(corners[pr[1]])
	st.surface_end()

	var mi := MeshInstance3D.new()
	mi.mesh = st
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

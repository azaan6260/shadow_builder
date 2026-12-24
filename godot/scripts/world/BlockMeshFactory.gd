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
	var is_blank := not PuzzleRules.does_shape_block_sun(shape)
	var spacing := PuzzleRules.BLOCK_SPACING

	var rot_holder := Node3D.new()
	rot_holder.rotation = rot
	rot_holder.scale = Vector3(spacing, spacing, spacing)
	root.add_child(rot_holder)

	if is_blank:
		_build_pipe_frame(rot_holder, is_selected, is_light_tunnel_active)
	else:
		_build_solid_shape(rot_holder, shape, base_dims, theme_cfg, is_selected, is_locked)

	# Selection wireframe box
	if is_selected:
		var sel := _create_wire_box(
			Vector3(dims.x * spacing + 0.04, dims.y * spacing + 0.04, dims.z * spacing + 0.04),
			Color("#eab308") if is_blank else Color("#0284c7"),
			Color("#fde047") if is_blank else Color("#38bdf8"),
			0.16 if is_blank else 0.20
		)
		root.add_child(sel)

	# Locked concrete core hazard collars
	if is_locked:
		for y_sign in [-0.44, 0.44]:
			var band := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(dims.x * spacing * 1.01, spacing * 0.08, dims.z * spacing * 1.01)
			band.mesh = bm
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("#f59e0b")
			mat.emission_enabled = true
			mat.emission = Color("#b45309")
			mat.emission_energy_multiplier = 0.35
			mat.roughness = 0.4
			mat.metallic = 0.55
			band.material_override = mat
			band.position = Vector3(0.0, y_sign * dims.y * spacing, 0.0)
			band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(band)

	# Physics click/hover collider (matches exact occupied box volume)
	var body := StaticBody3D.new()
	body.set_meta("piece_id", piece["id"])
	var col := CollisionShape3D.new()
	var box_col := BoxShape3D.new()
	box_col.size = Vector3(dims.x * spacing, dims.y * spacing, dims.z * spacing)
	col.shape = box_col
	body.add_child(col)
	root.add_child(body)

	return root


static func _build_pipe_frame(parent: Node3D, is_selected: bool, is_tunnel: bool) -> void:
	var pipe_mat := StandardMaterial3D.new()
	pipe_mat.albedo_color = Color("#38bdf8") if is_selected else Color("#22d3ee") if is_tunnel else Color("#cbd5e1")
	pipe_mat.metallic = 0.72
	pipe_mat.roughness = 0.25
	if is_tunnel or is_selected:
		pipe_mat.emission_enabled = true
		pipe_mat.emission = Color("#0891b2") if is_tunnel else Color("#0284c7")
		pipe_mat.emission_energy_multiplier = 0.65 if is_tunnel else 0.35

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
			col.height = maxf(0.92, float(base_dims.y) - 0.06)
			col.radial_segments = 24
			mi.mesh = col
		"sphere":
			var sp := SphereMesh.new()
			sp.radius = 0.46
			sp.height = 0.92
			mi.mesh = sp
		"octahedron":
			var oc := SphereMesh.new()
			oc.radius = 0.48
			oc.height = 0.96
			oc.radial_segments = 4
			oc.rings = 2
			mi.mesh = oc
		_:
			var bm := BoxMesh.new()
			bm.size = Vector3(
				maxf(0.92, float(base_dims.x) - 0.06),
				maxf(0.92, float(base_dims.y) - 0.06),
				maxf(0.92, float(base_dims.z) - 0.06)
			)
			mi.mesh = bm

	var mat := StandardMaterial3D.new()
	var base_hex := "#475569" if is_locked else str(theme_cfg.get("glassColor", "#cbd5e1"))
	var col := Color(base_hex)
	if is_selected and not is_locked:
		col = col.lightened(0.22)
	mat.albedo_color = col
	mat.roughness = 0.92 if is_locked else float(theme_cfg.get("roughness", 0.56))
	mat.metallic = 0.34 if is_locked else float(theme_cfg.get("metalness", 0.16))
	if is_selected:
		mat.emission_enabled = true
		mat.emission = Color("#0284c7")
		mat.emission_energy_multiplier = 0.22
	mi.material_override = mat
	parent.add_child(mi)

	# Crisp architectural outline edges
	if shape in ["cube", "cube-small", "cube-large", "beam-wide", "pillar-tall", "beam-deep", "wedge"]:
		var edge_color := Color("#f59e0b") if is_locked else Color("#0284c7") if is_selected else Color(str(theme_cfg.get("edgeColor", "#1e293b")))
		var wire := _create_wire_edges(
			Vector3(
				maxf(0.92, float(base_dims.x) - 0.055),
				maxf(0.92, float(base_dims.y) - 0.055),
				maxf(0.92, float(base_dims.z) - 0.055)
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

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

	# Selection wireframe box
	if is_selected:
		var sel_edge := Color("#f59e0b") if is_bridge else Color("#fde047") if is_mirror else Color("#eab308") if is_pipe else Color("#0284c7")
		var sel_fill := Color("#fbbf24") if is_bridge else Color("#fef08a") if is_mirror else Color("#fde047") if is_pipe else Color("#38bdf8")
		var sel := _create_wire_box(
			Vector3(dims.x * spacing + 0.04, dims.y * spacing + 0.04, dims.z * spacing + 0.04),
			sel_edge,
			sel_fill,
			0.14 if is_special else 0.18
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


static func _build_bridge_plate(parent: Node3D, base_dims: Vector3i, is_selected: bool) -> void:
	# Open-grate steel truss bridge deck (0.24 tall inside unit height) with yellow safety edge rails.
	# Casts NO shadow so sunlight passes underneath and blocks can stack solidly on top over garden gaps!
	var w := maxf(0.96, float(base_dims.x) - 0.04)
	var d := maxf(0.96, float(base_dims.z) - 0.04)
	var deck_y := -0.34

	var deck_mat := StandardMaterial3D.new()
	deck_mat.albedo_color = Color("#38bdf8") if is_selected else Color("#475569")
	deck_mat.metallic = 0.78
	deck_mat.roughness = 0.34
	if is_selected:
		deck_mat.emission_enabled = true
		deck_mat.emission = Color("#0284c7")
		deck_mat.emission_energy_multiplier = 0.3

	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color("#fde047") if is_selected else Color("#f59e0b")
	rail_mat.metallic = 0.45
	rail_mat.roughness = 0.38
	rail_mat.emission_enabled = true
	rail_mat.emission = Color("#d97706")
	rail_mat.emission_energy_multiplier = 0.4 if is_selected else 0.2

	# Top walking/bearing plate (slim slab)
	var plate := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(w, 0.12, d)
	plate.mesh = pm
	plate.position = Vector3(0.0, deck_y + 0.06, 0.0)
	plate.material_override = deck_mat
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(plate)

	# Safety hazard side rails along the long edges (north/south for wide, east/west for deep)
	if base_dims.x >= base_dims.z:
		for sz in [-d * 0.46, d * 0.46]:
			var rail := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(w, 0.14, 0.07)
			rail.mesh = rm
			rail.position = Vector3(0.0, deck_y + 0.16, sz)
			rail.material_override = rail_mat
			rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(rail)
		# Cross ribs underneath
		var num_ribs := maxi(3, base_dims.x * 2 + 1)
		for i in range(num_ribs):
			var rx := -w * 0.44 + (w * 0.88) * (float(i) / float(num_ribs - 1))
			var rib := MeshInstance3D.new()
			var rbm := BoxMesh.new()
			rbm.size = Vector3(0.06, 0.14, d * 0.92)
			rib.mesh = rbm
			rib.position = Vector3(rx, deck_y - 0.05, 0.0)
			rib.material_override = deck_mat
			rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(rib)
	else:
		for sx in [-w * 0.46, w * 0.46]:
			var rail := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(0.07, 0.14, d)
			rail.mesh = rm
			rail.position = Vector3(sx, deck_y + 0.16, 0.0)
			rail.material_override = rail_mat
			rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(rail)
		var num_ribs := maxi(3, base_dims.z * 2 + 1)
		for i in range(num_ribs):
			var rz := -d * 0.44 + (d * 0.88) * (float(i) / float(num_ribs - 1))
			var rib := MeshInstance3D.new()
			var rbm := BoxMesh.new()
			rbm.size = Vector3(w * 0.92, 0.14, 0.06)
			rib.mesh = rbm
			rib.position = Vector3(0.0, deck_y - 0.05, rz)
			rib.material_override = deck_mat
			rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(rib)

	# Four corner support lugs hinting that solid blocks can rest cleanly on top
	for cx in [-w * 0.44, w * 0.44]:
		for cz in [-d * 0.44, d * 0.44]:
			var lug := MeshInstance3D.new()
			var lm := BoxMesh.new()
			lm.size = Vector3(0.11, 0.24, 0.11)
			lug.mesh = lm
			lug.position = Vector3(cx, deck_y + 0.06, cz)
			lug.material_override = rail_mat
			lug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(lug)


static func _build_mirror_block(parent: Node3D, is_selected: bool) -> void:
	# Heliostat solar mirror: dark metal tripod base + angled chrome/gold reflective panel + directional arrow.
	# Casts NO shadow and bounces a golden beam north (-Z) shifted by dx (-1, 0, +1) from Y rotation!
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color("#334155")
	base_mat.metallic = 0.72
	base_mat.roughness = 0.36

	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.24
	bm.bottom_radius = 0.34
	bm.height = 0.18
	bm.radial_segments = 12
	base.mesh = bm
	base.position = Vector3(0.0, -0.39, 0.0)
	base.material_override = base_mat
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(base)

	var post := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.07
	pm.bottom_radius = 0.09
	pm.height = 0.36
	pm.radial_segments = 10
	post.mesh = pm
	post.position = Vector3(0.0, -0.14, 0.0)
	post.material_override = base_mat
	post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(post)

	# Frame backing tilted gently toward north (-Z)
	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.76, 0.56, 0.06)
	frame.mesh = fm
	frame.position = Vector3(0.0, 0.08, 0.0)
	frame.rotation = Vector3(-0.34, 0.0, 0.0)
	var f_mat := StandardMaterial3D.new()
	f_mat.albedo_color = Color("#f59e0b") if is_selected else Color("#d97706")
	f_mat.metallic = 0.85
	f_mat.roughness = 0.25
	frame.material_override = f_mat
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(frame)

	# Bright chrome/gold mirror surface facing -Z (north toward balconies)
	var glass := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.66, 0.46, 0.03)
	glass.mesh = gm
	glass.position = Vector3(0.0, 0.09, -0.035)
	glass.rotation = Vector3(-0.34, 0.0, 0.0)
	var g_mat := StandardMaterial3D.new()
	g_mat.albedo_color = Color("#fef9c3")
	g_mat.metallic = 0.96
	g_mat.roughness = 0.06
	g_mat.emission_enabled = true
	g_mat.emission = Color("#fde047")
	g_mat.emission_energy_multiplier = 0.85 if is_selected else 0.55
	glass.material_override = g_mat
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(glass)

	# Forward beam pointer cone showing where Rot Y aims the bounced ray (-Z in local space)
	var arrow := MeshInstance3D.new()
	var am := CylinderMesh.new()
	am.top_radius = 0.0
	am.bottom_radius = 0.095
	am.height = 0.22
	am.radial_segments = 8
	arrow.mesh = am
	arrow.position = Vector3(0.0, 0.08, -0.34)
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

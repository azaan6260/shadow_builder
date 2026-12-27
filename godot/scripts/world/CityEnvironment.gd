class_name CityEnvironment
extends Node3D

## Realistic, unobstructed urban environment for PrismGrid 3D:
## - NO tall buildings on the front (+Z south) camera side — completely clear sightline!
## - Stepped architectural skyline behind (-Z) and far flanks (-X / +X) with procedural window facades
## - Multi-branch deciduous trees & ornamental cypresses with organic layered foliage crowns
## - Weathered asphalt roads, paved sidewalks, crosswalks, curved streetlamps, benches & tiered fountain
## - Detailed cars, taxis & buses with sloped windshields, alloy wheels, bumpers & side mirrors
## - Soft volumetric multi-puff clouds & articulated soaring birds (body, tail, two-segment wings)
## Background meshes disable shadow casting so puzzle shadow readability stays razor sharp.

const FLOOR_Y := PuzzleRules.FLOOR_WORLD_Y

var _vehicles: Array[Dictionary] = []
var _clouds: Array[Dictionary] = []
var _birds: Array[Dictionary] = []
var _fountain_ring: MeshInstance3D
var _time: float = 0.0


func _ready() -> void:
	_build_roads_and_sidewalks()
	_build_parks_and_trees()
	_build_skyline_buildings()
	_build_streetlamps()
	_build_traffic()
	_build_clouds()
	_build_birds()


func _mat(col_hex: String, roughness: float = 0.85, metallic: float = 0.05, emit_hex: String = "", emit_mult: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col_hex)
	m.roughness = roughness
	m.metallic = metallic
	if emit_hex != "":
		m.emission_enabled = true
		m.emission = Color(emit_hex)
		m.emission_energy_multiplier = emit_mult
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, top_r: float, bot_r: float, h: float, segs: int, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_roads_and_sidewalks() -> void:
	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_texture = ProceduralTextures.get_asphalt_texture()
	asphalt.uv1_scale = Vector3(16.0, 2.0, 1.0)
	asphalt.roughness = 0.92

	var asphalt_ns := StandardMaterial3D.new()
	asphalt_ns.albedo_texture = ProceduralTextures.get_asphalt_texture()
	asphalt_ns.uv1_scale = Vector3(2.0, 16.0, 1.0)
	asphalt_ns.roughness = 0.92

	var sidewalk := StandardMaterial3D.new()
	sidewalk.albedo_texture = ProceduralTextures.get_paver_texture(Color("#d6cfc1"), Color("#aba292"), 4)
	sidewalk.uv1_scale = Vector3(4.0, 1.0, 1.0)
	sidewalk.roughness = 0.86

	var curb := _mat("#b5ada0", 0.84)
	var yellow_dash := _mat("#f59e0b", 0.65, 0.02)
	var white_stripe := _mat("#f8fafc", 0.72, 0.02)
	var y_road := FLOOR_Y - 0.032

	# Raised paved sidewalk apron hugging the central building plot
	_box(self, Vector3(7.6, 0.048, 0.58), Vector3(0.0, y_road + 0.024, 3.84), sidewalk)
	_box(self, Vector3(7.6, 0.048, 0.58), Vector3(0.0, y_road + 0.024, -3.54), sidewalk)
	_box(self, Vector3(0.58, 0.048, 7.95), Vector3(-3.95, y_road + 0.024, 0.15), sidewalk)
	_box(self, Vector3(0.58, 0.048, 7.95), Vector3(3.95, y_road + 0.024, 0.15), sidewalk)
	# Crisp stone curbs
	_box(self, Vector3(8.16, 0.055, 0.09), Vector3(0.0, y_road + 0.027, 4.13), curb)
	_box(self, Vector3(8.16, 0.055, 0.09), Vector3(0.0, y_road + 0.027, -3.83), curb)

	# 4 Perimeter weathered asphalt avenues
	_box(self, Vector3(46.0, 0.02, 2.35), Vector3(0.0, y_road, 5.30), asphalt)
	_box(self, Vector3(46.0, 0.02, 2.35), Vector3(0.0, y_road, -4.95), asphalt)
	_box(self, Vector3(2.35, 0.02, 42.0), Vector3(-5.35, y_road, 0.15), asphalt_ns)
	_box(self, Vector3(2.35, 0.02, 42.0), Vector3(5.35, y_road, 0.15), asphalt_ns)

	# Dashed yellow center lane markings (E-W avenues)
	for z_lane in [5.30, -4.95]:
		for i in range(-18, 19):
			var wx := float(i) * 1.15
			if absf(wx - 5.35) < 1.3 or absf(wx + 5.35) < 1.3:
				continue
			_box(self, Vector3(0.56, 0.024, 0.075), Vector3(wx, y_road + 0.005, z_lane), yellow_dash)

	# Dashed yellow center lane markings (N-S avenues)
	for x_lane in [-5.35, 5.35]:
		for i in range(-16, 17):
			var wz := float(i) * 1.15
			if absf(wz - 5.30) < 1.3 or absf(wz + 4.95) < 1.3:
				continue
			_box(self, Vector3(0.075, 0.024, 0.56), Vector3(x_lane, y_road + 0.005, wz), yellow_dash)

	# Crisp zebra crosswalks at the 4 plot intersections
	for cw_z in [5.30, -4.95]:
		for side_x in [-3.95, 3.95]:
			for k in range(-3, 4):
				_box(self, Vector3(0.75, 0.026, 0.14), Vector3(side_x, y_road + 0.006, cw_z + float(k) * 0.28), white_stripe)
	for cw_x in [-5.35, 5.35]:
		for side_z in [3.84, -3.54]:
			for k in range(-3, 4):
				_box(self, Vector3(0.14, 0.026, 0.75), Vector3(cw_x + float(k) * 0.28, y_road + 0.006, side_z), white_stripe)


func _build_tree(pos: Vector3, scale_f: float = 1.0, seed_idx: int = 0) -> void:
	var g := Node3D.new()
	g.position = pos
	g.scale = Vector3.ONE * scale_f
	g.rotation.y = float(seed_idx) * 1.13
	add_child(g)

	var bark := _mat("#5c4033", 0.96, 0.0)
	var bark_dark := _mat("#4a3228", 0.96, 0.0)
	# Tapered trunk with root flare
	_cyl(g, 0.075, 0.155, 0.95, 8, Vector3(0.0, 0.47, 0.0), bark)
	# 3 Forked angled branches reaching into canopy
	var brs := [
		{"p": Vector3(0.14, 0.88, 0.06), "r": Vector3(0.28, 0.0, -0.58), "h": 0.54},
		{"p": Vector3(-0.14, 0.86, -0.05), "r": Vector3(-0.22, 0.0, 0.62), "h": 0.50},
		{"p": Vector3(0.02, 0.94, -0.14), "r": Vector3(-0.56, 0.0, 0.14), "h": 0.46},
	]
	for br in brs:
		_cyl(g, 0.032, 0.058, float(br["h"]), 6, br["p"], bark_dark, br["r"])

	# Rich multi-tone layered organic foliage crown (irregular flattened ellipsoids)
	var greens := [
		_mat("#2d5a27", 0.90), # Deep forest
		_mat("#3b7a33", 0.88), # Mid oak
		_mat("#4e8e38", 0.86), # Sunlit leaf
		_mat("#5b9c3e", 0.85), # Warm canopy top
		_mat("#356b2e", 0.90), # Olive shade
	]
	var clusters := [
		{"p": Vector3(0.0, 1.38, 0.0), "s": Vector3(0.56, 0.42, 0.52), "ci": 1},
		{"p": Vector3(0.32, 1.18, 0.16), "s": Vector3(0.42, 0.34, 0.38), "ci": 2},
		{"p": Vector3(-0.30, 1.22, -0.14), "s": Vector3(0.44, 0.36, 0.40), "ci": 0},
		{"p": Vector3(0.10, 1.24, -0.28), "s": Vector3(0.38, 0.30, 0.38), "ci": 4},
		{"p": Vector3(-0.18, 1.15, 0.24), "s": Vector3(0.36, 0.28, 0.35), "ci": 0},
		{"p": Vector3(0.18, 1.56, 0.08), "s": Vector3(0.34, 0.28, 0.32), "ci": 3},
		{"p": Vector3(-0.14, 1.52, -0.08), "s": Vector3(0.36, 0.26, 0.34), "ci": 2},
	]
	for cl in clusters:
		var leaf := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 1.0
		sp.height = 2.0
		sp.radial_segments = 11
		sp.rings = 7
		leaf.mesh = sp
		leaf.scale = cl["s"]
		leaf.position = cl["p"]
		leaf.material_override = greens[(int(cl["ci"]) + seed_idx) % greens.size()]
		leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(leaf)


func _build_cypress(pos: Vector3, scale_f: float = 1.0) -> void:
	var g := Node3D.new()
	g.position = pos
	g.scale = Vector3.ONE * scale_f
	add_child(g)
	_cyl(g, 0.05, 0.09, 0.45, 7, Vector3(0.0, 0.22, 0.0), _mat("#5c4033", 0.95))
	var f1 := _mat("#264d2b", 0.90)
	var f2 := _mat("#336634", 0.88)
	_cyl(g, 0.08, 0.32, 0.95, 9, Vector3(0.0, 0.78, 0.0), f1)
	_cyl(g, 0.04, 0.24, 0.85, 9, Vector3(0.0, 1.32, 0.0), f2)
	_cyl(g, 0.01, 0.14, 0.50, 8, Vector3(0.0, 1.80, 0.0), f2)


func _build_bench(pos: Vector3, rot_y: float = 0.0) -> void:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = rot_y
	add_child(g)
	var wood := _mat("#8b5a2b", 0.80)
	var iron := _mat("#1f2937", 0.45, 0.75)
	for lx in [-0.36, 0.36]:
		_box(g, Vector3(0.06, 0.22, 0.28), Vector3(lx, 0.11, 0.0), iron)
	_box(g, Vector3(0.92, 0.045, 0.30), Vector3(0.0, 0.23, 0.0), wood)
	_box(g, Vector3(0.92, 0.20, 0.04), Vector3(0.0, 0.36, -0.14), wood, Vector3(-0.18, 0.0, 0.0))


func _build_flower_bed(pos: Vector3, size: Vector2, seed_idx: int) -> void:
	var stone := _mat("#b5ada0", 0.84)
	var soil := _mat("#4a3728", 0.96)
	var foliage := _mat("#2f6f36", 0.88)
	_box(self, Vector3(size.x, 0.10, size.y), pos + Vector3(0.0, 0.05, 0.0), stone)
	_box(self, Vector3(size.x - 0.14, 0.09, size.y - 0.14), pos + Vector3(0.0, 0.065, 0.0), soil)
	var fcols := [_mat("#e11d48", 0.72), _mat("#f59e0b", 0.72), _mat("#f472b6", 0.72), _mat("#a855f7", 0.72)]
	var count := int(size.x * size.y * 4.5)
	for i in range(count):
		var fx := sin(float(i * 19 + seed_idx * 7)) * (size.x * 0.34)
		var fz := cos(float(i * 23 + seed_idx * 11)) * (size.y * 0.34)
		_cyl(self, 0.08, 0.05, 0.12, 6, pos + Vector3(fx, 0.15, fz), foliage)
		var sp := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.065
		sm.height = 0.10
		sm.radial_segments = 7
		sm.rings = 4
		sp.mesh = sm
		sp.position = pos + Vector3(fx, 0.22, fz)
		sp.material_override = fcols[(i + seed_idx) % fcols.size()]
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sp)


func _build_parks_and_trees() -> void:
	var grass := StandardMaterial3D.new()
	grass.albedo_texture = ProceduralTextures.get_grass_texture()
	grass.uv1_scale = Vector3(5.0, 7.0, 1.0)
	grass.roughness = 0.94

	var path_mat := StandardMaterial3D.new()
	path_mat.albedo_texture = ProceduralTextures.get_paver_texture(Color("#dfd6c7"), Color("#b8ad99"), 4)
	path_mat.uv1_scale = Vector3(2.0, 6.0, 1.0)
	path_mat.roughness = 0.85

	# West Botanical Park
	_box(self, Vector3(7.4, 0.032, 10.6), Vector3(-10.4, FLOOR_Y - 0.02, 0.4), grass)
	_box(self, Vector3(1.15, 0.038, 10.6), Vector3(-10.1, FLOOR_Y - 0.015, 0.4), path_mat)
	for tz in [-3.6, -1.3, 1.1, 3.6]:
		_build_tree(Vector3(-8.1, FLOOR_Y, tz), 0.94 + fmod(absf(tz) * 0.11, 0.24), int(tz * 3.0) + 10)
		_build_tree(Vector3(-12.3, FLOOR_Y, tz + 0.35), 1.08 + fmod(absf(tz) * 0.09, 0.22), int(tz * 5.0) + 21)
	_build_cypress(Vector3(-9.2, FLOOR_Y, -3.5), 1.05)
	_build_cypress(Vector3(-11.0, FLOOR_Y, 3.8), 1.0)
	_build_bench(Vector3(-9.25, FLOOR_Y, -0.3), PI * 0.5)
	_build_bench(Vector3(-9.25, FLOOR_Y, 2.1), PI * 0.5)
	_build_flower_bed(Vector3(-8.55, FLOOR_Y, -2.4), Vector2(1.0, 1.7), 1)
	_build_flower_bed(Vector3(-11.6, FLOOR_Y, 1.8), Vector2(1.1, 1.8), 3)

	# East Civic Garden Plaza with tiered stone fountain
	_box(self, Vector3(7.4, 0.032, 10.6), Vector3(10.4, FLOOR_Y - 0.02, 0.4), grass)
	_box(self, Vector3(2.9, 0.038, 2.9), Vector3(9.4, FLOOR_Y - 0.015, 0.2), path_mat)
	var stone_f := _mat("#dfd8cb", 0.72)
	var water_f := _mat("#0ea5e9", 0.10, 0.35, "#38bdf8", 0.28)
	_cyl(self, 1.08, 1.16, 0.28, 20, Vector3(9.4, FLOOR_Y + 0.14, 0.2), stone_f)
	_cyl(self, 0.90, 0.90, 0.08, 20, Vector3(9.4, FLOOR_Y + 0.25, 0.2), water_f)
	_cyl(self, 0.14, 0.24, 0.68, 12, Vector3(9.4, FLOOR_Y + 0.42, 0.2), stone_f)
	_cyl(self, 0.44, 0.14, 0.14, 16, Vector3(9.4, FLOOR_Y + 0.68, 0.2), stone_f)
	_cyl(self, 0.04, 0.12, 0.42, 10, Vector3(9.4, FLOOR_Y + 0.94, 0.2), _mat("#bae6fd", 0.1, 0.2, "#e0f2fe", 0.45))

	var fr := TorusMesh.new()
	fr.inner_radius = 0.28
	fr.outer_radius = 0.34
	fr.rings = 18
	_fountain_ring = MeshInstance3D.new()
	_fountain_ring.mesh = fr
	var fm := StandardMaterial3D.new()
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(0.85, 0.96, 1.0, 0.75)
	_fountain_ring.material_override = fm
	_fountain_ring.position = Vector3(9.4, FLOOR_Y + 0.30, 0.2)
	_fountain_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fountain_ring)

	for tz in [-3.5, -1.6, 2.2, 3.8]:
		_build_tree(Vector3(8.0, FLOOR_Y, tz), 0.92 + fmod(absf(tz) * 0.12, 0.25), int(tz * 4.0) + 33)
		_build_tree(Vector3(12.2, FLOOR_Y, tz - 0.25), 1.06 + fmod(absf(tz) * 0.10, 0.24), int(tz * 6.0) + 45)
	_build_bench(Vector3(9.4, FLOOR_Y, -1.5), 0.0)
	_build_bench(Vector3(9.4, FLOOR_Y, 1.9), PI)

	# South (+Z) OPEN PROMENADE — NO tall buildings blocking the camera! Only low lawn, flowers & small border shrubs.
	_box(self, Vector3(32.0, 0.032, 8.2), Vector3(0.0, FLOOR_Y - 0.022, 10.6), grass)
	_box(self, Vector3(2.8, 0.036, 8.2), Vector3(0.0, FLOOR_Y - 0.016, 10.6), path_mat)
	for sx in [-10.2, -5.8, 5.8, 10.2]:
		_build_flower_bed(Vector3(sx, FLOOR_Y, 7.6), Vector2(2.6, 1.1), int(sx) + 7)
	# Keep far-left & far-right ornamental cypresses strictly off the central sightline
	_build_cypress(Vector3(-12.5, FLOOR_Y, 7.6), 0.95)
	_build_cypress(Vector3(12.5, FLOOR_Y, 7.6), 0.95)


func _build_building(bx: float, bz: float, w: float, h: float, d: float, wall_hex: String, glass_hex: String, cols: int, rows: int, seed_val: int) -> void:
	var g := Node3D.new()
	g.position = Vector3(bx, FLOOR_Y, bz)
	add_child(g)

	var use_brick := (seed_val % 3 == 1)
	var facade := StandardMaterial3D.new()
	if use_brick:
		facade.albedo_texture = ProceduralTextures.get_brick_texture(Color(wall_hex), Color("#d7cec0"), seed_val)
	else:
		facade.albedo_texture = ProceduralTextures.get_stucco_texture(Color(wall_hex), seed_val)
	facade.roughness = 0.82
	facade.metallic = 0.04
	var wall_uv := 0.65 if use_brick else 0.48

	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_texture = ProceduralTextures.get_lobby_stone_texture(Color(wall_hex).darkened(0.12), seed_val + 7)
	ground_mat.roughness = 0.84

	var frame_mat := _mat("#252c35", 0.42, 0.58)
	var glass_sky := _mat(glass_hex, 0.08, 0.56)
	var glass_warm := _mat("#5a4d3b", 0.14, 0.30, "#f3c778", 0.28)
	var brass := _mat("#d4a44c", 0.28, 0.82)
	var trim := _mat("#e6ded1", 0.78)
	var roof_deck := _mat("#525d6b", 0.90, 0.05)
	var steel := _mat("#3c4654", 0.44, 0.62)
	var awning_mat := _mat(glass_hex, 0.38, 0.20)
	var hvac_mat := _mat("#b6c0cb", 0.65, 0.28)

	var batcher := MeshBatcher.new()

	# Ground-floor dressed-stone lobby plinth + REAL 3D recessed double glass doors & entrance canopy
	batcher.add_box(Vector3(w + 0.10, 1.08, d + 0.10), Vector3(0.0, 0.54, 0.0), ground_mat, Vector3.ZERO, 0.75)
	batcher.add_box(Vector3(w + 0.20, 0.11, d + 0.20), Vector3(0.0, 1.09, 0.0), trim)
	var front_z := d * 0.5 + 0.05
	var door_w := minf(1.05, w * 0.34)
	batcher.add_box(Vector3(door_w + 0.14, 0.88, 0.06), Vector3(0.0, 0.44, front_z + 0.01), frame_mat)
	batcher.add_box(Vector3(door_w, 0.80, 0.04), Vector3(0.0, 0.42, front_z + 0.025), glass_warm)
	batcher.add_box(Vector3(0.04, 0.80, 0.06), Vector3(0.0, 0.42, front_z + 0.035), frame_mat)
	for hx in [-0.07, 0.07]:
		batcher.add_box(Vector3(0.025, 0.20, 0.05), Vector3(hx, 0.42, front_z + 0.055), brass)
	batcher.add_box(Vector3(door_w + 0.52, 0.075, 0.46), Vector3(0.0, 0.96, front_z + 0.23), awning_mat, Vector3(0.14, 0.0, 0.0))

	# Main architectural tower shaft + horizontal projecting floor cornice bands
	var main_h := h * 0.78
	batcher.add_box(Vector3(w, main_h, d), Vector3(0.0, 1.08 + main_h * 0.5, 0.0), facade, Vector3.ZERO, wall_uv)
	var main_rows := maxi(3, int(round(float(rows) * 0.75)))
	var row_h := main_h / float(main_rows)
	var win_cols := clampi(cols, 2, 4)
	var col_w := w / float(win_cols)
	var ww := col_w * 0.54
	var wh := row_h * 0.56
	for ri in range(main_rows):
		var ry_c := 1.08 + (float(ri) + 0.52) * row_h
		if ri > 0:
			batcher.add_box(Vector3(w + 0.14, 0.075, d + 0.14), Vector3(0.0, 1.08 + float(ri) * row_h, 0.0), trim)
		for ci in range(win_cols):
			var wx := -w * 0.5 + (float(ci) + 0.5) * col_w
			var is_warm := ((ci * 17 + ri * 31 + seed_val) % 10) >= 7
			var gm := glass_warm if is_warm else glass_sky
			# Front (+Z) 3D framed window with projecting stone sill
			batcher.add_box(Vector3(ww + 0.06, wh + 0.06, 0.055), Vector3(wx, ry_c, d * 0.5 + 0.012), frame_mat)
			batcher.add_box(Vector3(ww, wh, 0.024), Vector3(wx, ry_c, d * 0.5 + 0.032), gm)
			batcher.add_box(Vector3(0.028, wh, 0.04), Vector3(wx, ry_c, d * 0.5 + 0.042), frame_mat)
			batcher.add_box(Vector3(ww + 0.12, 0.05, 0.10), Vector3(wx, ry_c - wh * 0.5 - 0.025, d * 0.5 + 0.048), trim)
			# Side wall 3D ribbon windows (visible from flank angles)
			if ci == 0 and ri < main_rows:
				for sx in [-1.0, 1.0]:
					batcher.add_box(Vector3(0.05, wh + 0.04, d * 0.34), Vector3(sx * (w * 0.5 + 0.012), ry_c, -d * 0.18), frame_mat)
					batcher.add_box(Vector3(0.024, wh - 0.02, d * 0.28), Vector3(sx * (w * 0.5 + 0.032), ry_c, -d * 0.18), gm)
					batcher.add_box(Vector3(0.05, wh + 0.04, d * 0.34), Vector3(sx * (w * 0.5 + 0.012), ry_c, d * 0.20), frame_mat)
					batcher.add_box(Vector3(0.024, wh - 0.02, d * 0.28), Vector3(sx * (w * 0.5 + 0.032), ry_c, d * 0.20), gm)

	batcher.add_box(Vector3(w + 0.20, 0.18, d + 0.20), Vector3(0.0, 1.08 + main_h, 0.0), trim)

	# Stepped penthouse setback tier + 3D clerestory window band + recessed roof deck coping
	var top_w := w * 0.76
	var top_d := d * 0.76
	var top_h := h * 0.22
	var top_base := 1.08 + main_h
	batcher.add_box(Vector3(top_w, top_h, top_d), Vector3(0.0, top_base + top_h * 0.5, 0.0), facade, Vector3.ZERO, wall_uv)
	batcher.add_box(Vector3(top_w * 0.74, top_h * 0.42, top_d + 0.06), Vector3(0.0, top_base + top_h * 0.54, 0.0), frame_mat)
	batcher.add_box(Vector3(top_w * 0.68, top_h * 0.34, top_d + 0.08), Vector3(0.0, top_base + top_h * 0.54, 0.0), glass_sky)
	batcher.add_box(Vector3(top_w + 0.16, 0.16, top_d + 0.16), Vector3(0.0, top_base + top_h + 0.05, 0.0), trim)
	batcher.add_box(Vector3(top_w - 0.14, 0.08, top_d - 0.14), Vector3(0.0, top_base + top_h + 0.11, 0.0), roof_deck)

	# Rooftop elevator penthouse, AC condensers, water tower / antenna
	var ry := top_base + top_h + 0.14
	batcher.add_box(Vector3(top_w * 0.38, 0.52, top_d * 0.38), Vector3(-top_w * 0.18, ry + 0.26, -0.08), trim)
	batcher.add_box(Vector3(top_w * 0.41, 0.08, top_d * 0.41), Vector3(-top_w * 0.18, ry + 0.54, -0.08), roof_deck)
	batcher.add_box(Vector3(0.42, 0.26, 0.30), Vector3(top_w * 0.18, ry + 0.13, top_d * 0.18), hvac_mat)
	batcher.build_into(g, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	if seed_val % 2 == 0:
		_cyl(g, 0.32, 0.32, 0.48, 12, Vector3(top_w * 0.22, ry + 0.46, -0.06), _mat("#8f5b3c", 0.84))
		_cyl(g, 0.02, 0.36, 0.26, 12, Vector3(top_w * 0.22, ry + 0.82, -0.06), steel)
	else:
		_cyl(g, 0.022, 0.042, 1.85, 6, Vector3(top_w * 0.20, ry + 0.92, -0.06), steel)
		var red_beacon := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.065
		sm.height = 0.13
		red_beacon.mesh = sm
		red_beacon.position = Vector3(top_w * 0.20, ry + 1.87, -0.06)
		red_beacon.material_override = _mat("#ef4444", 0.2, 0.0, "#ef4444", 1.6)
		red_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(red_beacon)


func _build_skyline_buildings() -> void:
	# Strictly placed behind (-Z North) and far flanks (-X West / +X East) — NEVER in front (+Z South)!
	var specs := [
		# Back North skyline framing behind the residential towers (realistic sunlit limestone, sandstone, terracotta & slate)
		{"x": -12.6, "z": -9.8, "w": 3.8, "h": 9.8, "d": 3.2, "wall": "#dfd3c2", "glass": "#3e6d8f", "c": 4, "r": 7, "s": 1},
		{"x": -7.6, "z": -10.8, "w": 4.2, "h": 12.2, "d": 3.4, "wall": "#c48c73", "glass": "#355f7d", "c": 5, "r": 9, "s": 2},
		{"x": -2.4, "z": -11.4, "w": 4.4, "h": 13.8, "d": 3.4, "wall": "#e5dfd5", "glass": "#356c8f", "c": 5, "r": 10, "s": 3},
		{"x": 3.2, "z": -11.0, "w": 4.0, "h": 12.8, "d": 3.2, "wall": "#d4c3af", "glass": "#3b6b88", "c": 4, "r": 9, "s": 4},
		{"x": 8.4, "z": -10.2, "w": 3.9, "h": 10.6, "d": 3.2, "wall": "#b4c0c7", "glass": "#2f5f7d", "c": 5, "r": 8, "s": 5},
		{"x": 13.4, "z": -8.8, "w": 3.6, "h": 9.2, "d": 3.0, "wall": "#d6b79c", "glass": "#3b6c8f", "c": 4, "r": 7, "s": 6},
		# Far West flank (behind the West Botanical Park)
		{"x": -16.8, "z": -3.2, "w": 3.4, "h": 8.6, "d": 3.8, "wall": "#e1d7c8", "glass": "#3e6f8f", "c": 4, "r": 7, "s": 7},
		{"x": -16.8, "z": 2.4, "w": 3.4, "h": 6.8, "d": 3.6, "wall": "#c7947d", "glass": "#345e78", "c": 4, "r": 6, "s": 8},
		# Far East flank (behind the East Civic Plaza)
		{"x": 16.8, "z": -2.8, "w": 3.4, "h": 9.2, "d": 3.8, "wall": "#c2cbd1", "glass": "#316280", "c": 4, "r": 8, "s": 9},
		{"x": 16.8, "z": 2.8, "w": 3.4, "h": 7.0, "d": 3.6, "wall": "#ddccb5", "glass": "#3f7090", "c": 4, "r": 6, "s": 10},
	]
	for sp in specs:
		_build_building(sp["x"], sp["z"], sp["w"], sp["h"], sp["d"], sp["wall"], sp["glass"], sp["c"], sp["r"], sp["s"])


func _build_streetlamps() -> void:
	var pole_mat := _mat("#1e293b", 0.42, 0.78)
	var bulb_mat := _mat("#fffbeb", 0.2, 0.0, "#fde68a", 1.1)
	var coords := [
		Vector3(-3.75, 0.0, 3.68), Vector3(3.75, 0.0, 3.68),
		Vector3(-3.75, 0.0, -3.45), Vector3(3.75, 0.0, -3.45),
		Vector3(-3.75, 0.0, 0.2), Vector3(3.75, 0.0, 0.2),
	]
	for p in coords:
		var inward_z := 0.22 if p.z > 0.0 else -0.22
		_cyl(self, 0.032, 0.052, 1.55, 8, Vector3(p.x, FLOOR_Y + 0.78, p.z), pole_mat)
		_box(self, Vector3(0.045, 0.04, 0.28), Vector3(p.x, FLOOR_Y + 1.55, p.z + inward_z * 0.5), pole_mat)
		_box(self, Vector3(0.14, 0.06, 0.14), Vector3(p.x, FLOOR_Y + 1.51, p.z + inward_z), bulb_mat)


func _create_vehicle(color_hex: String, kind: String) -> Node3D:
	var g := Node3D.new()
	var body_mat := _mat(color_hex, 0.26, 0.52)
	var glass_mat := _mat("#1e3a5f", 0.08, 0.85)
	var trim_mat := _mat("#1f2937", 0.58, 0.32)
	var tire_mat := _mat("#111827", 0.90, 0.05)
	var rim_mat := _mat("#cbd5e1", 0.25, 0.82)
	var head_mat := _mat("#fffbeb", 0.2, 0.0, "#fef08a", 1.3)
	var tail_mat := _mat("#ef4444", 0.25, 0.0, "#dc2626", 1.1)

	var is_bus := kind == "bus"
	var is_taxi := kind == "taxi"
	var length := 1.62 if is_bus else 0.88
	var width := 0.52 if is_bus else 0.42
	var bh := 0.44 if is_bus else 0.18

	# Lower chassis + dark bumper skirts
	_box(g, Vector3(length, bh, width), Vector3(0.0, bh * 0.5 + 0.11, 0.0), body_mat)
	_box(g, Vector3(length + 0.04, 0.06, width * 0.96), Vector3(0.0, 0.11, 0.0), trim_mat)

	if is_bus:
		_box(g, Vector3(length * 0.92, 0.17, width + 0.02), Vector3(0.0, 0.42, 0.0), glass_mat)
		_box(g, Vector3(length * 0.96, 0.07, width * 0.96), Vector3(0.0, 0.57, 0.0), body_mat)
		_box(g, Vector3(0.42, 0.06, 0.26), Vector3(0.0, 0.62, 0.0), trim_mat)
	else:
		# Sculpted cabin greenhouse with sloped windshield & rear glass
		_box(g, Vector3(length * 0.44, 0.16, width * 0.86), Vector3(-0.04, 0.36, 0.0), glass_mat)
		_box(g, Vector3(length * 0.38, 0.04, width * 0.84), Vector3(-0.04, 0.445, 0.0), body_mat)
		# Sloped windshield (+X)
		_box(g, Vector3(0.18, 0.03, width * 0.82), Vector3(0.20, 0.35, 0.0), glass_mat, Vector3(0.0, 0.0, -0.68))
		# Sloped rear glass (-X)
		_box(g, Vector3(0.16, 0.03, width * 0.82), Vector3(-0.27, 0.35, 0.0), glass_mat, Vector3(0.0, 0.0, 0.72))
		# Side mirrors
		for sz in [-width * 0.52, width * 0.52]:
			_box(g, Vector3(0.04, 0.04, 0.06), Vector3(0.18, 0.30, sz), body_mat)
		if is_taxi:
			_box(g, Vector3(0.14, 0.065, 0.18), Vector3(-0.04, 0.495, 0.0), _mat("#fef08a", 0.3, 0.0, "#facc15", 0.9))

	# 4 Round cylinder wheels with silver alloy hubs
	var w_off := length * 0.31
	for sx in [-w_off, w_off]:
		for sz in [-width * 0.49, width * 0.49]:
			_cyl(g, 0.095, 0.095, 0.075, 12, Vector3(sx, 0.095, sz), tire_mat, Vector3(PI * 0.5, 0.0, 0.0))
			_cyl(g, 0.055, 0.055, 0.082, 8, Vector3(sx, 0.095, sz), rim_mat, Vector3(PI * 0.5, 0.0, 0.0))

	# Headlights (+X front) & Taillights (-X rear)
	for sz in [-width * 0.32, width * 0.32]:
		_box(g, Vector3(0.04, 0.06, 0.09), Vector3(length * 0.5 + 0.01, 0.21, sz), head_mat)
		_box(g, Vector3(0.04, 0.055, 0.09), Vector3(-length * 0.5 - 0.01, 0.21, sz), tail_mat)
	return g


func _build_traffic() -> void:
	var lanes := [
		{"axis": "x", "fixed": 5.82, "dir": 1.0, "speed": 2.35, "pos": -8.0, "col": "#f59e0b", "kind": "taxi"},
		{"axis": "x", "fixed": 4.78, "dir": -1.0, "speed": 2.15, "pos": 6.0, "col": "#b91c1c", "kind": "car"},
		{"axis": "x", "fixed": 5.82, "dir": 1.0, "speed": 1.55, "pos": 3.5, "col": "#ea580c", "kind": "bus"},
		{"axis": "x", "fixed": -4.45, "dir": -1.0, "speed": 2.25, "pos": -2.0, "col": "#f1f5f9", "kind": "car"},
		{"axis": "x", "fixed": -5.45, "dir": 1.0, "speed": 2.0, "pos": 9.0, "col": "#0284c7", "kind": "car"},
		{"axis": "z", "fixed": -4.85, "dir": 1.0, "speed": 1.95, "pos": -7.0, "col": "#059669", "kind": "car"},
		{"axis": "z", "fixed": -5.85, "dir": -1.0, "speed": 2.3, "pos": 4.0, "col": "#f59e0b", "kind": "taxi"},
		{"axis": "z", "fixed": 4.85, "dir": -1.0, "speed": 1.85, "pos": 6.5, "col": "#1d4ed8", "kind": "car"},
	]
	for cfg in lanes:
		var node := _create_vehicle(str(cfg["col"]), str(cfg["kind"]))
		var dir: float = cfg["dir"]
		if cfg["axis"] == "x":
			node.rotation.y = 0.0 if dir > 0.0 else PI
		else:
			node.rotation.y = (-PI * 0.5) if dir > 0.0 else (PI * 0.5)
		add_child(node)
		_vehicles.append({
			"node": node,
			"axis": cfg["axis"],
			"fixed": float(cfg["fixed"]),
			"dir": dir,
			"speed": float(cfg["speed"]),
			"pos": float(cfg["pos"]),
		})


func _build_clouds() -> void:
	var cloud_top := _mat("#ffffff", 0.96, 0.0)
	var cloud_under := _mat("#dbeafe", 0.98, 0.0)
	for i in range(8):
		var g := Node3D.new()
		var puffs := [
			{"p": Vector3(0.0, 0.08, 0.0), "r": 1.02, "m": cloud_top},
			{"p": Vector3(0.92, -0.10, 0.14), "r": 0.78, "m": cloud_top},
			{"p": Vector3(-0.88, -0.08, -0.10), "r": 0.74, "m": cloud_top},
			{"p": Vector3(0.36, 0.34, -0.16), "r": 0.64, "m": cloud_top},
			{"p": Vector3(-0.24, -0.26, 0.12), "r": 0.66, "m": cloud_under},
			{"p": Vector3(0.45, -0.28, 0.05), "r": 0.58, "m": cloud_under},
		]
		for pf in puffs:
			var mi := MeshInstance3D.new()
			var sp := SphereMesh.new()
			sp.radius = pf["r"]
			sp.height = float(pf["r"]) * 1.32
			sp.radial_segments = 12
			sp.rings = 7
			mi.mesh = sp
			mi.material_override = pf["m"]
			mi.position = pf["p"]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g.add_child(mi)
		var sc := 0.90 + float(i % 3) * 0.28
		g.scale = Vector3(sc, sc * 0.68, sc)
		var start_x := -20.0 + float(i) * 5.8
		var cy := 11.2 + float(i % 4) * 1.15
		var cz := -13.0 - float(i % 3) * 3.8
		g.position = Vector3(start_x, cy, cz)
		add_child(g)
		_clouds.append({"node": g, "x": start_x, "y": cy, "z": cz, "speed": 0.38 + float(i % 3) * 0.14})


func _build_birds() -> void:
	# Realistic soaring gulls / doves & dark swifts: tapered body, tail fan, head/beak, two-segment wings!
	for i in range(10):
		var is_gull := i % 2 == 0
		var body_mat := _mat("#f8fafc" if is_gull else "#1e293b", 0.72)
		var wing_tip_mat := _mat("#64748b" if is_gull else "#0f172a", 0.76)
		var beak_mat := _mat("#f59e0b", 0.55)

		var g := Node3D.new()
		# Streamlined fuselage body oriented along +Z forward
		var torso := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.055
		sm.height = 0.28
		sm.radial_segments = 8
		sm.rings = 5
		torso.mesh = sm
		torso.scale = Vector3(0.88, 0.72, 1.0)
		torso.rotation.x = PI * 0.5
		torso.material_override = body_mat
		torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(torso)

		# Small head & beak (+Z)
		_cyl(g, 0.0, 0.022, 0.075, 6, Vector3(0.0, 0.015, 0.17), beak_mat, Vector3(PI * 0.5, 0.0, 0.0))
		# Fanned tail (-Z)
		_box(g, Vector3(0.11, 0.014, 0.13), Vector3(0.0, 0.01, -0.17), wing_tip_mat, Vector3(-0.08, 0.0, 0.0))

		# Two-segment articulated left & right wings
		var lw_in := Node3D.new()
		var lw_out := Node3D.new()
		lw_out.position = Vector3(-0.18, 0.0, -0.02)
		_box(lw_in, Vector3(0.19, 0.016, 0.095), Vector3(-0.095, 0.0, 0.0), body_mat)
		_box(lw_out, Vector3(0.19, 0.012, 0.068), Vector3(-0.09, 0.0, -0.025), wing_tip_mat, Vector3(0.0, 0.24, 0.0))
		lw_in.add_child(lw_out)
		g.add_child(lw_in)

		var rw_in := Node3D.new()
		var rw_out := Node3D.new()
		rw_out.position = Vector3(0.18, 0.0, -0.02)
		_box(rw_in, Vector3(0.19, 0.016, 0.095), Vector3(0.095, 0.0, 0.0), body_mat)
		_box(rw_out, Vector3(0.19, 0.012, 0.068), Vector3(0.09, 0.0, -0.025), wing_tip_mat, Vector3(0.0, -0.24, 0.0))
		rw_in.add_child(rw_out)
		g.add_child(rw_in)

		g.scale = Vector3.ONE * (1.12 if is_gull else 0.90)
		add_child(g)
		_birds.append({
			"node": g,
			"lwi": lw_in,
			"lwo": lw_out,
			"rwi": rw_in,
			"rwo": rw_out,
			"radius": 6.2 + float(i % 4) * 2.2,
			"height": 6.8 + float(i % 5) * 0.85,
			"angle": float(i) * (TAU / 10.0),
			"speed": 0.22 + float(i % 3) * 0.055,
			"phase": float(i) * 1.15,
		})


func _process(delta: float) -> void:
	_time += delta

	# Traffic driving loop
	for v in _vehicles:
		var pos: float = v["pos"] + v["dir"] * v["speed"] * delta
		if pos > 21.0:
			pos = -21.0
		elif pos < -21.0:
			pos = 21.0
		v["pos"] = pos
		var node: Node3D = v["node"]
		if v["axis"] == "x":
			node.position = Vector3(pos, FLOOR_Y - 0.02, v["fixed"])
		else:
			node.position = Vector3(v["fixed"], FLOOR_Y - 0.02, pos)

	# Drifting clouds
	for c in _clouds:
		var nx: float = c["x"] + c["speed"] * delta
		if nx > 24.0:
			nx = -24.0
		c["x"] = nx
		(c["node"] as Node3D).position = Vector3(nx, c["y"], c["z"])

	# Fountain ripple pulse
	if _fountain_ring:
		var fp := fmod(_time * 0.95, 1.0)
		var sc := 0.5 + fp * 2.1
		_fountain_ring.scale = Vector3(sc, 1.0, sc)
		(_fountain_ring.material_override as StandardMaterial3D).albedo_color.a = (1.0 - fp) * 0.72

	# Soaring birds with natural banking & two-segment wing articulation
	for b in _birds:
		var ang: float = b["angle"] + b["speed"] * delta
		b["angle"] = ang
		var r: float = b["radius"]
		var node: Node3D = b["node"]
		node.position = Vector3(cos(ang) * r, b["height"] + sin(_time * 1.2 + b["phase"]) * 0.28, sin(ang) * r - 1.8)
		# Position moves along tangent (-sin(ang), 0, +cos(ang)); +Z beak aligns with yaw = -ang
		node.rotation.y = -ang
		node.rotation.z = 0.22 # Natural inward bank toward the orbit center
		var glide_wave := sin(_time * 0.8 + b["phase"])
		var flap := sin(_time * 8.2 + b["phase"]) * (0.48 if glide_wave > -0.2 else 0.12)
		var wrist := sin(_time * 8.2 + b["phase"] - 0.7) * (0.36 if glide_wave > -0.2 else 0.06)
		(b["lwi"] as Node3D).rotation.z = flap
		(b["rwi"] as Node3D).rotation.z = -flap
		(b["lwo"] as Node3D).rotation.z = wrist
		(b["rwo"] as Node3D).rotation.z = -wrist

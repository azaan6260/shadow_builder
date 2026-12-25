class_name CityEnvironment
extends Node3D

## Immersive, mobile-friendly surrounding urban environment for PrismGrid 3D:
## - Perimeter asphalt roads with dashed yellow center lines, zebra crosswalks, sidewalks & streetlamps
## - Animated traffic (cars, taxis, vans, buses with wheels & headlights)
## - West Botanical Park & East Civic Plaza with trees, lawns, flower beds, benches & fountain
## - 10 surrounding skyline buildings with lit window stripes & rooftop details
## - 8 high drifting volumetric clouds & 10 flapping 3D birds circling overhead
## Static background meshes disable shadow casting so puzzle shadow readability stays razor sharp.

const FLOOR_Y := PuzzleRules.FLOOR_WORLD_Y

var _vehicles: Array[Dictionary] = []
var _clouds: Array[Dictionary] = []
var _birds: Array[Dictionary] = []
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


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_y: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = rot_y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_roads_and_sidewalks() -> void:
	var asphalt := _mat("#1e293b", 0.94, 0.02)
	var sidewalk := _mat("#94a3b8", 0.88, 0.04)
	var yellow_dash := _mat("#eab308", 0.65, 0.05)
	var white_stripe := _mat("#f8fafc", 0.72, 0.02)
	var y_road := FLOOR_Y - 0.032

	# Raised sidewalk ring hugging the central plot
	_box(self, Vector3(7.6, 0.045, 0.55), Vector3(0.0, y_road + 0.022, 3.85), sidewalk)
	_box(self, Vector3(7.6, 0.045, 0.55), Vector3(0.0, y_road + 0.022, -3.55), sidewalk)
	_box(self, Vector3(0.55, 0.045, 7.95), Vector3(-3.95, y_road + 0.022, 0.15), sidewalk)
	_box(self, Vector3(0.55, 0.045, 7.95), Vector3(3.95, y_road + 0.022, 0.15), sidewalk)

	# 4 Perimeter asphalt avenues (South, North, West, East)
	_box(self, Vector3(36.0, 0.02, 2.35), Vector3(0.0, y_road, 5.30), asphalt)
	_box(self, Vector3(36.0, 0.02, 2.35), Vector3(0.0, y_road, -4.95), asphalt)
	_box(self, Vector3(2.35, 0.02, 34.0), Vector3(-5.35, y_road, 0.15), asphalt)
	_box(self, Vector3(2.35, 0.02, 34.0), Vector3(5.35, y_road, 0.15), asphalt)

	# Dashed yellow center lane markings (E-W avenues)
	for z_lane in [5.30, -4.95]:
		for i in range(-15, 16):
			if absf(float(i)) < 4.5 and false:
				continue
			var wx := float(i) * 1.1
			if absf(wx - 5.35) < 1.15 or absf(wx + 5.35) < 1.15:
				continue
			_box(self, Vector3(0.52, 0.024, 0.08), Vector3(wx, y_road + 0.005, z_lane), yellow_dash)

	# Dashed yellow center lane markings (N-S avenues)
	for x_lane in [-5.35, 5.35]:
		for i in range(-14, 15):
			var wz := float(i) * 1.1
			if absf(wz - 5.30) < 1.15 or absf(wz + 4.95) < 1.15:
				continue
			_box(self, Vector3(0.08, 0.024, 0.52), Vector3(x_lane, y_road + 0.005, wz), yellow_dash)

	# Zebra crosswalks near the 4 plot corners
	for cw_z in [5.30, -4.95]:
		for side_x in [-3.95, 3.95]:
			for k in range(-3, 4):
				_box(self, Vector3(0.75, 0.026, 0.14), Vector3(side_x, y_road + 0.006, cw_z + float(k) * 0.28), white_stripe)
	for cw_x in [-5.35, 5.35]:
		for side_z in [3.85, -3.55]:
			for k in range(-3, 4):
				_box(self, Vector3(0.14, 0.026, 0.75), Vector3(cw_x + float(k) * 0.28, y_road + 0.006, side_z), white_stripe)


func _build_tree(pos: Vector3, scale_f: float = 1.0) -> void:
	var g := Node3D.new()
	g.position = pos
	g.scale = Vector3.ONE * scale_f
	add_child(g)

	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.09
	tm.bottom_radius = 0.13
	tm.height = 0.85
	tm.radial_segments = 7
	trunk.mesh = tm
	trunk.material_override = _mat("#78350f", 0.92)
	trunk.position = Vector3(0.0, 0.42, 0.0)
	trunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(trunk)

	var c1 := _mat("#16a34a", 0.86)
	var c2 := _mat("#22c55e", 0.86)
	var c3 := _mat("#15803d", 0.88)
	for cfg in [
		{"p": Vector3(0.0, 1.08, 0.0), "r": 0.48, "m": c1},
		{"p": Vector3(0.24, 0.92, 0.18), "r": 0.34, "m": c2},
		{"p": Vector3(-0.22, 0.95, -0.14), "r": 0.36, "m": c3},
	]:
		var leaf := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = cfg["r"]
		sp.height = float(cfg["r"]) * 1.9
		sp.radial_segments = 9
		sp.rings = 6
		leaf.mesh = sp
		leaf.material_override = cfg["m"]
		leaf.position = cfg["p"]
		leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(leaf)


func _build_parks_and_trees() -> void:
	var grass := _mat("#4ade80", 0.92)
	var path_mat := _mat("#e2e8f0", 0.88)
	var bench_wood := _mat("#92400e", 0.84)
	var flower_pink := _mat("#f43f5e", 0.72)
	var flower_gold := _mat("#fbbf24", 0.72)

	# West Botanical Park lawn
	_box(self, Vector3(6.8, 0.03, 9.5), Vector3(-10.1, FLOOR_Y - 0.02, 0.3), grass)
	_box(self, Vector3(1.1, 0.036, 9.5), Vector3(-10.1, FLOOR_Y - 0.016, 0.3), path_mat)
	for tz in [-3.4, -1.2, 1.0, 3.2]:
		_build_tree(Vector3(-8.0, FLOOR_Y, tz), 0.92 + fmod(absf(tz) * 0.13, 0.28))
		_build_tree(Vector3(-12.2, FLOOR_Y, tz + 0.4), 1.05 + fmod(absf(tz) * 0.11, 0.25))
	# Park benches & flower beds
	for bz in [-0.2, 2.2]:
		_box(self, Vector3(0.32, 0.18, 0.95), Vector3(-9.15, FLOOR_Y + 0.09, bz), bench_wood)
	_box(self, Vector3(0.85, 0.08, 1.5), Vector3(-8.6, FLOOR_Y + 0.04, -2.2), flower_pink)
	_box(self, Vector3(0.85, 0.08, 1.5), Vector3(-11.4, FLOOR_Y + 0.04, 1.8), flower_gold)

	# East Civic Garden Plaza with circular fountain
	_box(self, Vector3(6.8, 0.03, 9.5), Vector3(10.1, FLOOR_Y - 0.02, 0.3), grass)
	_box(self, Vector3(2.4, 0.036, 2.4), Vector3(9.4, FLOOR_Y - 0.015, 0.2), path_mat)
	var basin := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 1.05
	bm.bottom_radius = 1.12
	bm.height = 0.28
	bm.radial_segments = 16
	basin.mesh = bm
	basin.material_override = _mat("#cbd5e1", 0.72)
	basin.position = Vector3(9.4, FLOOR_Y + 0.14, 0.2)
	basin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(basin)

	var water := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 0.88
	wm.bottom_radius = 0.88
	wm.height = 0.08
	wm.radial_segments = 16
	water.mesh = wm
	water.material_override = _mat("#38bdf8", 0.15, 0.2, "#0ea5e9", 0.35)
	water.position = Vector3(9.4, FLOOR_Y + 0.25, 0.2)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

	for tz in [-3.4, -1.6, 2.1, 3.6]:
		_build_tree(Vector3(7.9, FLOOR_Y, tz), 0.90 + fmod(absf(tz) * 0.15, 0.3))
		_build_tree(Vector3(12.2, FLOOR_Y, tz - 0.3), 1.0 + fmod(absf(tz) * 0.12, 0.28))

	# South boulevard street trees
	for sx in [-8.2, -3.0, 2.8, 8.2]:
		_build_tree(Vector3(sx, FLOOR_Y, 7.2), 0.82)


func _build_skyline_buildings() -> void:
	var specs := [
		{"x": -9.8, "z": 9.8, "w": 3.4, "h": 7.6, "d": 2.8, "c": "#334155", "a": "#fbbf24"},
		{"x": -4.6, "z": 10.6, "w": 3.2, "h": 5.8, "d": 2.6, "c": "#475569", "a": "#38bdf8"},
		{"x": 1.2, "z": 10.8, "w": 3.8, "h": 6.4, "d": 2.8, "c": "#3b4c63", "a": "#fde68a"},
		{"x": 7.4, "z": 10.2, "w": 3.5, "h": 8.4, "d": 2.9, "c": "#1e293b", "a": "#22d3ee"},
		{"x": 11.4, "z": 8.8, "w": 2.8, "h": 5.6, "d": 2.6, "c": "#475569", "a": "#34d399"},
		{"x": -11.4, "z": -8.8, "w": 3.8, "h": 9.6, "d": 3.2, "c": "#1e293b", "a": "#38bdf8"},
		{"x": -6.4, "z": -9.6, "w": 3.6, "h": 11.4, "d": 3.2, "c": "#334155", "a": "#fbbf24"},
		{"x": -0.8, "z": -10.2, "w": 4.2, "h": 10.2, "d": 3.2, "c": "#3b4c63", "a": "#93c5fd"},
		{"x": 5.2, "z": -9.8, "w": 3.6, "h": 12.2, "d": 3.2, "c": "#1e293b", "a": "#fde68a"},
		{"x": 10.8, "z": -8.6, "w": 3.8, "h": 8.8, "d": 3.2, "c": "#475569", "a": "#67e8f9"},
	]
	var roof_mat := _mat("#64748b", 0.85)
	for sp in specs:
		var w := float(sp["w"])
		var h := float(sp["h"])
		var d := float(sp["d"])
		var bx := float(sp["x"])
		var bz := float(sp["z"])
		var b_mat := _mat(str(sp["c"]), 0.78, 0.14)
		var win_mat := _mat(str(sp["a"]), 0.25, 0.5, str(sp["a"]), 0.45)

		_box(self, Vector3(w, h, d), Vector3(bx, FLOOR_Y + h * 0.5, bz), b_mat)
		_box(self, Vector3(w * 1.03, 0.2, d * 1.03), Vector3(bx, FLOOR_Y + h + 0.1, bz), roof_mat)
		_box(self, Vector3(w * 0.34, 0.48, d * 0.34), Vector3(bx - w * 0.18, FLOOR_Y + h + 0.44, bz), roof_mat)

		# Lit horizontal window bands across front & back facades
		var rows := int(h / 1.15)
		for r in range(1, rows):
			var wy := FLOOR_Y + float(r) * 1.08
			_box(self, Vector3(w * 0.84, 0.24, d + 0.04), Vector3(bx, wy, bz), win_mat)


func _build_streetlamps() -> void:
	var pole_mat := _mat("#1e293b", 0.45, 0.75)
	var bulb_mat := _mat("#fef9c3", 0.2, 0.0, "#fef08a", 1.2)
	var coords := [
		Vector2(-3.75, 3.65), Vector2(0.0, 3.65), Vector2(3.75, 3.65),
		Vector2(-3.75, -3.45), Vector2(3.75, -3.45),
		Vector2(-3.75, 0.2), Vector2(3.75, 0.2),
	]
	for p in coords:
		_box(self, Vector3(0.07, 1.45, 0.07), Vector3(p.x, FLOOR_Y + 0.72, p.y), pole_mat)
		var bulb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.09
		sm.height = 0.18
		bulb.mesh = sm
		bulb.material_override = bulb_mat
		bulb.position = Vector3(p.x, FLOOR_Y + 1.48, p.y)
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bulb)


func _create_vehicle(color_hex: String, is_bus: bool) -> Node3D:
	var g := Node3D.new()
	var body_mat := _mat(color_hex, 0.35, 0.42)
	var glass_mat := _mat("#0f172a", 0.12, 0.75)
	var wheel_mat := _mat("#090d16", 0.9)
	var head_mat := _mat("#fef9c3", 0.2, 0.0, "#fef08a", 1.4)
	var tail_mat := _mat("#ef4444", 0.25, 0.0, "#dc2626", 1.0)

	var length := 1.45 if is_bus else 0.78
	var width := 0.48 if is_bus else 0.40
	var bh := 0.44 if is_bus else 0.20

	# Lower body
	_box(g, Vector3(length, bh, width), Vector3(0.0, bh * 0.5 + 0.10, 0.0), body_mat)
	# Cabin / windows
	if is_bus:
		_box(g, Vector3(length * 0.88, 0.16, width + 0.02), Vector3(0.0, bh * 0.72 + 0.10, 0.0), glass_mat)
	else:
		_box(g, Vector3(length * 0.54, 0.17, width * 0.86), Vector3(-0.04, bh + 0.17, 0.0), glass_mat)
		_box(g, Vector3(length * 0.44, 0.05, width * 0.82), Vector3(-0.04, bh + 0.27, 0.0), body_mat)

	# 4 Wheels
	var w_off := length * 0.32
	for sx in [-w_off, w_off]:
		for sz in [-width * 0.48, width * 0.48]:
			_box(g, Vector3(0.16, 0.16, 0.07), Vector3(sx, 0.08, sz), wheel_mat)

	# Headlights (+X front) & Taillights (-X rear)
	for sz in [-width * 0.32, width * 0.32]:
		_box(g, Vector3(0.04, 0.07, 0.09), Vector3(length * 0.5 + 0.01, 0.20, sz), head_mat)
		_box(g, Vector3(0.04, 0.06, 0.09), Vector3(-length * 0.5 - 0.01, 0.20, sz), tail_mat)
	return g


func _build_traffic() -> void:
	var lanes := [
		{"axis": "x", "fixed": 5.82, "dir": 1.0, "speed": 2.4, "pos": -8.0, "col": "#eab308", "bus": false},
		{"axis": "x", "fixed": 4.78, "dir": -1.0, "speed": 2.1, "pos": 6.0, "col": "#ef4444", "bus": false},
		{"axis": "x", "fixed": 5.82, "dir": 1.0, "speed": 1.65, "pos": 3.5, "col": "#f97316", "bus": true},
		{"axis": "x", "fixed": -4.45, "dir": -1.0, "speed": 2.25, "pos": -2.0, "col": "#f8fafc", "bus": false},
		{"axis": "x", "fixed": -5.45, "dir": 1.0, "speed": 2.0, "pos": 9.0, "col": "#38bdf8", "bus": false},
		{"axis": "z", "fixed": -4.85, "dir": 1.0, "speed": 2.0, "pos": -7.0, "col": "#10b981", "bus": false},
		{"axis": "z", "fixed": -5.85, "dir": -1.0, "speed": 2.3, "pos": 4.0, "col": "#eab308", "bus": false},
		{"axis": "z", "fixed": 4.85, "dir": -1.0, "speed": 1.9, "pos": 6.5, "col": "#6366f1", "bus": false},
	]
	for cfg in lanes:
		var node := _create_vehicle(str(cfg["col"]), bool(cfg["bus"]))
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
	var cloud_mat := _mat("#f8fafc", 0.96, 0.0)
	for i in range(8):
		var g := Node3D.new()
		var puffs := [
			{"p": Vector3(0.0, 0.0, 0.0), "r": 0.95},
			{"p": Vector3(0.85, -0.12, 0.15), "r": 0.72},
			{"p": Vector3(-0.82, -0.10, -0.12), "r": 0.68},
			{"p": Vector3(0.32, 0.26, -0.18), "r": 0.58},
		]
		for pf in puffs:
			var mi := MeshInstance3D.new()
			var sp := SphereMesh.new()
			sp.radius = pf["r"]
			sp.height = float(pf["r"]) * 1.45
			sp.radial_segments = 10
			sp.rings = 6
			mi.mesh = sp
			mi.material_override = cloud_mat
			mi.position = pf["p"]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g.add_child(mi)
		var sc := 0.85 + float(i % 3) * 0.28
		g.scale = Vector3(sc, sc * 0.75, sc)
		var start_x := -18.0 + float(i) * 5.2
		var cy := 10.6 + float(i % 4) * 1.15
		var cz := -11.5 - float(i % 3) * 3.8
		g.position = Vector3(start_x, cy, cz)
		add_child(g)
		_clouds.append({"node": g, "x": start_x, "y": cy, "z": cz, "speed": 0.42 + float(i % 3) * 0.16})


func _build_birds() -> void:
	var bird_mat := _mat("#0f172a", 0.8)
	for i in range(10):
		var g := Node3D.new()
		var lw := Node3D.new()
		var rw := Node3D.new()
		_box(lw, Vector3(0.32, 0.03, 0.10), Vector3(-0.16, 0.0, 0.0), bird_mat)
		_box(rw, Vector3(0.32, 0.03, 0.10), Vector3(0.16, 0.0, 0.0), bird_mat)
		g.add_child(lw)
		g.add_child(rw)
		add_child(g)
		_birds.append({
			"node": g,
			"lw": lw,
			"rw": rw,
			"radius": 5.5 + float(i % 4) * 2.1,
			"height": 6.4 + float(i % 5) * 0.9,
			"angle": float(i) * (TAU / 10.0),
			"speed": 0.24 + float(i % 3) * 0.06,
			"phase": float(i) * 0.9,
		})


func _process(delta: float) -> void:
	_time += delta

	# Traffic driving loop
	for v in _vehicles:
		var pos: float = v["pos"] + v["dir"] * v["speed"] * delta
		if pos > 17.0:
			pos = -17.0
		elif pos < -17.0:
			pos = 17.0
		v["pos"] = pos
		var node: Node3D = v["node"]
		if v["axis"] == "x":
			node.position = Vector3(pos, FLOOR_Y - 0.02, v["fixed"])
		else:
			node.position = Vector3(v["fixed"], FLOOR_Y - 0.02, pos)

	# Drifting clouds
	for c in _clouds:
		var nx: float = c["x"] + c["speed"] * delta
		if nx > 22.0:
			nx = -22.0
		c["x"] = nx
		(c["node"] as Node3D).position = Vector3(nx, c["y"], c["z"])

	# Circling birds with wing flaps
	for b in _birds:
		var ang: float = b["angle"] + b["speed"] * delta
		b["angle"] = ang
		var r: float = b["radius"]
		var node: Node3D = b["node"]
		node.position = Vector3(cos(ang) * r, b["height"] + sin(_time * 1.4 + b["phase"]) * 0.25, sin(ang) * r - 1.2)
		node.rotation.y = -ang
		var flap := sin(_time * 9.5 + b["phase"]) * 0.55
		(b["lw"] as Node3D).rotation.z = flap
		(b["rw"] as Node3D).rotation.z = -flap

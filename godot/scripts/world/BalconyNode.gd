class_name BalconyNode
extends Node3D

## 3D Balcony with 1-3 animated residents, VIP golden crown, Cool-Blue Shade-Seeker awning,
## billboarded comic speech bubbles when yelling, expanding sound-wave rings, and shadow preview ring.

const HAPPY_COLORS := ["#0ea5e9", "#10b981", "#f59e0b", "#8b5cf6", "#ec4899", "#14b8a6"]
const REGULAR_YELLS := ["COLD!", "SUN!", "MOVE!"]
const VIP_YELLS := ["VIP!", "MY SUN!"]
const HEAT_YELLS := ["HOT!", "SHADE!"]

var wx: int = 0
var wy: int = 0
var role: String = "regular"
var is_shaded: bool = false
var is_angry: bool = false
var has_light_tunnel: bool = false
var is_mirror_rescued: bool = false
var preview_hit: String = "" # "", "danger", "cool"

var _seed: int = 0
var _slab_width: float = 0.46
var _slab_depth: float = 0.42
var _residents: Array[Dictionary] = []
var _badge: MeshInstance3D
var _yell_label: Label3D
var _sound_ring_1: MeshInstance3D
var _sound_ring_2: MeshInstance3D
var _preview_ring: MeshInstance3D
var _time: float = 0.0


func setup(p_wx: int, p_wy: int, p_role: String, p_shaded: bool, p_angry: bool, p_tunnel: bool, wall_world_z: float, p_mirror_rescued: bool = false, show_full_label: bool = true) -> void:
	wx = p_wx
	wy = p_wy
	role = p_role
	is_shaded = p_shaded
	is_angry = p_angry
	has_light_tunnel = p_tunnel
	is_mirror_rescued = p_mirror_rescued

	var spacing := PuzzleRules.BLOCK_SPACING
	var off := PuzzleRules.get_balcony_offset(wx, wy)
	var world_x := (float(wx) + off.x) * spacing
	var world_y := PuzzleRules.FLOOR_WORLD_Y + (PuzzleRules.BALCONY_BASE_BLOCK_Y + (float(wy) + off.y) * PuzzleRules.BUILDING_FLOOR_BLOCK_RATIO) * spacing
	var world_z := (PuzzleRules.BALCONY_GRID_Z + off.z) * spacing
	position = Vector3(world_x, world_y, world_z)

	_seed = absi(wx * 17 + wy * 31)
	var people_count := 3 if _seed % 4 == 0 else 1 if _seed % 4 == 3 else 2
	_slab_width = (0.90 if people_count == 3 else 0.82 if people_count == 2 else 0.72) * spacing
	_slab_depth = 0.76 * spacing

	var is_vip := role == "vip"
	var is_seeker := role == "shade-seeker"
	var is_hot := is_angry and is_seeker      # Overheating Shade-Seeker -> RED
	var is_cold := is_angry and not is_seeker # Chilled shaded sun-lover -> BLUE

	# 1. Realistic recessed double-panel sliding patio door with charcoal frame, sill, lintel & sconces
	var door_z := wall_world_z - world_z + 0.015
	var door_w := _slab_width * 0.78
	var door_h := 0.56
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color("#262d36")
	frame_mat.roughness = 0.42
	frame_mat.metallic = 0.55

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color("#e2d9cb")
	stone_mat.roughness = 0.80

	var glass_door_mat := StandardMaterial3D.new()
	if is_hot:
		glass_door_mat.albedo_color = Color("#5c1010")
		glass_door_mat.emission = Color("#ef4444")
		glass_door_mat.emission_enabled = true
		glass_door_mat.emission_energy_multiplier = 0.52
	elif is_cold:
		glass_door_mat.albedo_color = Color("#122d5c")
		glass_door_mat.emission = Color("#3b82f6")
		glass_door_mat.emission_enabled = true
		glass_door_mat.emission_energy_multiplier = 0.50
	elif is_seeker:
		# Calm happy Shade-Seeker (teal/mint — distinct from angry cold blue!)
		glass_door_mat.albedo_color = Color("#134e4a")
		glass_door_mat.emission = Color("#14b8a6")
		glass_door_mat.emission_enabled = true
		glass_door_mat.emission_energy_multiplier = 0.22
	elif is_vip:
		glass_door_mat.albedo_color = Color("#3a4c5e")
		glass_door_mat.emission = Color("#f5c156")
		glass_door_mat.emission_enabled = true
		glass_door_mat.emission_energy_multiplier = 0.28
	else:
		glass_door_mat.albedo_color = Color("#31495e")
		glass_door_mat.emission = Color("#f3d28e")
		glass_door_mat.emission_enabled = true
		glass_door_mat.emission_energy_multiplier = 0.16
	glass_door_mat.roughness = 0.12
	glass_door_mat.metallic = 0.48

	# Outer dark anodized frame backing
	var door_frame := MeshInstance3D.new()
	var df_m := BoxMesh.new()
	df_m.size = Vector3(door_w + 0.05, door_h + 0.04, 0.036)
	door_frame.mesh = df_m
	door_frame.material_override = frame_mat
	door_frame.position = Vector3(0.0, 0.03, door_z)
	add_child(door_frame)

	# Two sliding glass panels separated by center stile
	var pane_w := (door_w - 0.04) * 0.5
	for side_x in [-1.0, 1.0]:
		var pane := MeshInstance3D.new()
		var p_m := BoxMesh.new()
		p_m.size = Vector3(pane_w, door_h - 0.08, 0.018)
		pane.mesh = p_m
		pane.material_override = glass_door_mat
		pane.position = Vector3(side_x * (pane_w * 0.5 + 0.012), 0.02, door_z + 0.014)
		add_child(pane)

		# Subtle interior linen curtain edge strip for lived-in warmth
		var drape := MeshInstance3D.new()
		var dr_m := BoxMesh.new()
		dr_m.size = Vector3(pane_w * 0.22, door_h - 0.10, 0.020)
		drape.mesh = dr_m
		var dr_mat := StandardMaterial3D.new()
		dr_mat.albedo_color = Color("#b94a4a") if is_hot else Color("#6085b8") if is_cold else Color("#e8dfd0")
		dr_mat.roughness = 0.92
		drape.material_override = dr_mat
		drape.position = Vector3(side_x * (door_w * 0.44), 0.02, door_z + 0.015)
		add_child(drape)

	# Horizontal transom bar & projecting stone lintel + threshold sill
	var transom := MeshInstance3D.new()
	var tr_m := BoxMesh.new()
	tr_m.size = Vector3(door_w + 0.02, 0.026, 0.044)
	transom.mesh = tr_m
	transom.material_override = frame_mat
	transom.position = Vector3(0.0, 0.03 + door_h * 0.30, door_z + 0.010)
	add_child(transom)

	var lintel := MeshInstance3D.new()
	var ln_m := BoxMesh.new()
	ln_m.size = Vector3(door_w + 0.12, 0.048, 0.075)
	lintel.mesh = ln_m
	lintel.material_override = stone_mat
	lintel.position = Vector3(0.0, 0.03 + door_h * 0.5 + 0.028, door_z + 0.022)
	add_child(lintel)

	var sill := MeshInstance3D.new()
	var sl_m := BoxMesh.new()
	sl_m.size = Vector3(door_w + 0.10, 0.036, 0.068)
	sill.mesh = sl_m
	sill.material_override = stone_mat
	sill.position = Vector3(0.0, -0.24, door_z + 0.020)
	add_child(sill)

	# Subtle crisp status transom glow strip (RED = too hot, BLUE = too cold, warm/gold/teal = happy!)
	var status_strip := MeshInstance3D.new()
	var ss_m := BoxMesh.new()
	ss_m.size = Vector3(door_w - 0.04, 0.030, 0.026)
	status_strip.mesh = ss_m
	var ss_mat := StandardMaterial3D.new()
	if is_hot:
		ss_mat.albedo_color = Color("#ef4444")
		ss_mat.emission = Color("#ef4444")
		ss_mat.emission_energy_multiplier = 1.75
	elif is_cold:
		ss_mat.albedo_color = Color("#60a5fa")
		ss_mat.emission = Color("#2563eb")
		ss_mat.emission_energy_multiplier = 1.75
	elif is_seeker:
		ss_mat.albedo_color = Color("#2dd4bf")
		ss_mat.emission = Color("#14b8a6")
		ss_mat.emission_energy_multiplier = 1.1
	elif is_vip:
		ss_mat.albedo_color = Color("#fbbf24")
		ss_mat.emission = Color("#f59e0b")
		ss_mat.emission_energy_multiplier = 1.25
	else:
		ss_mat.albedo_color = Color("#fde68a")
		ss_mat.emission = Color("#f59e0b")
		ss_mat.emission_energy_multiplier = 0.72
	ss_mat.emission_enabled = true
	status_strip.material_override = ss_mat
	status_strip.position = Vector3(0.0, 0.03 + door_h * 0.42, door_z + 0.020)
	add_child(status_strip)

	# Tiny brass wall sconce lights flanking the patio door
	var sconce_mat := StandardMaterial3D.new()
	sconce_mat.albedo_color = Color("#fff3c4")
	sconce_mat.emission_enabled = true
	sconce_mat.emission = Color("#fbbf24")
	sconce_mat.emission_energy_multiplier = 0.9
	for side_s in [-1.0, 1.0]:
		var sc := MeshInstance3D.new()
		var scm := BoxMesh.new()
		scm.size = Vector3(0.032, 0.068, 0.036)
		sc.mesh = scm
		sc.material_override = sconce_mat
		sc.position = Vector3(side_s * (door_w * 0.5 + 0.085), 0.14, door_z + 0.018)
		add_child(sc)

	# 2. VIP Crown or Shade-Seeker Diamond Emblem
	if is_vip or is_seeker:
		_badge = MeshInstance3D.new()
		var bm := SphereMesh.new()
		bm.radius = 0.085
		bm.height = 0.17
		bm.radial_segments = 4
		bm.rings = 2
		_badge.mesh = bm
		var b_mat := StandardMaterial3D.new()
		b_mat.albedo_color = Color("#fbbf24") if is_vip else Color("#2dd4bf") if is_shaded else Color("#ef4444")
		b_mat.emission_enabled = true
		b_mat.emission = Color("#f59e0b") if is_vip else Color("#0d9488") if is_shaded else Color("#dc2626")
		b_mat.emission_energy_multiplier = 0.95 if is_hot else 0.85
		_badge.material_override = b_mat
		_badge.position = Vector3(0.0, 0.52, _slab_depth * 0.12)
		add_child(_badge)

	# Shade-seeker overhead pergola awning (RED when overheating in sun, calm TEAL when shaded!)
	if is_seeker:
		var awning := MeshInstance3D.new()
		var am := BoxMesh.new()
		am.size = Vector3(_slab_width * 0.96, 0.034, _slab_depth * 0.9)
		awning.mesh = am
		var a_mat := StandardMaterial3D.new()
		a_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		a_mat.albedo_color = Color(0.08, 0.72, 0.65, 0.82) if is_shaded else Color(0.94, 0.22, 0.22, 0.86)
		a_mat.emission_enabled = true
		a_mat.emission = Color("#0d9488") if is_shaded else Color("#dc2626")
		a_mat.emission_energy_multiplier = 0.42 if is_shaded else 0.68
		awning.material_override = a_mat
		awning.position = Vector3(0.0, 0.34, 0.0)
		add_child(awning)

	# 3. Cantilevered concrete floor slab (RED = hot, BLUE = cold, calm neutral/gold/teal = normal/happy)
	var slab := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(_slab_width, 0.07, _slab_depth)
	slab.mesh = sm
	var s_mat := StandardMaterial3D.new()
	if is_hot:
		s_mat.albedo_color = Color("#7f1d1d")
	elif is_cold:
		s_mat.albedo_color = Color("#1e3a8a")
	elif is_seeker and is_shaded:
		s_mat.albedo_color = Color("#115e59")
	elif is_vip:
		s_mat.albedo_color = Color("#fef3c7")
	else:
		s_mat.albedo_color = Color("#cbd5e1")
	s_mat.roughness = 0.78
	slab.material_override = s_mat
	slab.position = Vector3(0.0, -0.28, 0.0)
	add_child(slab)

	# Structural concrete support corbels anchoring the cantilevered slab to the facade wall
	var corbel_mat := StandardMaterial3D.new()
	corbel_mat.albedo_color = Color("#b8afa0")
	corbel_mat.roughness = 0.84
	for cx_s in [-1.0, 1.0]:
		var corbel := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.055, 0.14, _slab_depth * 0.62)
		corbel.mesh = cm
		corbel.material_override = corbel_mat
		corbel.position = Vector3(cx_s * (_slab_width * 0.34), -0.37, -_slab_depth * 0.14)
		add_child(corbel)

	# 4. Safety glass balustrade & metal posts (front + sides)
	var rail_mat := StandardMaterial3D.new()
	if is_hot:
		rail_mat.albedo_color = Color("#ef4444")
	elif is_cold:
		rail_mat.albedo_color = Color("#3b82f6")
	elif is_vip:
		rail_mat.albedo_color = Color("#f59e0b")
	elif is_seeker:
		rail_mat.albedo_color = Color("#14b8a6")
	else:
		rail_mat.albedo_color = Color("#1e293b")
	rail_mat.metallic = 0.72
	rail_mat.roughness = 0.30

	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.albedo_color = Color(0.96, 0.32, 0.32, 0.38) if is_hot else Color(0.28, 0.56, 0.98, 0.38) if is_cold else Color(0.72, 0.88, 0.98, 0.30)
	glass_mat.roughness = 0.12
	glass_mat.metallic = 0.25

	var front_z := _slab_depth * 0.5 - 0.02
	var front_rail := MeshInstance3D.new()
	var frm := BoxMesh.new()
	frm.size = Vector3(_slab_width, 0.028, 0.028)
	front_rail.mesh = frm
	front_rail.material_override = rail_mat
	front_rail.position = Vector3(0.0, -0.02, front_z)
	add_child(front_rail)

	var front_glass := MeshInstance3D.new()
	var fgm := BoxMesh.new()
	fgm.size = Vector3(_slab_width - 0.04, 0.21, 0.012)
	front_glass.mesh = fgm
	front_glass.material_override = glass_mat
	front_glass.position = Vector3(0.0, -0.14, front_z)
	add_child(front_glass)

	for px in [-_slab_width * 0.48, 0.0, _slab_width * 0.48]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.022, 0.24, 0.022)
		post.mesh = pm
		post.material_override = rail_mat
		post.position = Vector3(px, -0.13, front_z)
		add_child(post)

	# Small terracotta potted plant on balcony corner for lived-in realism
	var pot := MeshInstance3D.new()
	var potm := CylinderMesh.new()
	potm.top_radius = 0.036
	potm.bottom_radius = 0.026
	potm.height = 0.055
	potm.radial_segments = 8
	pot.mesh = potm
	var pot_mat := StandardMaterial3D.new()
	pot_mat.albedo_color = Color("#b45309")
	pot_mat.roughness = 0.85
	pot.material_override = pot_mat
	pot.position = Vector3(-_slab_width * 0.36, -0.215, -_slab_depth * 0.24)
	add_child(pot)
	var bush := MeshInstance3D.new()
	var bsm := SphereMesh.new()
	bsm.radius = 0.042
	bsm.height = 0.072
	bsm.radial_segments = 8
	bsm.rings = 5
	bush.mesh = bsm
	var bush_mat := StandardMaterial3D.new()
	bush_mat.albedo_color = Color("#2f6f36")
	bush_mat.roughness = 0.88
	bush.material_override = bush_mat
	bush.position = Vector3(-_slab_width * 0.36, -0.165, -_slab_depth * 0.24)
	add_child(bush)

	# 5. Standing residents
	var layouts := []
	if people_count == 3:
		layouts = [
			{"x": -0.145, "z": 0.03, "rot": 0.22, "s": 0.68, "c": 0},
			{"x": 0.0, "z": -0.02, "rot": 0.0, "s": 0.72, "c": 2},
			{"x": 0.145, "z": 0.035, "rot": -0.22, "s": 0.66, "c": 4},
		]
	elif people_count == 2:
		layouts = [
			{"x": -0.105, "z": 0.025, "rot": 0.18, "s": 0.72, "c": 0},
			{"x": 0.105, "z": 0.02, "rot": -0.18, "s": 0.68, "c": 3},
		]
	else:
		layouts = [{"x": 0.0, "z": 0.03, "rot": 0.0, "s": 0.74, "c": 0}]

	for idx in range(layouts.size()):
		var cfg: Dictionary = layouts[idx]
		var shirt := Color("#dc2626") if is_hot else Color("#2563eb") if is_cold else Color(HAPPY_COLORS[(_seed + int(cfg["c"])) % HAPPY_COLORS.size()])
		var res_data := _build_resident(cfg["x"], cfg["z"], cfg["rot"], cfg["s"], shirt, float(_seed + idx) * 1.4)
		add_child(res_data["node"])
		_residents.append(res_data)

	# 6. Expanding sound-wave rings when yelling (RED = hot, BLUE = cold)
	if is_angry:
		var ring_col := Color("#ef4444") if is_hot else Color("#38bdf8")
		_sound_ring_1 = _create_ring(0.18, 0.22, ring_col, 0.68)
		_sound_ring_1.position = Vector3(0.0, 0.22, _slab_depth * 0.42)
		add_child(_sound_ring_1)
		_sound_ring_2 = _create_ring(0.18, 0.22, ring_col.lightened(0.22), 0.52)
		_sound_ring_2.position = Vector3(0.0, 0.22, _slab_depth * 0.42)
		add_child(_sound_ring_2)

	# 7. Crisp billboarded comic speech badge (compact & non-overlapping!)
	if is_angry or has_light_tunnel or is_mirror_rescued:
		_yell_label = Label3D.new()
		_yell_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_yell_label.no_depth_test = true
		_yell_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var stagger_y := 0.20 if ((absi(wx) + wy) % 2 == 1) else 0.0
		if is_angry:
			if show_full_label:
				_yell_label.font_size = 24
				_yell_label.pixel_size = 0.0038
				_yell_label.outline_size = 7
				if is_vip:
					_yell_label.text = VIP_YELLS[_seed % VIP_YELLS.size()]
					_yell_label.modulate = Color("#fef08a")
					_yell_label.outline_modulate = Color("#1e3a8a")
				elif is_hot:
					_yell_label.text = HEAT_YELLS[_seed % HEAT_YELLS.size()]
					_yell_label.modulate = Color("#fee2e2")
					_yell_label.outline_modulate = Color("#7f1d1d")
				else:
					_yell_label.text = REGULAR_YELLS[_seed % REGULAR_YELLS.size()]
					_yell_label.modulate = Color("#eff6ff")
					_yell_label.outline_modulate = Color("#1e3a8a")
				_yell_label.position = Vector3(0.0, 0.72 + stagger_y, _slab_depth * 0.26)
			else:
				# Compact '!' alert indicator (RED = hot, BLUE = cold)
				_yell_label.font_size = 26
				_yell_label.pixel_size = 0.0038
				_yell_label.outline_size = 7
				_yell_label.text = "!"
				_yell_label.modulate = Color("#fde047") if is_vip else Color("#fecaca") if is_hot else Color("#bfdbfe")
				_yell_label.outline_modulate = Color("#991b1b") if is_hot else Color("#1e3a8a")
				_yell_label.position = Vector3(0.0, 0.64, _slab_depth * 0.24)
		elif is_mirror_rescued:
			_yell_label.font_size = 20
			_yell_label.pixel_size = 0.0035
			_yell_label.outline_size = 6
			_yell_label.text = "MIRROR"
			_yell_label.modulate = Color("#fde047")
			_yell_label.outline_modulate = Color("#713f12")
			_yell_label.position = Vector3(0.0, 0.66, _slab_depth * 0.22)
		else:
			_yell_label.font_size = 20
			_yell_label.pixel_size = 0.0035
			_yell_label.outline_size = 6
			_yell_label.text = "SUN OK"
			_yell_label.modulate = Color("#5eead4")
			_yell_label.outline_modulate = Color("#134e4a")
			_yell_label.position = Vector3(0.0, 0.66, _slab_depth * 0.22)
		add_child(_yell_label)

	# 8. Live shadow-trace preview target ring (hidden until hovered block hits this balcony)
	_preview_ring = _create_ring(_slab_width * 0.48, _slab_width * 0.62, Color("#3b82f6"), 0.92)
	_preview_ring.position = Vector3(0.0, 0.08, _slab_depth * 0.56)
	_preview_ring.visible = false
	add_child(_preview_ring)


func set_preview_hit(kind: String) -> void:
	preview_hit = kind
	if _preview_ring == null:
		return
	if kind == "":
		_preview_ring.visible = false
		return
	_preview_ring.visible = true
	var mat := _preview_ring.material_override as StandardMaterial3D
	# Emerald = solves/cools a hot or rescued balcony; Blue = makes a sunny balcony cold!
	mat.albedo_color = Color(0.06, 0.73, 0.51, 0.92) if kind == "cool" else Color(0.23, 0.51, 0.96, 0.94)


func _build_resident(lx: float, lz: float, base_rot: float, s: float, shirt_col: Color, phase: float) -> Dictionary:
	var g := Node3D.new()
	g.position = Vector3(lx, -0.25, lz)
	g.rotation.y = base_rot
	g.scale = Vector3(s, s, s)

	var skin_tones := [Color("#f2c9a5"), Color("#e0ac82"), Color("#c6865c"), Color("#8d5524"), Color("#f5d5bb")]
	var hair_tones := [Color("#1c1917"), Color("#3b2314"), Color("#5c3a21"), Color("#a16207"), Color("#292524")]
	var pants_tones := [Color("#1e293b"), Color("#334155"), Color("#374151"), Color("#1e3a5f")]
	var p_idx := int(absf(phase * 3.1 + lx * 17.0)) % 5

	var is_hot_res := is_angry and role == "shade-seeker"
	var is_cold_res := is_angry and role != "shade-seeker"
	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color("#fca5a5") if is_hot_res else Color("#bfdbfe") if is_cold_res else skin_tones[p_idx]
	skin_mat.roughness = 0.68

	var hair_mat := StandardMaterial3D.new()
	hair_mat.albedo_color = hair_tones[(p_idx + _seed) % hair_tones.size()]
	hair_mat.roughness = 0.85

	var leg_mat := StandardMaterial3D.new()
	leg_mat.albedo_color = pants_tones[(p_idx + _seed) % pants_tones.size()]
	leg_mat.roughness = 0.82

	var shoe_mat := StandardMaterial3D.new()
	shoe_mat.albedo_color = Color("#18181b")
	shoe_mat.roughness = 0.55

	# Tapered trousers & shoes
	for x_off in [-0.048, 0.048]:
		var leg := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.036
		lm.bottom_radius = 0.026
		lm.height = 0.21
		lm.radial_segments = 8
		leg.mesh = lm
		leg.material_override = leg_mat
		leg.position = Vector3(x_off, 0.125, 0.0)
		g.add_child(leg)

		var shoe := MeshInstance3D.new()
		var sh_m := BoxMesh.new()
		sh_m.size = Vector3(0.052, 0.032, 0.088)
		shoe.mesh = sh_m
		shoe.material_override = shoe_mat
		shoe.position = Vector3(x_off, 0.016, 0.022)
		g.add_child(shoe)

	# Contoured waist/torso jacket (capsule-like ellipsoid)
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = shirt_col
	body_mat.roughness = 0.72
	if is_angry:
		body_mat.emission_enabled = true
		body_mat.emission = Color("#dc2626") if is_hot_res else Color("#1d4ed8")
		body_mat.emission_energy_multiplier = 0.38

	var torso := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.088
	tm.bottom_radius = 0.068
	tm.height = 0.22
	tm.radial_segments = 10
	torso.mesh = tm
	torso.scale = Vector3(1.12, 1.0, 0.68)
	torso.material_override = body_mat
	torso.position = Vector3(0.0, 0.315, 0.0)
	g.add_child(torso)

	# Rounded shoulders bar
	var sh_cap := MeshInstance3D.new()
	var scm := CapsuleMesh.new()
	scm.radius = 0.044
	scm.height = 0.21
	sh_cap.mesh = scm
	sh_cap.rotation.z = PI * 0.5
	sh_cap.material_override = body_mat
	sh_cap.position = Vector3(0.0, 0.405, 0.0)
	g.add_child(sh_cap)

	# Two-segment articulated arms with skin hands
	var l_arm := _make_arm(-0.105, -0.01, body_mat, skin_mat)
	g.add_child(l_arm)
	var r_arm := _make_arm(0.105, 0.01, body_mat, skin_mat)
	g.add_child(r_arm)

	# Neck
	var neck := MeshInstance3D.new()
	var nm := CylinderMesh.new()
	nm.top_radius = 0.028
	nm.bottom_radius = 0.032
	nm.height = 0.055
	nm.radial_segments = 8
	neck.mesh = nm
	neck.material_override = skin_mat
	neck.position = Vector3(0.0, 0.45, 0.0)
	g.add_child(neck)

	# Natural proportioned head
	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.078
	hm.height = 0.168
	hm.radial_segments = 12
	hm.rings = 8
	head.mesh = hm
	head.material_override = skin_mat
	head.position = Vector3(0.0, 0.525, 0.0)
	g.add_child(head)

	# Sculpted hair cap
	var hair := MeshInstance3D.new()
	var hrm := SphereMesh.new()
	hrm.radius = 0.082
	hrm.height = 0.125
	hrm.radial_segments = 10
	hrm.rings = 6
	hair.mesh = hrm
	hair.material_override = hair_mat
	hair.position = Vector3(0.0, 0.555, -0.014)
	g.add_child(hair)

	# Subtle eyes facing forward (+Z)
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color("#0f172a")
	for ex in [-0.025, 0.025]:
		var eye := MeshInstance3D.new()
		var em_s := SphereMesh.new()
		em_s.radius = 0.010
		em_s.height = 0.020
		eye.mesh = em_s
		eye.material_override = eye_mat
		eye.position = Vector3(ex, 0.532, 0.070)
		g.add_child(eye)

	# Floating red "!" anger indicator
	var excl: MeshInstance3D = null
	if is_angry:
		excl = MeshInstance3D.new()
		var em := BoxMesh.new()
		em.size = Vector3(0.044, 0.15, 0.044)
		excl.mesh = em
		var e_mat := StandardMaterial3D.new()
		e_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		e_mat.albedo_color = Color("#ef4444") if is_hot_res else Color("#3b82f6")
		excl.material_override = e_mat
		excl.position = Vector3(0.0, 0.78, 0.0)
		g.add_child(excl)

	return {
		"node": g,
		"l_arm": l_arm,
		"r_arm": r_arm,
		"excl": excl,
		"base_rot": base_rot,
		"phase": phase,
	}


func _make_arm(sx: float, x_tilt: float, sleeve_mat: Material, skin_mat: Material) -> Node3D:
	var arm := Node3D.new()
	arm.position = Vector3(sx, 0.40, 0.0)
	var upper := MeshInstance3D.new()
	var um := CylinderMesh.new()
	um.top_radius = 0.028
	um.bottom_radius = 0.024
	um.height = 0.115
	um.radial_segments = 8
	upper.mesh = um
	upper.material_override = sleeve_mat
	upper.position = Vector3(x_tilt, -0.055, 0.0)
	arm.add_child(upper)

	var fore := MeshInstance3D.new()
	var fm := CylinderMesh.new()
	fm.top_radius = 0.022
	fm.bottom_radius = 0.018
	fm.height = 0.105
	fm.radial_segments = 8
	fore.mesh = fm
	fore.material_override = skin_mat
	fore.position = Vector3(x_tilt * 1.4, -0.155, 0.015)
	fore.rotation.x = -0.25
	arm.add_child(fore)

	var hand := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.022
	hm.height = 0.044
	hand.mesh = hm
	hand.material_override = skin_mat
	hand.position = Vector3(x_tilt * 1.6, -0.21, 0.032)
	arm.add_child(hand)
	return arm


func _create_ring(inner_r: float, outer_r: float, col: Color, alpha: float) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = inner_r
	tm.outer_radius = outer_r
	tm.rings = 20
	tm.ring_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.rotation.x = PI * 0.5
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = true
	mat.albedo_color = Color(col.r, col.g, col.b, alpha)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _process(delta: float) -> void:
	_time += delta
	if _badge:
		_badge.rotation.y = _time * 1.4
		_badge.position.y = 0.52 + sin(_time * 2.8 + float(wx + wy)) * 0.03

	for r in _residents:
		var node: Node3D = r["node"]
		var ph: float = r["phase"]
		var base_rot: float = r["base_rot"]
		var la: Node3D = r["l_arm"]
		var ra: Node3D = r["r_arm"]
		var excl: MeshInstance3D = r["excl"]
		if is_angry:
			node.position.y = -0.25 + absf(sin(_time * 13.0 + ph)) * 0.075
			node.rotation.y = base_rot + sin(_time * 11.0 + ph) * 0.32
			la.rotation.z = 2.55 + sin(_time * 17.0 + ph) * 0.38
			ra.rotation.z = -2.55 - cos(_time * 17.0 + ph) * 0.38
			if excl:
				excl.position.y = 0.74 + sin(_time * 11.0 + ph) * 0.045
		else:
			node.position.y = -0.25 + sin(_time * 2.2 + ph) * 0.012
			node.rotation.y = base_rot + sin(_time * 1.4 + ph) * 0.1
			la.rotation.z = 0.22 + sin(_time * 2.1 + ph) * 0.06
			ra.rotation.z = -0.22 - sin(_time * 2.1 + ph) * 0.06

	if _yell_label:
		if is_angry:
			_yell_label.position.y = 0.78 + absf(sin(_time * 8.5 + float(_seed))) * 0.055
			var pop := 1.0 + sin(_time * 14.0 + float(_seed)) * 0.06
			_yell_label.scale = Vector3(pop, pop, pop)
		else:
			_yell_label.position.y = 0.70 + sin(_time * 3.0 + float(_seed)) * 0.025

	if _sound_ring_1 and is_angry:
		var p1 := fmod(_time * 1.65 + float(_seed) * 0.19, 1.0)
		_sound_ring_1.scale = Vector3.ONE * (0.6 + p1 * 2.2)
		var m1 := _sound_ring_1.material_override as StandardMaterial3D
		m1.albedo_color.a = (1.0 - p1) * 0.72
	if _sound_ring_2 and is_angry:
		var p2 := fmod(_time * 1.65 + float(_seed) * 0.19 + 0.5, 1.0)
		_sound_ring_2.scale = Vector3.ONE * (0.6 + p2 * 2.2)
		var m2 := _sound_ring_2.material_override as StandardMaterial3D
		m2.albedo_color.a = (1.0 - p2) * 0.58
	if _preview_ring and _preview_ring.visible:
		var ps := 1.0 + sin(_time * 10.0) * 0.12
		_preview_ring.scale = Vector3(ps, ps, ps)

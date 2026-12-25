class_name BalconyNode
extends Node3D

## 3D Balcony with 1-3 animated residents, VIP golden crown, Cool-Blue Shade-Seeker awning,
## billboarded comic speech bubbles when yelling, expanding sound-wave rings, and shadow preview ring.

const HAPPY_COLORS := ["#0ea5e9", "#10b981", "#f59e0b", "#8b5cf6", "#ec4899", "#14b8a6"]
const REGULAR_YELLS := ["HEY! MY SUN!", "MOVE IT!", "TOO DARK!", "NO SHADE!", "WHOA! SHADOW!"]
const VIP_YELLS := ["VIP! MOVE IT!", "MY GOLDEN VIEW!", "SUING YOU!"]
const HEAT_YELLS := ["SO HOT!", "NEED SHADE!", "MELTING!"]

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


func setup(p_wx: int, p_wy: int, p_role: String, p_shaded: bool, p_angry: bool, p_tunnel: bool, wall_world_z: float, p_mirror_rescued: bool = false) -> void:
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

	# 1. Doorway glass on facade wall
	var door := MeshInstance3D.new()
	var d_mesh := BoxMesh.new()
	d_mesh.size = Vector3(_slab_width * 0.78, 0.56, 0.03)
	door.mesh = d_mesh
	var d_mat := StandardMaterial3D.new()
	if is_angry:
		d_mat.albedo_color = Color("#ea580c") if is_seeker else Color("#450a0a")
		d_mat.emission = Color("#f97316") if is_seeker else Color("#991b1b")
	elif is_seeker:
		d_mat.albedo_color = Color("#0e7490")
		d_mat.emission = Color("#22d3ee")
	elif is_vip:
		d_mat.albedo_color = Color("#fde047")
		d_mat.emission = Color("#f59e0b")
	else:
		d_mat.albedo_color = Color("#fef08a")
		d_mat.emission = Color("#fde047")
	d_mat.emission_enabled = true
	d_mat.emission_energy_multiplier = 0.55 if is_angry else 0.8
	door.material_override = d_mat
	door.position = Vector3(0.0, 0.04, wall_world_z - world_z + 0.02)
	add_child(door)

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
		b_mat.albedo_color = Color("#fbbf24") if is_vip else Color("#22d3ee") if is_shaded else Color("#fb923c")
		b_mat.emission_enabled = true
		b_mat.emission = Color("#f59e0b") if is_vip else Color("#06b6d4") if is_shaded else Color("#ea580c")
		b_mat.emission_energy_multiplier = 0.85
		_badge.material_override = b_mat
		_badge.position = Vector3(0.0, 0.52, _slab_depth * 0.12)
		add_child(_badge)

	# Shade-seeker overhead pergola awning
	if is_seeker:
		var awning := MeshInstance3D.new()
		var am := BoxMesh.new()
		am.size = Vector3(_slab_width * 0.96, 0.032, _slab_depth * 0.9)
		awning.mesh = am
		var a_mat := StandardMaterial3D.new()
		a_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		a_mat.albedo_color = Color(0.02, 0.71, 0.83, 0.82) if is_shaded else Color(0.98, 0.45, 0.09, 0.82)
		a_mat.emission_enabled = true
		a_mat.emission = Color("#0891b2") if is_shaded else Color("#ea580c")
		a_mat.emission_energy_multiplier = 0.45
		awning.material_override = a_mat
		awning.position = Vector3(0.0, 0.34, 0.0)
		add_child(awning)

	# 3. Cantilevered concrete floor slab
	var slab := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(_slab_width, 0.07, _slab_depth)
	slab.mesh = sm
	var s_mat := StandardMaterial3D.new()
	if is_angry:
		s_mat.albedo_color = Color("#9a3412") if is_seeker else Color("#7f1d1d")
	elif is_seeker and is_shaded:
		s_mat.albedo_color = Color("#164e63")
	elif is_vip:
		s_mat.albedo_color = Color("#fef3c7")
	else:
		s_mat.albedo_color = Color("#cbd5e1")
	s_mat.roughness = 0.78
	slab.material_override = s_mat
	slab.position = Vector3(0.0, -0.28, 0.0)
	add_child(slab)

	# 4. Safety glass balustrade & metal posts (front + sides)
	var rail_mat := StandardMaterial3D.new()
	if is_angry:
		rail_mat.albedo_color = Color("#f97316") if is_seeker else Color("#ef4444")
	elif is_vip:
		rail_mat.albedo_color = Color("#f59e0b")
	elif is_seeker:
		rail_mat.albedo_color = Color("#06b6d4")
	else:
		rail_mat.albedo_color = Color("#1e293b")
	rail_mat.metallic = 0.72
	rail_mat.roughness = 0.30

	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.albedo_color = Color(0.72, 0.88, 0.98, 0.32) if not is_angry else Color(0.98, 0.45, 0.45, 0.30)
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
		var shirt := Color("#dc2626") if is_angry else Color(HAPPY_COLORS[(_seed + int(cfg["c"])) % HAPPY_COLORS.size()])
		var res_data := _build_resident(cfg["x"], cfg["z"], cfg["rot"], cfg["s"], shirt, float(_seed + idx) * 1.4)
		add_child(res_data["node"])
		_residents.append(res_data)

	# 6. Expanding sound-wave rings when yelling
	if is_angry:
		var ring_col := Color("#fb923c") if is_seeker else Color("#fbbf24") if is_vip else Color("#ef4444")
		_sound_ring_1 = _create_ring(0.18, 0.22, ring_col, 0.65)
		_sound_ring_1.position = Vector3(0.0, 0.22, _slab_depth * 0.42)
		add_child(_sound_ring_1)
		_sound_ring_2 = _create_ring(0.18, 0.22, ring_col.lightened(0.25), 0.5)
		_sound_ring_2.position = Vector3(0.0, 0.22, _slab_depth * 0.42)
		add_child(_sound_ring_2)

	# 7. Crisp billboarded comic speech bubble (Label3D)
	if is_angry or has_light_tunnel or is_mirror_rescued:
		_yell_label = Label3D.new()
		_yell_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_yell_label.no_depth_test = true
		_yell_label.font_size = 34 if is_angry else 26
		_yell_label.pixel_size = 0.0048
		_yell_label.outline_size = 10
		if is_angry:
			if is_vip:
				_yell_label.text = VIP_YELLS[_seed % VIP_YELLS.size()]
				_yell_label.modulate = Color("#fde047")
				_yell_label.outline_modulate = Color("#7f1d1d")
			elif is_seeker:
				_yell_label.text = HEAT_YELLS[_seed % HEAT_YELLS.size()]
				_yell_label.modulate = Color("#ffedd5")
				_yell_label.outline_modulate = Color("#9a3412")
			else:
				_yell_label.text = REGULAR_YELLS[_seed % REGULAR_YELLS.size()]
				_yell_label.modulate = Color("#ffffff")
				_yell_label.outline_modulate = Color("#b91c1c")
			_yell_label.position = Vector3(0.0, 0.78, _slab_depth * 0.22)
		elif is_mirror_rescued:
			_yell_label.text = "MIRROR!"
			_yell_label.modulate = Color("#fde047")
			_yell_label.outline_modulate = Color("#713f12")
			_yell_label.position = Vector3(0.0, 0.72, _slab_depth * 0.22)
		else:
			_yell_label.text = "SUN THRU!"
			_yell_label.modulate = Color("#67e8f9")
			_yell_label.outline_modulate = Color("#083344")
			_yell_label.position = Vector3(0.0, 0.70, _slab_depth * 0.22)
		add_child(_yell_label)

	# 8. Live shadow-trace preview target ring (hidden until hovered block hits this balcony)
	_preview_ring = _create_ring(_slab_width * 0.48, _slab_width * 0.62, Color("#ef4444"), 0.92)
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
	mat.albedo_color = Color(0.13, 0.83, 0.93, 0.92) if kind == "cool" else Color(0.94, 0.27, 0.27, 0.92)


func _build_resident(lx: float, lz: float, base_rot: float, s: float, shirt_col: Color, phase: float) -> Dictionary:
	var g := Node3D.new()
	g.position = Vector3(lx, -0.25, lz)
	g.rotation.y = base_rot
	g.scale = Vector3(s, s, s)

	var skin_tones := [Color("#f2c9a5"), Color("#e0ac82"), Color("#c6865c"), Color("#8d5524"), Color("#f5d5bb")]
	var hair_tones := [Color("#1c1917"), Color("#3b2314"), Color("#5c3a21"), Color("#a16207"), Color("#292524")]
	var pants_tones := [Color("#1e293b"), Color("#334155"), Color("#374151"), Color("#1e3a5f")]
	var p_idx := int(absf(phase * 3.1 + lx * 17.0)) % 5

	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color("#fca5a5") if is_angry else skin_tones[p_idx]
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
		body_mat.emission = Color("#991b1b")
		body_mat.emission_energy_multiplier = 0.35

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
		e_mat.albedo_color = Color("#ef4444")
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

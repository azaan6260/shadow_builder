class_name PuzzleRules
extends RefCounted

## Pure deterministic math & validation engine for PrismGrid 3D (Godot 4 port of src/types/puzzle.ts).
## Operates solely on Dictionaries/Arrays so it runs cleanly in headless unit tests & gameplay alike.

const BLOCK_SPACING: float = 0.56
const FLOOR_WORLD_Y: float = -2.08
const BALCONY_GRID_Z: float = -2.75

const GRID_MIN: int = -3
const GRID_MAX: int = 3
const GRID_Z_MIN: int = -2
const GRID_Z_MAX: int = 2
const STAGING_Z_MIN: int = 3
const STAGING_Z_MAX: int = 4
const ALL_Z_MAX: int = 4
const GRID_Y_MIN: int = 0
const GRID_Y_MAX: int = 14

const BLOCK_HEIGHT_SCALE: float = 1.0
const BRIDGE_PLATE_THICKNESS: float = 0.12
const BUILDING_FLOOR_BLOCK_RATIO: float = 2.0
const BALCONY_BASE_BLOCK_Y: float = 0.72

const DEFAULT_LIGHT_POSITION := Vector3(0.0, 10.07, 12.0)


static func is_bridge_plate(shape: String) -> bool:
	return shape == "bridge-plate"


static func is_mirror_block(shape: String) -> bool:
	return shape == "mirror-block"


static func does_shape_block_sun(shape: String) -> bool:
	# Hollow pipe-frame (Blank Block) and Mirror Block let sunlight pass through; solid blocks & steel Bridge Plates cast shadows
	return shape != "pipe-frame" and shape != "mirror-block"


## Horizontal X step (-1, 0, +1) that a Mirror Block bounces sunlight toward based on its Y rotation.
## In Godot right-handed Y-up space, local forward (-Z) rotated by rot.y has X = -sin(rot.y).
static func get_mirror_beam_dx(rot: Vector3) -> int:
	var fwd_x := -sin(rot.y)
	if fwd_x > 0.5:
		return 1
	if fwd_x < -0.5:
		return -1
	return 0


## Exact Law-of-Reflection mirror surface normal: bisects incoming sun direction (toward sun)
## and outgoing target direction (toward balcony), ensuring angle of incidence == angle of reflection.
static func compute_mirror_normal(sun_pos: Vector3, from_world: Vector3, to_world: Vector3) -> Vector3:
	var to_sun := sun_pos.normalized()
	var to_tgt := (to_world - from_world)
	if to_tgt.length_squared() < 1e-6:
		return to_sun
	var r_dir := to_tgt.normalized()
	var half_v := to_sun + r_dir
	if half_v.length_squared() < 1e-5:
		return Vector3.UP
	return half_v.normalized()


## Exact Law-of-Reflection outgoing ray given sun position and mirror surface normal.
static func compute_reflected_ray(sun_pos: Vector3, mirror_normal: Vector3) -> Vector3:
	var incident := -sun_pos.normalized()
	var n := mirror_normal.normalized()
	return (incident - 2.0 * incident.dot(n) * n).normalized()


static func get_balcony_offset(wx: int, wy: int) -> Vector3:
	var s1: float = sin(float(wx) * 12.9898 + float(wy) * 78.233) * 43758.5453
	var fx: float = s1 - floorf(s1)
	var s2: float = sin(float(wx) * 39.346 + float(wy) * 11.135) * 23421.631
	var fy: float = s2 - floorf(s2)
	var s3: float = sin(float(wx) * 73.156 + float(wy) * 52.719) * 19283.412
	var fz: float = s3 - floorf(s3)
	return Vector3((fx - 0.5) * 0.28, (fy - 0.5) * 0.26, (fz - 0.5) * 0.1)


static func rotate_piece_by_axis(current_dims: Vector3i, current_rot: Vector3, axis: String) -> Dictionary:
	var w := current_dims.x
	var h := current_dims.y
	var d := current_dims.z
	var next_dims := Vector3i(w, h, d)
	if axis == "x":
		next_dims = Vector3i(w, d, h)
	elif axis == "y":
		next_dims = Vector3i(d, h, w)
	else:
		next_dims = Vector3i(h, w, d)

	var cx := cos(current_rot.x)
	var sx := sin(current_rot.x)
	var cy := cos(current_rot.y)
	var sy := sin(current_rot.y)
	var cz := cos(current_rot.z)
	var sz := sin(current_rot.z)

	# M = Rx(rx) * Ry(ry) * Rz(rz) matching Three.js intrinsic XYZ order
	var m00 := cy * cz
	var m01 := -cy * sz
	var m02 := sy
	var m10 := sx * sy * cz + cx * sz
	var m11 := -sx * sy * sz + cx * cz
	var m12 := -sx * cy
	var m20 := -cx * sy * cz + sx * sz
	var m21 := cx * sy * sz + sx * cz
	var m22 := cx * cy

	var n00 := m00
	var n01 := m01
	var n02 := m02
	var n10 := m10
	var n11 := m11
	var n12 := m12
	var n20 := m20
	var n21 := m21
	var n22 := m22

	if axis == "x":
		n10 = -m20; n11 = -m21; n12 = -m22
		n20 = m10;  n21 = m11;  n22 = m12
	elif axis == "y":
		n00 = m20;  n01 = m21;  n02 = m22
		n20 = -m00; n21 = -m01; n22 = -m02
	else:
		n00 = -m10; n01 = -m11; n02 = -m12
		n10 = m00;  n11 = m01;  n12 = m02

	var next_ry := asin(clampf(n02, -1.0, 1.0))
	var next_rx := 0.0
	var next_rz := 0.0
	if absf(n02) < 0.9999:
		next_rx = atan2(-n12, n22)
		next_rz = atan2(-n01, n00)
	else:
		next_rx = atan2(n21, n11)
		next_rz = 0.0

	var half_pi := PI * 0.5
	return {
		"dims": next_dims,
		"rotation": Vector3(
			_snap_quarter(next_rx, half_pi),
			_snap_quarter(next_ry, half_pi),
			_snap_quarter(next_rz, half_pi)
		),
	}


static func _snap_quarter(rad: float, half_pi: float) -> float:
	var q := roundf(rad / half_pi) * half_pi
	return 0.0 if absf(q) < 1e-6 else q


static func get_piece_visual_height(piece: Dictionary, spacing: float = BLOCK_SPACING) -> float:
	if is_bridge_plate(str(piece.get("shape", ""))):
		return BRIDGE_PLATE_THICKNESS * spacing
	return float(piece["dims"].y) * spacing * BLOCK_HEIGHT_SCALE


## Computes exact flush visual world centers for every piece, accounting for ultra-thin Bridge Plates
## so any block placed on top of a Bridge Plate sits directly on the steel plate with zero air gap.
static func compute_all_piece_visual_centers(pieces: Array, spacing: float = BLOCK_SPACING) -> Dictionary:
	var sorted: Array[Dictionary] = clone_pieces(pieces)
	sorted.sort_custom(func(a, b): return a["position"].y < b["position"].y)

	var top_by_col := {} # "x,z" -> highest visual top world Y so far
	var centers := {}    # piece_id -> Vector3
	for p in sorted:
		var pos: Vector3i = p["position"]
		var dims: Vector3i = p["dims"]
		var bottom_y := FLOOR_WORLD_Y
		for dx in range(dims.x):
			for dz in range(dims.z):
				var k := "%d,%d" % [pos.x + dx, pos.z + dz]
				if top_by_col.has(k):
					bottom_y = maxf(bottom_y, float(top_by_col[k]))
		var h := get_piece_visual_height(p, spacing)
		var top_y := bottom_y + h
		for dx in range(dims.x):
			for dz in range(dims.z):
				var k := "%d,%d" % [pos.x + dx, pos.z + dz]
				top_by_col[k] = top_y
		centers[p["id"]] = Vector3(
			(float(pos.x) + float(dims.x - 1) * 0.5) * spacing,
			bottom_y + h * 0.5,
			(float(pos.z) + float(dims.z - 1) * 0.5) * spacing
		)
	return centers


static func get_piece_world_center(pos: Vector3i, dims: Vector3i, spacing: float = BLOCK_SPACING) -> Vector3:
	var unit_h := spacing * BLOCK_HEIGHT_SCALE
	return Vector3(
		(float(pos.x) + float(dims.x - 1) * 0.5) * spacing,
		FLOOR_WORLD_Y + (float(pos.y) + float(dims.y) * 0.5) * unit_h,
		(float(pos.z) + float(dims.z - 1) * 0.5) * spacing
	)


static func get_occupied_cells(pos: Vector3i, dims: Vector3i) -> Array[Vector3i]:
	var cells: Array[Vector3i] = []
	for dx in range(dims.x):
		for dy in range(dims.y):
			for dz in range(dims.z):
				cells.append(Vector3i(pos.x + dx, pos.y + dy, pos.z + dz))
	return cells


static func derive_blocks_from_pieces(pieces: Array) -> Array[Dictionary]:
	var blocks: Array[Dictionary] = []
	for piece in pieces:
		var pos: Vector3i = piece["position"]
		var dims: Vector3i = piece["dims"]
		var pid: String = piece["id"]
		var shape: String = piece["shape"]
		var idx := 0
		for dx in range(dims.x):
			for dy in range(dims.y):
				for dz in range(dims.z):
					blocks.append({
						"id": "%s-cell-%d" % [pid, idx],
						"pieceId": pid,
						"shape": shape,
						"x": pos.x + dx,
						"y": pos.y + dy,
						"z": pos.z + dz,
						"visible": true,
					})
					idx += 1
	return blocks


static func is_piece_in_central_zone(piece: Dictionary, allowed_floor_set: Dictionary) -> bool:
	var pos: Vector3i = piece["position"]
	var dims: Vector3i = piece["dims"]
	var inside := (
		pos.x >= GRID_MIN
		and pos.x + dims.x - 1 <= GRID_MAX
		and pos.z >= GRID_Z_MIN
		and pos.z + dims.z - 1 <= GRID_Z_MAX
	)
	if not inside:
		return false
	if pos.y == 0 and allowed_floor_set.size() > 0:
		if is_bridge_plate(str(piece.get("shape", ""))):
			for dx in range(dims.x):
				for dz in range(dims.z):
					if allowed_floor_set.has("%d,%d" % [pos.x + dx, pos.z + dz]):
						return true
			return false
		for dx in range(dims.x):
			for dz in range(dims.z):
				var key := "%d,%d" % [pos.x + dx, pos.z + dz]
				if not allowed_floor_set.has(key):
					return false
	return true


static func calculate_gravity_drop(
	target_x: int,
	target_z: int,
	current_blocks: Array,
	exclude_piece_id: String = "",
	dims: Vector3i = Vector3i(1, 1, 1)
) -> int:
	var highest_y := -1
	for block in current_blocks:
		if not block.get("visible", true):
			continue
		if exclude_piece_id != "" and block["pieceId"] == exclude_piece_id:
			continue
		var bx: int = block["x"]
		var by: int = block["y"]
		var bz: int = block["z"]
		if bx >= target_x and bx < target_x + dims.x and bz >= target_z and bz < target_z + dims.z:
			if by > highest_y:
				highest_y = by
	return 0 if highest_y == -1 else highest_y + 1


static func clone_piece(piece: Dictionary) -> Dictionary:
	return piece.duplicate(true)


static func clone_pieces(pieces: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in pieces:
		out.append(p.duplicate(true))
	return out


static func settle_pieces_with_gravity(pieces: Array) -> Array[Dictionary]:
	var sorted: Array[Dictionary] = clone_pieces(pieces)
	sorted.sort_custom(func(a, b): return a["position"].y < b["position"].y)

	var settled_by_id := {}
	var settled_list: Array[Dictionary] = []
	for piece in sorted:
		var settled_blocks := derive_blocks_from_pieces(settled_list)
		var pos: Vector3i = piece["position"]
		var dims: Vector3i = piece["dims"]
		var drop_y := calculate_gravity_drop(pos.x, pos.z, settled_blocks, piece["id"], dims)
		var np: Dictionary = piece.duplicate(true)
		np["position"] = Vector3i(pos.x, drop_y, pos.z)
		settled_list.append(np)
		settled_by_id[np["id"]] = np

	var ordered: Array[Dictionary] = []
	for orig in pieces:
		ordered.append(settled_by_id.get(orig["id"], orig.duplicate(true)))
	return ordered


static func is_valid_piece_position(
	pieces: Array,
	moving_piece_id: String,
	candidate_pos: Vector3i,
	dims: Vector3i,
	allowed_floor_set: Dictionary,
	max_height: int = GRID_Y_MAX + 1
) -> bool:
	var in_central := candidate_pos.z + dims.z - 1 <= GRID_Z_MAX
	var effective_max_top := mini(GRID_Y_MAX + 1, max_height) if in_central else GRID_Y_MAX + 1

	if (
		candidate_pos.x < GRID_MIN
		or candidate_pos.x + dims.x - 1 > GRID_MAX
		or candidate_pos.y < GRID_Y_MIN
		or candidate_pos.y + dims.y > effective_max_top
		or candidate_pos.z < GRID_Z_MIN
		or candidate_pos.z + dims.z - 1 > ALL_Z_MAX
	):
		return false

	# Prevent straddling between Central Building Zone and Staging Area
	var min_z := candidate_pos.z
	var max_z := candidate_pos.z + dims.z - 1
	if min_z <= GRID_Z_MAX and max_z > GRID_Z_MAX:
		return false

	# Detect moving piece shape (bridge-plate can span garden gaps when anchored!)
	var moving_shape := ""
	for p in pieces:
		if p["id"] == moving_piece_id:
			moving_shape = str(p.get("shape", ""))
			break
	var is_bridge := is_bridge_plate(moving_shape)

	# Build lookup of cells occupied by OTHER pieces (and specifically bridge-plate tops)
	var other_cell_map := {}
	var bridge_top_set := {}
	var candidate_cells := get_occupied_cells(candidate_pos, dims)
	for other in pieces:
		if other["id"] == moving_piece_id:
			continue
		var other_is_bridge := is_bridge_plate(str(other.get("shape", "")))
		var other_cells := get_occupied_cells(other["position"], other["dims"])
		for oc in other_cells:
			for cc in candidate_cells:
				if cc == oc:
					return false
			other_cell_map["%d,%d,%d" % [oc.x, oc.y, oc.z]] = true
			if other_is_bridge:
				bridge_top_set["%d,%d,%d" % [oc.x, oc.y + 1, oc.z]] = true

	# Enforce strict NO-ghost-spot placement inside the Central Building Zone!
	if max_z <= GRID_Z_MAX and allowed_floor_set.size() > 0:
		if is_bridge:
			if candidate_pos.y == 0:
				# Ground bridge: at least 1 cell must rest on a real buildable pad
				var anchored := false
				for dx in range(dims.x):
					for dz in range(dims.z):
						if allowed_floor_set.has("%d,%d" % [candidate_pos.x + dx, candidate_pos.z + dz]):
							anchored = true
				if not anchored:
					return false
			else:
				# Elevated Skybridge (y > 0): BOTH ends must rest on solid/blank tower blocks so it truly connects TWO towers!
				var end_a := Vector3i(candidate_pos.x, candidate_pos.y - 1, candidate_pos.z)
				var end_b := Vector3i(candidate_pos.x + dims.x - 1, candidate_pos.y - 1, candidate_pos.z + dims.z - 1)
				if not other_cell_map.has("%d,%d,%d" % [end_a.x, end_a.y, end_a.z]):
					return false
				if not other_cell_map.has("%d,%d,%d" % [end_b.x, end_b.y, end_b.z]):
					return false
		else:
			# Normal blocks: EVERY footprint cell must be directly supported at y-1 (if y>0)
			# AND trace downward either to an allowed concrete pad OR to a physical Bridge Plate deck!
			for dx in range(dims.x):
				for dz in range(dims.z):
					var cx := candidate_pos.x + dx
					var cz := candidate_pos.z + dz
					if candidate_pos.y == 0:
						if not allowed_floor_set.has("%d,%d" % [cx, cz]):
							return false
					else:
						if not other_cell_map.has("%d,%d,%d" % [cx, candidate_pos.y - 1, cz]):
							return false
						var on_pad := allowed_floor_set.has("%d,%d" % [cx, cz])
						var on_bridge_stack := false
						if not on_pad:
							for sy in range(candidate_pos.y, 0, -1):
								if bridge_top_set.has("%d,%d,%d" % [cx, sy, cz]):
									on_bridge_stack = true
									break
								if not other_cell_map.has("%d,%d,%d" % [cx, sy - 1, cz]):
									break
						if not on_pad and not on_bridge_stack:
							return false
	return true


static func count_supported_bottom_cells(
	cx: int,
	drop_y: int,
	cz: int,
	dims: Vector3i,
	settled_other_blocks: Array,
	exclude_piece_id: String = ""
) -> Dictionary:
	var supporting_ids := {}
	if drop_y <= 0:
		return {"supported_cells": dims.x * dims.z, "supporting_ids": supporting_ids}
	var supported := 0
	var support_y := drop_y - 1
	for dx in range(dims.x):
		for dz in range(dims.z):
			var bx := cx + dx
			var bz := cz + dz
			for b in settled_other_blocks:
				if not b.get("visible", true):
					continue
				if exclude_piece_id != "" and b["pieceId"] == exclude_piece_id:
					continue
				if b["x"] == bx and b["y"] == support_y and b["z"] == bz:
					supported += 1
					supporting_ids[b["pieceId"]] = true
					break
	return {"supported_cells": supported, "supporting_ids": supporting_ids}


static func resolve_best_placement_anchor(
	target_piece: Dictionary,
	target_x: int,
	target_z: int,
	pieces: Array,
	allowed_floor_set: Dictionary,
	prefer_left_x: bool = false,
	prefer_back_z: bool = false,
	avoid_current_pos: bool = false,
	max_height: int = GRID_Y_MAX + 1
) -> Dictionary:
	var tid: String = target_piece["id"]
	var tdims: Vector3i = target_piece["dims"]
	var tpos: Vector3i = target_piece["position"]

	var other_pieces: Array[Dictionary] = []
	for p in pieces:
		if p["id"] != tid:
			other_pieces.append(p)
	var settled_others := settle_pieces_with_gravity(other_pieces)
	var settled_other_blocks := derive_blocks_from_pieces(settled_others)

	var targeting_staging := target_z >= STAGING_Z_MIN
	var min_z := STAGING_Z_MIN if targeting_staging else GRID_Z_MIN
	var max_z := (ALL_Z_MAX - tdims.z + 1) if targeting_staging else (GRID_Z_MAX - tdims.z + 1)

	var dx_order: Array[int] = []
	for dx in range(tdims.x):
		dx_order.append((tdims.x - 1 - dx) if prefer_left_x else dx)
	var dz_order: Array[int] = []
	for dz in range(tdims.z):
		dz_order.append((tdims.z - 1 - dz) if prefer_back_z else dz)

	var seen := {}
	var candidate_anchors: Array[Vector2i] = []
	for dx in dx_order:
		for dz in dz_order:
			var cx := clampi(target_x - dx, GRID_MIN, GRID_MAX - tdims.x + 1)
			var cz := clampi(target_z - dz, min_z, max_z)
			var k := "%d,%d" % [cx, cz]
			if not seen.has(k):
				seen[k] = true
				candidate_anchors.append(Vector2i(cx, cz))

	var target_cell_top_y := calculate_gravity_drop(target_x, target_z, settled_other_blocks, tid, Vector3i(1, 1, 1))
	var has_support_at_cell := target_cell_top_y > 0

	var settled_map := {}
	for s in settled_others:
		settled_map[s["id"]] = s

	var evaluated: Array[Dictionary] = []
	for i in range(candidate_anchors.size()):
		var a := candidate_anchors[i]
		var drop_y := calculate_gravity_drop(a.x, a.y, settled_other_blocks, tid, tdims)
		var pos := Vector3i(a.x, drop_y, a.y)
		var test_pieces: Array[Dictionary] = []
		for p in pieces:
			if p["id"] == tid:
				var mp: Dictionary = p.duplicate(true)
				mp["position"] = pos
				test_pieces.append(mp)
			else:
				test_pieces.append(settled_map.get(p["id"], p))
		var valid := is_valid_piece_position(test_pieces, tid, pos, tdims, allowed_floor_set, max_height)
		var sup := count_supported_bottom_cells(a.x, drop_y, a.y, tdims, settled_other_blocks, tid)
		var rests_on_cell := (drop_y == target_cell_top_y) if has_support_at_cell else (drop_y == 0)
		evaluated.append({
			"pos": pos,
			"is_valid": valid,
			"is_current": pos == tpos,
			"is_elevated": drop_y > 0,
			"rests_on_cell": rests_on_cell,
			"supported_cells": sup["supported_cells"],
			"order_index": i,
		})

	var valid_list := evaluated.filter(func(c): return c["is_valid"])
	if valid_list.size() > 0:
		var pool := valid_list.filter(func(c): return not c["is_current"]) if avoid_current_pos else valid_list
		if pool.size() == 0:
			pool = valid_list
		if not has_support_at_cell and tpos.y > 0:
			for c in pool:
				if c["is_elevated"]:
					return {"grid_pos": c["pos"], "settled_others": settled_others, "is_valid": true}
		pool.sort_custom(func(a, b):
			if a["rests_on_cell"] != b["rests_on_cell"]:
				return a["rests_on_cell"]
			if a["supported_cells"] != b["supported_cells"]:
				return a["supported_cells"] > b["supported_cells"]
			return a["order_index"] < b["order_index"]
		)
		return {"grid_pos": pool[0]["pos"], "settled_others": settled_others, "is_valid": true}

	var fallback: Vector3i = evaluated[0]["pos"] if evaluated.size() > 0 else tpos
	return {"grid_pos": fallback, "settled_others": settled_others, "is_valid": false}


static func _slab_axis(min_v: float, max_v: float, origin_v: float, dir_v: float) -> Vector2:
	if absf(dir_v) < 1e-6:
		if origin_v < min_v or origin_v > max_v:
			return Vector2(1.0, -1.0) # empty sentinel
		return Vector2(-1e20, 1e20)
	var t1 := (min_v - origin_v) / dir_v
	var t2 := (max_v - origin_v) / dir_v
	return Vector2(minf(t1, t2), maxf(t1, t2))


static func is_balcony_shaded_by_blocks(
	wx: int,
	wy: int,
	central_zone_blocks: Array,
	light_pos: Vector3 = DEFAULT_LIGHT_POSITION
) -> bool:
	var off := get_balcony_offset(wx, wy)
	var bx := float(wx) + off.x
	var by := BALCONY_BASE_BLOCK_Y + (float(wy) + off.y) * BUILDING_FLOOR_BLOCK_RATIO
	var bz := BALCONY_GRID_Z + off.z

	var samples: Array[Vector3] = [
		Vector3(bx, by, bz),
		Vector3(bx - 0.2, by, bz),
		Vector3(bx + 0.2, by, bz),
		Vector3(bx, by + 0.34, bz - 0.06),
		Vector3(bx, by - 0.34, bz + 0.06),
	]

	for block in central_zone_blocks:
		if not block.get("visible", true) or not does_shape_block_sun(block["shape"]):
			continue
		var is_br := is_bridge_plate(str(block["shape"]))
		var min_x := float(block["x"]) - 0.51
		var max_x := float(block["x"]) + 0.51
		var min_y := float(block["y"]) * BLOCK_HEIGHT_SCALE - 0.02
		var max_y := (float(block["y"]) + (BRIDGE_PLATE_THICKNESS + 0.02 if is_br else 1.02)) * BLOCK_HEIGHT_SCALE
		var min_z := float(block["z"]) - 0.51
		var max_z := float(block["z"]) + 0.51

		for pt in samples:
			var sx := _slab_axis(min_x, max_x, pt.x, light_pos.x)
			if sx.x > sx.y:
				continue
			var sy := _slab_axis(min_y, max_y, pt.y, light_pos.y)
			if sy.x > sy.y:
				continue
			var sz := _slab_axis(min_z, max_z, pt.z, light_pos.z)
			if sz.x > sz.y:
				continue
			var t_enter := maxf(0.001, maxf(sx.x, maxf(sy.x, sz.x)))
			var t_exit := minf(sx.y, minf(sy.y, sz.y))
			if t_enter <= t_exit:
				return true
	return false


static func find_pipe_frames_on_balcony_ray(
	wx: int,
	wy: int,
	central_zone_blocks: Array,
	light_pos: Vector3 = DEFAULT_LIGHT_POSITION
) -> Array[String]:
	var hit_keys: Array[String] = []
	var pipe_blocks: Array[Dictionary] = []
	for b in central_zone_blocks:
		if b.get("visible", true) and str(b["shape"]) == "pipe-frame":
			pipe_blocks.append(b)
	if pipe_blocks.is_empty():
		return hit_keys

	var off := get_balcony_offset(wx, wy)
	var bx := float(wx) + off.x
	var by := BALCONY_BASE_BLOCK_Y + (float(wy) + off.y) * BUILDING_FLOOR_BLOCK_RATIO
	var bz := BALCONY_GRID_Z + off.z

	var samples: Array[Vector3] = [
		Vector3(bx, by, bz),
		Vector3(bx - 0.18, by, bz),
		Vector3(bx + 0.18, by, bz),
		Vector3(bx, by + 0.28, bz - 0.04),
	]

	for block in pipe_blocks:
		var min_x := float(block["x"]) - 0.48
		var max_x := float(block["x"]) + 0.48
		var min_y := float(block["y"]) * BLOCK_HEIGHT_SCALE
		var max_y := float(block["y"] + 1) * BLOCK_HEIGHT_SCALE
		var min_z := float(block["z"]) - 0.48
		var max_z := float(block["z"]) + 0.48
		var intersects := false
		for pt in samples:
			var sx := _slab_axis(min_x, max_x, pt.x, light_pos.x)
			if sx.x > sx.y:
				continue
			var sy := _slab_axis(min_y, max_y, pt.y, light_pos.y)
			if sy.x > sy.y:
				continue
			var sz := _slab_axis(min_z, max_z, pt.z, light_pos.z)
			if sz.x > sz.y:
				continue
			var t_enter := maxf(0.001, maxf(sx.x, maxf(sy.x, sz.x)))
			var t_exit := minf(sx.y, minf(sy.y, sz.y))
			if t_enter <= t_exit:
				intersects = true
				break
		if intersects:
			hit_keys.append("%d,%d,%d" % [block["x"], block["y"], block["z"]])
	return hit_keys


static func check_win_condition(
	pieces: Array,
	window_coords: Array,
	allowed_floor_set: Dictionary,
	options: Dictionary = {}
) -> Dictionary:
	var max_height: int = options.get("max_height", GRID_Y_MAX + 1)
	var max_allowed_shaded: int = options.get("max_allowed_shaded", 0)
	var sun_pos: Vector3 = options.get("sun_position", DEFAULT_LIGHT_POSITION)

	var vip_set := {}
	for v in options.get("vip_balconies", []):
		vip_set["%d-%d" % [v.x, v.y]] = true

	var shade_seeker_set := {}
	for s in options.get("shade_seeker_balconies", []):
		shade_seeker_set["%d-%d" % [s.x, s.y]] = true

	var blocks := derive_blocks_from_pieces(pieces)
	var central_blocks: Array[Dictionary] = []
	var current_max_top_y := 0
	for b in blocks:
		if b["z"] >= GRID_Z_MIN and b["z"] <= GRID_Z_MAX:
			central_blocks.append(b)
			if b["y"] + 1 > current_max_top_y:
				current_max_top_y = b["y"] + 1
	var is_height_valid := current_max_top_y <= max_height

	var blocked_windows: Array[Vector2i] = []
	var blocked_set := {}
	var shaded_vip: Array[Vector2i] = []
	var shaded_regular: Array[Vector2i] = []
	var unsat_seekers: Array[Vector2i] = []
	var sat_seekers: Array[Vector2i] = []
	var angry_set := {}

	for wc in window_coords:
		var key := "%d-%d" % [wc.x, wc.y]
		var shaded := is_balcony_shaded_by_blocks(wc.x, wc.y, central_blocks, sun_pos)
		var is_vip := vip_set.has(key)
		var is_seeker := shade_seeker_set.has(key)
		if shaded:
			blocked_windows.append(wc)
			blocked_set[key] = true
		if is_seeker:
			if shaded:
				sat_seekers.append(wc)
			else:
				unsat_seekers.append(wc)
				angry_set[key] = true
		elif is_vip:
			if shaded:
				shaded_vip.append(wc)
				angry_set[key] = true
		else:
			if shaded:
				shaded_regular.append(wc)
				angry_set[key] = true

	# Mirror Blocks ('mirror-block'): redirect a golden sunbeam north (-Z) shifted by dx (-1, 0, +1) from Y rotation!
	var mirror_rescued_set := {}
	var mirror_rescued_balconies: Array[Vector2i] = []
	var mirror_beam_links: Array[Dictionary] = []
	for p in pieces:
		if not is_mirror_block(str(p.get("shape", ""))):
			continue
		var mp: Vector3i = p["position"]
		if mp.z < GRID_Z_MIN or mp.z > GRID_Z_MAX:
			continue
		var dx := get_mirror_beam_dx(p.get("rotation", Vector3.ZERO))
		var target_x := clampi(mp.x + dx, GRID_MIN, GRID_MAX)
		# Prefer rescuing a currently shaded regular or VIP balcony in target_x column within reachable floor height
		var best_wc := Vector2i(-999, -999)
		var best_dist := 999.0
		var approx_floor := float(mp.y) / BUILDING_FLOOR_BLOCK_RATIO
		for wc in window_coords:
			var wk := "%d-%d" % [wc.x, wc.y]
			if wc.x != target_x or shade_seeker_set.has(wk):
				continue
			var fdist := absf(float(wc.y) - approx_floor)
			if fdist > 1.8:
				continue
			# Strongly prefer shaded balconies so mirrors actively save them!
			var score_d := fdist - (10.0 if blocked_set.has(wk) and not mirror_rescued_set.has(wk) else 0.0)
			if score_d < best_dist:
				best_dist = score_d
				best_wc = wc
		if best_wc.x != -999:
			var rkey := "%d-%d" % [best_wc.x, best_wc.y]
			mirror_beam_links.append({"from": mp, "to": best_wc, "rescued": blocked_set.has(rkey)})
			if blocked_set.has(rkey) and not mirror_rescued_set.has(rkey):
				mirror_rescued_set[rkey] = true
				mirror_rescued_balconies.append(best_wc)

	# Re-evaluate final anger/happiness with Mirror rescues applied!
	shaded_vip.clear()
	shaded_regular.clear()
	angry_set.clear()
	for wc in window_coords:
		var key := "%d-%d" % [wc.x, wc.y]
		var shaded := blocked_set.has(key)
		var rescued := mirror_rescued_set.has(key)
		if shade_seeker_set.has(key):
			if not shaded:
				angry_set[key] = true
		elif vip_set.has(key):
			if shaded and not rescued:
				shaded_vip.append(wc)
				angry_set[key] = true
		else:
			if shaded and not rescued:
				shaded_regular.append(wc)
				angry_set[key] = true

	var happy_count := window_coords.size() - angry_set.size()
	var angry_count := angry_set.size()

	# Blank-block (pipe-frame) Light Tunnels
	var light_tunnel_balconies: Array[Vector2i] = []
	var light_tunnel_balcony_set := {}
	var light_tunnel_pipe_keys := {}
	for wc in window_coords:
		var key := "%d-%d" % [wc.x, wc.y]
		if blocked_set.has(key) or shade_seeker_set.has(key):
			continue
		var hits := find_pipe_frames_on_balcony_ray(wc.x, wc.y, central_blocks, sun_pos)
		if hits.size() > 0:
			light_tunnel_balconies.append(wc)
			light_tunnel_balcony_set[key] = true
			for hk in hits:
				light_tunnel_pipe_keys[hk] = true

	var placed_count := 0
	var unplaced_count := 0
	var blank_in_staging := 0
	var blank_placed := 0
	var bridge_in_staging := 0
	var bridge_placed := 0
	var mirror_in_staging := 0
	var mirror_placed := 0
	for p in pieces:
		var shp := str(p["shape"])
		var is_blank := shp == "pipe-frame"
		var is_br := is_bridge_plate(shp)
		var is_mir := is_mirror_block(shp)
		if is_piece_in_central_zone(p, allowed_floor_set):
			placed_count += 1
			if is_blank: blank_placed += 1
			if is_br: bridge_placed += 1
			if is_mir: mirror_placed += 1
		else:
			unplaced_count += 1
			if is_blank: blank_in_staging += 1
			if is_br: bridge_in_staging += 1
			if is_mir: mirror_in_staging += 1
	var all_placed := unplaced_count == 0 and pieces.size() > 0

	var is_win := (
		all_placed
		and is_height_valid
		and shaded_vip.size() == 0
		and unsat_seekers.size() == 0
		and shaded_regular.size() <= max_allowed_shaded
	)

	return {
		"is_win": is_win,
		"max_height": max_height,
		"current_max_top_y": current_max_top_y,
		"is_height_valid": is_height_valid,
		"max_allowed_shaded": max_allowed_shaded,
		"vip_balcony_set": vip_set,
		"shade_seeker_set": shade_seeker_set,
		"blocked_windows": blocked_windows,
		"blocked_window_set": blocked_set,
		"shaded_vip_balconies": shaded_vip,
		"shaded_regular_balconies": shaded_regular,
		"unsatisfied_shade_seekers": unsat_seekers,
		"satisfied_shade_seekers": sat_seekers,
		"angry_balcony_set": angry_set,
		"happy_balconies_count": happy_count,
		"angry_balconies_count": angry_count,
		"placed_pieces_count": placed_count,
		"unplaced_pieces_count": unplaced_count,
		"total_pieces": pieces.size(),
		"all_blocks_placed": all_placed,
		"light_tunnel_balconies": light_tunnel_balconies,
		"light_tunnel_balcony_set": light_tunnel_balcony_set,
		"light_tunnel_pipe_keys": light_tunnel_pipe_keys,
		"light_tunnel_count": light_tunnel_balconies.size(),
		"mirror_rescued_balconies": mirror_rescued_balconies,
		"mirror_rescued_set": mirror_rescued_set,
		"mirror_beam_links": mirror_beam_links,
		"blank_blocks_in_staging": blank_in_staging,
		"blank_blocks_placed": blank_placed,
		"bridge_plates_in_staging": bridge_in_staging,
		"bridge_plates_placed": bridge_placed,
		"mirrors_in_staging": mirror_in_staging,
		"mirrors_placed": mirror_placed,
	}

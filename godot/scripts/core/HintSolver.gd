class_name HintSolver
extends RefCounted

## Solution-Aware 3D Architectural Blueprint Hint Solver.
## Uses each piece's verified blueprint target pose when available, prioritizing
## high-impact moves (rescuing balconies, cooling Shade-Seekers, placing Bridge
## Plates / Blank Blocks / Mirror Blocks, clearing misplaced blockers, and
## building towers bottom-up) and always falling back cleanly so players are
## never falsely told "no move available" while a puzzle is still unsolved.


static func _short_name(n: String) -> String:
	return n.split(" (")[0]


static func _piece_label(piece: Dictionary) -> String:
	var shp := str(piece.get("shape", ""))
	if shp == "pipe-frame":
		return "Blank Block"
	if PuzzleRules.is_bridge_plate(shp):
		return "Bridge Plate"
	if PuzzleRules.is_mirror_block(shp):
		return "Mirror Block"
	return _short_name(str(piece.get("name", "Block")))


static func _get_unique_orientations(piece: Dictionary) -> Array[Dictionary]:
	var start_dims: Vector3i = piece["dims"]
	var start_rot: Vector3 = piece["rotation"]
	if PuzzleRules.is_mirror_block(str(piece.get("shape", ""))):
		var start_dx := PuzzleRules.get_mirror_beam_dx(start_rot)
		var out: Array[Dictionary] = []
		var targets := [
			{"dx": 0, "rot": Vector3(0.0, 0.0, 0.0)},
			{"dx": -1, "rot": Vector3(0.0, PI * 0.5, 0.0)},
			{"dx": 1, "rot": Vector3(0.0, -PI * 0.5, 0.0)},
		]
		for t in targets:
			var tdx: int = t["dx"]
			var steps := 0 if tdx == start_dx else 1
			out.append({"dims": start_dims, "rotation": t["rot"], "steps": steps})
		return out

	if PuzzleRules.is_bridge_plate(str(piece.get("shape", ""))):
		var b_out: Array[Dictionary] = [{"dims": start_dims, "rotation": start_rot, "steps": 0}]
		var bry := PuzzleRules.rotate_piece_by_axis(start_dims, start_rot, "y")
		if bry["dims"] != start_dims:
			b_out.append({"dims": bry["dims"], "rotation": bry["rotation"], "steps": 1})
		return b_out

	var variants: Array[Dictionary] = [
		{"dims": start_dims, "rotation": start_rot, "steps": 0}
	]
	var seen := {"%d,%d,%d" % [start_dims.x, start_dims.y, start_dims.z]: true}

	var try_add := func(res: Dictionary, steps: int):
		var d: Vector3i = res["dims"]
		var k := "%d,%d,%d" % [d.x, d.y, d.z]
		if not seen.has(k):
			seen[k] = true
			variants.append({"dims": d, "rotation": res["rotation"], "steps": steps})

	var ry := PuzzleRules.rotate_piece_by_axis(start_dims, start_rot, "y")
	try_add.call(ry, 1)
	var rx := PuzzleRules.rotate_piece_by_axis(start_dims, start_rot, "x")
	try_add.call(rx, 1)
	var rz := PuzzleRules.rotate_piece_by_axis(start_dims, start_rot, "z")
	try_add.call(rz, 1)
	try_add.call(PuzzleRules.rotate_piece_by_axis(rx["dims"], rx["rotation"], "y"), 2)
	try_add.call(PuzzleRules.rotate_piece_by_axis(rz["dims"], rz["rotation"], "y"), 2)
	return variants


static func _rot_close(a: Vector3, b: Vector3) -> bool:
	return (
		absf(angle_difference(a.x, b.x)) < 0.08
		and absf(angle_difference(a.y, b.y)) < 0.08
		and absf(angle_difference(a.z, b.z)) < 0.08
	)


static func _infer_target_pose(piece: Dictionary) -> Dictionary:
	if not piece.has("target_position"):
		return {}
	var tpos: Vector3i = piece["target_position"]
	var trot: Vector3 = piece.get("target_rotation", piece["rotation"])
	var shp := str(piece.get("shape", ""))
	var tdims: Vector3i = piece.get("base_dims", piece["dims"])
	if PuzzleRules.is_mirror_block(shp):
		return {"pos": tpos, "rot": trot, "dims": piece["dims"]}
	if _rot_close(piece["rotation"], trot):
		return {"pos": tpos, "rot": trot, "dims": piece["dims"]}
	# Derive rotated dims from base_dims (or current dims) by checking axis orientations
	var cur_dims: Vector3i = piece["dims"]
	if cur_dims.x == cur_dims.y and cur_dims.y == cur_dims.z:
		return {"pos": tpos, "rot": trot, "dims": cur_dims}
	var seed_piece := piece.duplicate(true)
	seed_piece["dims"] = tdims
	seed_piece["rotation"] = Vector3.ZERO
	for v in _get_unique_orientations(seed_piece):
		if _rot_close(v["rotation"], trot):
			return {"pos": tpos, "rot": trot, "dims": v["dims"]}
	# Also try rotating from current orientation
	for v in _get_unique_orientations(piece):
		if _rot_close(v["rotation"], trot):
			return {"pos": tpos, "rot": trot, "dims": v["dims"]}
	return {"pos": tpos, "rot": trot, "dims": cur_dims}


static func _is_piece_at_target(piece: Dictionary, pose: Dictionary) -> bool:
	if pose.is_empty():
		return true
	if piece["position"] != pose["pos"]:
		return false
	if PuzzleRules.is_mirror_block(str(piece.get("shape", ""))):
		return PuzzleRules.get_mirror_beam_dx(piece["rotation"]) == PuzzleRules.get_mirror_beam_dx(pose["rot"])
	return piece["dims"] == pose["dims"]


static func _cell_key(c: Vector3i) -> String:
	return "%d,%d,%d" % [c.x, c.y, c.z]


static func _win_opts_from_input(input: Dictionary) -> Dictionary:
	return {
		"max_height": input["max_height"],
		"max_allowed_shaded": input["max_allowed_shaded"],
		"vip_balconies": input["vip_balconies"],
		"shade_seeker_balconies": input["shade_seeker_balconies"],
		"sun_position": input["sun_position"],
	}


static func _build_hint_dict(
	piece: Dictionary,
	pos: Vector3i,
	dims: Vector3i,
	rot: Vector3,
	action_type: String,
	reason: String
) -> Dictionary:
	var shp := str(piece.get("shape", ""))
	return {
		"piece_id": piece["id"],
		"piece_name": _piece_label(piece),
		"target_pos": pos,
		"target_dims": dims,
		"target_rotation": rot,
		"action_type": action_type,
		"is_blank_block": shp == "pipe-frame",
		"reason": reason,
	}


static func _try_simulate_move(
	piece: Dictionary,
	cand_pos: Vector3i,
	cand_dims: Vector3i,
	cand_rot: Vector3,
	pieces: Array,
	allowed_set: Dictionary,
	max_h: int,
	win_opts: Dictionary,
	require_exact_y: bool = false
) -> Dictionary:
	var pid: String = piece["id"]
	if cand_pos == piece["position"] and cand_dims == piece["dims"]:
		if PuzzleRules.is_mirror_block(str(piece.get("shape", ""))):
			if PuzzleRules.get_mirror_beam_dx(cand_rot) == PuzzleRules.get_mirror_beam_dx(piece["rotation"]):
				return {}
		else:
			return {}

	var others := pieces.filter(func(p): return p["id"] != pid)
	var settled_others := PuzzleRules.settle_pieces_with_gravity(others)
	var settled_other_blocks := PuzzleRules.derive_blocks_from_pieces(settled_others)
	var settled_map := {}
	for s in settled_others:
		settled_map[s["id"]] = s

	var drop_y := PuzzleRules.calculate_gravity_drop(cand_pos.x, cand_pos.z, settled_other_blocks, pid, cand_dims)
	if require_exact_y and drop_y != cand_pos.y:
		return {}
	var placed_pos := Vector3i(cand_pos.x, drop_y, cand_pos.z)

	var test_pieces: Array[Dictionary] = []
	for p in pieces:
		if p["id"] == pid:
			var np: Dictionary = p.duplicate(true)
			np["dims"] = cand_dims
			np["rotation"] = cand_rot
			np["position"] = placed_pos
			test_pieces.append(np)
		else:
			test_pieces.append(settled_map.get(p["id"], p))

	if not PuzzleRules.is_valid_piece_position(test_pieces, pid, placed_pos, cand_dims, allowed_set, max_h):
		return {}

	var settled_all := PuzzleRules.settle_pieces_with_gravity(test_pieces)
	# Ensure moving this piece doesn't leave ANY piece in an invalid/overhanging state
	for sp in settled_all:
		if not PuzzleRules.is_valid_piece_position(settled_all, sp["id"], sp["position"], sp["dims"], allowed_set, max_h):
			return {}
		if sp["id"] == pid and require_exact_y and sp["position"] != cand_pos:
			return {}

	var res := PuzzleRules.check_win_condition(settled_all, win_opts.get("window_coordinates", []), allowed_set, win_opts)
	if not res["is_height_valid"]:
		return {}

	var final_pos := placed_pos
	for sp in settled_all:
		if sp["id"] == pid:
			final_pos = sp["position"]
			break

	return {
		"piece": piece,
		"pos": final_pos,
		"dims": cand_dims,
		"rotation": cand_rot,
		"status": res,
		"settled": settled_all,
		"vip_shaded": res["shaded_vip_balconies"].size(),
		"regular_shaded": res["shaded_regular_balconies"].size(),
		"cooled": res["satisfied_shade_seekers"].size(),
		"rescued": res["mirror_rescued_balconies"].size(),
		"angry": int(res["angry_balconies_count"]),
		"is_win": bool(res["is_win"]),
	}


static func _count_target_dependents(piece_id: String, target_poses: Dictionary, misplaced_ids: Dictionary) -> int:
	if not target_poses.has(piece_id):
		return 0
	var pose: Dictionary = target_poses[piece_id]
	var pos: Vector3i = pose["pos"]
	var dims: Vector3i = pose["dims"]
	var top_y := pos.y + dims.y
	var count := 0
	for other_id in misplaced_ids.keys():
		if other_id == piece_id or not target_poses.has(other_id):
			continue
		var op: Dictionary = target_poses[other_id]
		var opos: Vector3i = op["pos"]
		var odims: Vector3i = op["dims"]
		if opos.y < top_y:
			continue
		var overlap_x := opos.x < pos.x + dims.x and opos.x + odims.x > pos.x
		var overlap_z := opos.z < pos.z + dims.z and opos.z + odims.z > pos.z
		if overlap_x and overlap_z:
			count += 1
	return count


static func _collect_pieces_above(piece: Dictionary, pieces: Array) -> Array[Dictionary]:
	var pid: String = piece["id"]
	var ppos: Vector3i = piece["position"]
	var pdims: Vector3i = piece["dims"]
	var ptop := ppos.y + pdims.y
	var out: Array[Dictionary] = []
	for op in pieces:
		if op["id"] == pid or bool(op.get("is_locked", false)):
			continue
		var opos: Vector3i = op["position"]
		var odims: Vector3i = op["dims"]
		if opos.y >= ptop:
			var ox := opos.x < ppos.x + pdims.x and opos.x + odims.x > ppos.x
			var oz := opos.z < ppos.z + pdims.z and opos.z + odims.z > ppos.z
			if ox and oz:
				out.append(op)
	out.sort_custom(func(a, b): return a["position"].y > b["position"].y)
	return out


static func _find_vacate_move(
	piece: Dictionary,
	input: Dictionary,
	avoid_target_cells: Dictionary,
	win_opts: Dictionary,
	baseline_status: Dictionary
) -> Dictionary:
	var pieces: Array = input["pieces"]
	var allowed_cells: Array = input["allowed_floor_cells"]
	var allowed_set: Dictionary = input["allowed_floor_set"]
	var max_h: int = input["max_height"]
	var vdims: Vector3i = piece["dims"]
	var vrot: Vector3 = piece["rotation"]

	# Search staging apron first, then open central floor pads that don't block blueprint targets
	var candidates: Array[Vector2i] = []
	var seen := {}
	for z in range(PuzzleRules.STAGING_Z_MIN, PuzzleRules.STAGING_Z_MAX + 1):
		for x in range(PuzzleRules.GRID_MIN, PuzzleRules.GRID_MAX + 1):
			var k := "%d,%d" % [x, z]
			if not seen.has(k):
				seen[k] = true
				candidates.append(Vector2i(x, z))
	for fc in allowed_cells:
		var k := "%d,%d" % [fc.x, fc.y]
		if not seen.has(k):
			seen[k] = true
			candidates.append(fc)

	var best := {}
	var best_score := -99999999
	for cell in candidates:
		if cell.x + vdims.x - 1 > PuzzleRules.GRID_MAX:
			continue
		if cell.y < PuzzleRules.GRID_Z_MIN or cell.y + vdims.z - 1 > PuzzleRules.ALL_Z_MAX:
			continue
		var sim := _try_simulate_move(
			piece,
			Vector3i(cell.x, 0, cell.y),
			vdims,
			vrot,
			pieces,
			allowed_set,
			max_h,
			win_opts,
			false
		)
		if sim.is_empty():
			continue
		var fpos: Vector3i = sim["pos"]
		var in_staging := fpos.z >= PuzzleRules.STAGING_Z_MIN
		var hits_target := false
		for oc in PuzzleRules.get_occupied_cells(fpos, vdims):
			if avoid_target_cells.has(_cell_key(oc)):
				hits_target = true
				break
		var score := (
			(5000 if in_staging else 0)
			+ (-4000 if hits_target else 0)
			+ (-fpos.y * 120)
			+ (-int(sim["vip_shaded"]) * 2000)
			+ (-int(sim["angry"]) * 600)
			+ (50000 if bool(sim["is_win"]) else 0)
		)
		if best.is_empty() or score > best_score:
			best = sim
			best_score = score
	return best


static func _has_verified_support(
	pose: Dictionary,
	pieces: Array,
	target_poses: Dictionary
) -> bool:
	var pos: Vector3i = pose["pos"]
	if pos.y == 0:
		return true
	var dims: Vector3i = pose["dims"]
	var cell_owner := {}
	for p in pieces:
		for c in PuzzleRules.get_occupied_cells(p["position"], p["dims"]):
			cell_owner[_cell_key(c)] = p
	for dx in range(dims.x):
		for dz in range(dims.z):
			var below := Vector3i(pos.x + dx, pos.y - 1, pos.z + dz)
			var occ: Variant = cell_owner.get(_cell_key(below), null)
			if occ == null:
				continue # Bridge span over gap (already validated by is_valid_piece_position)
			if bool(occ.get("is_locked", false)):
				continue
			if target_poses.has(occ["id"]) and not _is_piece_at_target(occ, target_poses[occ["id"]]):
				return false
	return true


static func _compute_target_hint(input: Dictionary, baseline: Dictionary, win_opts: Dictionary) -> Dictionary:
	var pieces: Array = input["pieces"]
	var allowed_set: Dictionary = input["allowed_floor_set"]
	var max_h: int = input["max_height"]
	var max_ditch: int = input["max_allowed_shaded"]
	var sun_pos: Vector3 = input["sun_position"]

	var movable := pieces.filter(func(p): return not bool(p.get("is_locked", false)))
	if movable.is_empty():
		return {}

	var target_poses := {}
	var has_any_target := false
	var misplaced: Array[Dictionary] = []
	var misplaced_ids := {}
	var avoid_target_cells := {}

	for p in movable:
		var pose := _infer_target_pose(p)
		if not pose.is_empty():
			has_any_target = true
			target_poses[p["id"]] = pose
			if not _is_piece_at_target(p, pose):
				misplaced.append(p)
				misplaced_ids[p["id"]] = true
				for tc in PuzzleRules.get_occupied_cells(pose["pos"], pose["dims"]):
					avoid_target_cells[_cell_key(tc)] = true

	if not has_any_target or misplaced.is_empty():
		return {}

	var base_vip: int = baseline["shaded_vip_balconies"].size()
	var base_reg: int = baseline["shaded_regular_balconies"].size()
	var base_cooled: int = baseline["satisfied_shade_seekers"].size()
	var base_angry: int = int(baseline["angry_balconies_count"])

	# Step 1: Collect every misplaced piece whose exact blueprint target pose is valid right now
	# AND rests exclusively on floor, locked cores, or correctly placed target pieces.
	var ready: Array[Dictionary] = []
	for p in misplaced:
		var pose: Dictionary = target_poses[p["id"]]
		if not _has_verified_support(pose, pieces, target_poses):
			continue
		var sim := _try_simulate_move(p, pose["pos"], pose["dims"], pose["rot"], pieces, allowed_set, max_h, win_opts, true)
		if sim.is_empty():
			continue
		var shp := str(p.get("shape", ""))
		var rot_changed := not _rot_close(p["rotation"], pose["rot"])
		if PuzzleRules.is_mirror_block(shp):
			rot_changed = PuzzleRules.get_mirror_beam_dx(p["rotation"]) != PuzzleRules.get_mirror_beam_dx(pose["rot"])
		var deps := _count_target_dependents(p["id"], target_poses, misplaced_ids)
		var is_winning := bool(sim["is_win"])
		var vip_gain := base_vip - int(sim["vip_shaded"])
		var cooled_gain := int(sim["cooled"]) - base_cooled
		var reg_gain := base_reg - int(sim["regular_shaded"])
		var angry_gain := base_angry - int(sim["angry"])
		var in_central := PuzzleRules.is_piece_in_central_zone(p, allowed_set)
		var vol: int = pose["dims"].x * pose["dims"].y * pose["dims"].z

		# Rank by puzzle importance:
		# 1. Immediate win
		# 2. Mirror rescue / VIP rescue / Shade-Seeker cooling
		# 3. Structural tools (Bridge Plate, Blank Block, Mirror Block)
		# 4. Ground-up load-bearing supports for higher misplaced pieces
		var role_rank := 0
		var action_type := "blueprint-target"
		var label := _piece_label(p)
		var rot_note := " (rotated)" if rot_changed else ""
		var reason := ""

		if is_winning:
			role_rank = 1000000
			action_type = "win-move"
			if PuzzleRules.is_mirror_block(shp):
				reason = "Aim Mirror Block to solve"
			else:
				reason = "Place %s to solve%s" % [label, rot_note]
		elif PuzzleRules.is_mirror_block(shp) and (vip_gain > 0 or angry_gain > 0 or reg_gain > 0):
			role_rank = 850000 + angry_gain * 5000 + vip_gain * 10000
			action_type = "mirror-rescue"
			reason = "Aim Mirror Block to rescue balcony"
		elif vip_gain > 0:
			role_rank = 800000 + vip_gain * 10000
			action_type = "fix-vip"
			reason = "Move %s to uncover Gold VIP%s" % [label, rot_note]
		elif cooled_gain > 0 and int(sim["vip_shaded"]) == 0:
			role_rank = 750000 + cooled_gain * 8000
			action_type = "cool-shade-seeker"
			reason = "Place %s to cool Shade-Seeker%s" % [label, rot_note]
		elif PuzzleRules.is_bridge_plate(shp):
			role_rank = 650000 - pose["pos"].y * 2000 + deps * 1500
			action_type = "bridge-span"
			if pose["pos"].y >= 1:
				reason = "Place Skybridge to join towers%s" % rot_note
			else:
				reason = "Place Bridge Plate to span gap%s" % rot_note
		elif shp == "pipe-frame":
			role_rank = 600000 - pose["pos"].y * 2000 + deps * 1200 + angry_gain * 1000
			action_type = "light-tunnel"
			reason = "Place Blank Block for sun tunnel"
		elif PuzzleRules.is_mirror_block(shp):
			role_rank = 560000 - pose["pos"].y * 2000
			action_type = "mirror-aim"
			reason = "Aim Mirror Block along beam"
		elif reg_gain > 0 and int(sim["vip_shaded"]) <= base_vip:
			role_rank = 500000 + reg_gain * 4000 - pose["pos"].y * 500
			action_type = "clear-ditch"
			reason = "Move %s to clear balcony shade%s" % [label, rot_note]
		else:
			role_rank = 400000 - pose["pos"].y * 5000 + deps * 2000 + angry_gain * 800 + vol * 20
			action_type = "blueprint-target"
			if in_central:
				reason = "Move %s to blueprint spot%s" % [label, rot_note]
			elif pose["pos"].y == 0 and deps > 0:
				reason = "Place %s as tower foundation%s" % [label, rot_note]
			else:
				reason = "Place %s on blueprint spot%s" % [label, rot_note]

		# Prefer clearing misplaced pieces out of bad central spots before fresh staging cubes
		if in_central and not is_winning and action_type == "blueprint-target":
			role_rank += 8000

		sim["priority"] = role_rank
		sim["action_type"] = action_type
		sim["reason"] = reason
		ready.append(sim)

	if not ready.is_empty():
		ready.sort_custom(func(a, b): return int(a["priority"]) > int(b["priority"]))
		var best: Dictionary = ready[0]
		return _build_hint_dict(best["piece"], best["pos"], best["dims"], best["rotation"], best["action_type"], best["reason"])

	# Step 2: No exact target is open yet — clear the highest-priority blocker!
	# First check misplaced pieces actively shading yelling/VIP balconies.
	var offending: Array = baseline["shaded_vip_balconies"] if base_vip > 0 else (baseline["shaded_regular_balconies"] if base_reg > max_ditch else [])
	if not offending.is_empty():
		var offenders: Array[Dictionary] = []
		for p in misplaced:
			if p["position"].z >= PuzzleRules.STAGING_Z_MIN or not PuzzleRules.does_shape_block_sun(str(p.get("shape", ""))):
				continue
			var pblocks := PuzzleRules.derive_blocks_from_pieces([p])
			for bwc in offending:
				if PuzzleRules.is_balcony_shaded_by_blocks(bwc.x, bwc.y, pblocks, sun_pos):
					offenders.append(p)
					break
		offenders.sort_custom(func(a, b): return a["position"].y > b["position"].y)
		for off in offenders:
			var vac := _find_vacate_move(off, input, avoid_target_cells, win_opts, baseline)
			if not vac.is_empty():
				var lbl := _piece_label(off)
				return _build_hint_dict(
					off, vac["pos"], vac["dims"], vac["rotation"],
					"clear-blocker",
					"Clear %s off sunlit path" % lbl
				)

	# Next, inspect lowest-Y misplaced pieces and clear whatever movable block occupies their target cell
	# or sits directly on top of a misplaced piece in the wrong location.
	var sorted_misplaced := misplaced.duplicate()
	sorted_misplaced.sort_custom(func(a, b):
		var pa: Vector3i = target_poses[a["id"]]["pos"]
		var pb: Vector3i = target_poses[b["id"]]["pos"]
		return pa.y < pb.y
	)

	var cell_owner := {}
	for p in pieces:
		for c in PuzzleRules.get_occupied_cells(p["position"], p["dims"]):
			cell_owner[_cell_key(c)] = p

	for need in sorted_misplaced:
		var pose: Dictionary = target_poses[need["id"]]
		var blockers: Array[Dictionary] = []
		var bseen := {}
		for tc in PuzzleRules.get_occupied_cells(pose["pos"], pose["dims"]):
			var occ: Variant = cell_owner.get(_cell_key(tc), null)
			if occ != null and occ["id"] != need["id"] and not bool(occ.get("is_locked", false)) and not bseen.has(occ["id"]):
				bseen[occ["id"]] = true
				blockers.append(occ)
				for occ_top in _collect_pieces_above(occ, pieces):
					if not bseen.has(occ_top["id"]):
						bseen[occ_top["id"]] = true
						blockers.append(occ_top)
		# Also peel any movable pieces stacked above `need` itself if it's stuck in the central zone
		if need["position"].z <= PuzzleRules.GRID_Z_MAX:
			for top in _collect_pieces_above(need, pieces):
				if not bseen.has(top["id"]):
					bseen[top["id"]] = true
					blockers.append(top)
		# Sort blockers top-down so removing one never collapses a block above it
		blockers.sort_custom(func(a, b): return a["position"].y > b["position"].y)
		for blk in blockers:
			# Try moving blocker to its own target first (only if its foundation is already verified!)
			if target_poses.has(blk["id"]) and misplaced_ids.has(blk["id"]):
				var bpose: Dictionary = target_poses[blk["id"]]
				if _has_verified_support(bpose, pieces, target_poses):
					var bsim := _try_simulate_move(blk, bpose["pos"], bpose["dims"], bpose["rot"], pieces, allowed_set, max_h, win_opts, true)
					if not bsim.is_empty():
						return _build_hint_dict(
							blk, bsim["pos"], bsim["dims"], bsim["rotation"],
							"unblock-target",
							"Move %s to blueprint spot" % _piece_label(blk)
						)
			var vac := _find_vacate_move(blk, input, avoid_target_cells, win_opts, baseline)
			if not vac.is_empty():
				return _build_hint_dict(
					blk, vac["pos"], vac["dims"], vac["rotation"],
					"clear-blocker",
					"Clear %s off blueprint spot" % _piece_label(blk)
				)

	# Step 3: Last-resort target unjam — peel the highest misplaced block in the central zone out to staging
	var central_misplaced := misplaced.filter(func(p): return p["position"].z <= PuzzleRules.GRID_Z_MAX)
	central_misplaced.sort_custom(func(a, b): return a["position"].y > b["position"].y)
	for mp in central_misplaced:
		var vac := _find_vacate_move(mp, input, avoid_target_cells, win_opts, baseline)
		if not vac.is_empty():
			return _build_hint_dict(
				mp, vac["pos"], vac["dims"], vac["rotation"],
				"clear-blocker",
				"Set %s aside to unblock layout" % _piece_label(mp)
			)

	return {}


static func _eval_piece(
	piece: Dictionary,
	input: Dictionary,
	require_shade_gain: bool,
	baseline_cooled: int
) -> Dictionary:
	var pieces: Array = input["pieces"]
	var allowed_cells: Array = input["allowed_floor_cells"]
	var allowed_set: Dictionary = input["allowed_floor_set"]
	var max_h: int = input["max_height"]
	var max_ditch: int = input["max_allowed_shaded"]
	var win_opts := _win_opts_from_input(input)
	win_opts["window_coordinates"] = input["window_coordinates"]

	var pid: String = piece["id"]
	var ppos: Vector3i = piece["position"]
	var others := pieces.filter(func(p): return p["id"] != pid)
	var settled_others := PuzzleRules.settle_pieces_with_gravity(others)
	var settled_other_blocks := PuzzleRules.derive_blocks_from_pieces(settled_others)

	var candidate_cells: Array[Vector2i] = []
	var cand_seen := {}
	for fc in allowed_cells:
		candidate_cells.append(fc)
		cand_seen["%d,%d" % [fc.x, fc.y]] = true
	for sb in settled_other_blocks:
		if PuzzleRules.is_bridge_plate(str(sb.get("shape", ""))):
			var bz: int = sb["z"]
			if bz >= PuzzleRules.GRID_Z_MIN and bz <= PuzzleRules.GRID_Z_MAX:
				var bk := "%d,%d" % [sb["x"], bz]
				if not cand_seen.has(bk):
					cand_seen[bk] = true
					candidate_cells.append(Vector2i(sb["x"], bz))
	for z in range(PuzzleRules.STAGING_Z_MIN, PuzzleRules.STAGING_Z_MAX + 1):
		for x in range(PuzzleRules.GRID_MIN, PuzzleRules.GRID_MAX + 1):
			var sk := "%d,%d" % [x, z]
			if not cand_seen.has(sk):
				cand_seen[sk] = true
				candidate_cells.append(Vector2i(x, z))

	var best: Dictionary = {}
	for variant in _get_unique_orientations(piece):
		var vdims: Vector3i = variant["dims"]
		var tested := {}
		for fc in candidate_cells:
			for ox in range(vdims.x):
				for oz in range(vdims.z):
					var cx: int = fc.x - ox
					var cz: int = fc.y - oz
					var ak := "%d,%d" % [cx, cz]
					if tested.has(ak):
						continue
					tested[ak] = true
					if cz < PuzzleRules.GRID_Z_MIN or cz + vdims.z - 1 > PuzzleRules.ALL_Z_MAX:
						continue
					if cx < PuzzleRules.GRID_MIN or cx + vdims.x - 1 > PuzzleRules.GRID_MAX:
						continue
					var drop_y := PuzzleRules.calculate_gravity_drop(cx, cz, settled_other_blocks, pid, vdims)
					if cz <= PuzzleRules.GRID_Z_MAX and drop_y + vdims.y > max_h:
						continue
					var cand_pos := Vector3i(cx, drop_y, cz)
					if cand_pos == ppos and int(variant["steps"]) == 0:
						continue

					var sim := _try_simulate_move(piece, cand_pos, vdims, variant["rotation"], pieces, allowed_set, max_h, win_opts, false)
					if sim.is_empty():
						continue
					var cooled: int = sim["cooled"]
					if require_shade_gain and cooled <= baseline_cooled:
						continue

					var vip_sh: int = sim["vip_shaded"]
					var reg_sh: int = sim["regular_shaded"]
					var rescued: int = sim["rescued"]
					var over_ditch := maxi(0, reg_sh - max_ditch)
					var in_central := cz <= PuzzleRules.GRID_Z_MAX
					var score := (
						-vip_sh * 10000
						- over_ditch * 3000
						- reg_sh * 40
						+ cooled * 600
						+ rescued * 1800
						+ (180 if in_central else 0)
						- (drop_y + vdims.y) * 18
						- int(variant["steps"]) * 12
						+ (50000 if bool(sim["is_win"]) else 0)
					)
					if best.is_empty() or score > int(best["score"]):
						best = {
							"piece": piece,
							"pos": sim["pos"],
							"dims": vdims,
							"rotation": variant["rotation"],
							"vip_shaded": vip_sh,
							"regular_shaded": reg_sh,
							"cooled": cooled,
							"rescued": rescued,
							"steps": int(variant["steps"]),
							"score": score,
						}
	return best


static func compute_blueprint_hint(input: Dictionary) -> Dictionary:
	var pieces: Array = input["pieces"]
	var windows: Array = input["window_coordinates"]
	var allowed_set: Dictionary = input["allowed_floor_set"]
	var max_ditch: int = input["max_allowed_shaded"]
	var sun_pos: Vector3 = input["sun_position"]

	var win_opts := _win_opts_from_input(input)
	win_opts["window_coordinates"] = windows

	var status := PuzzleRules.check_win_condition(pieces, windows, allowed_set, win_opts)
	if status["is_win"]:
		return {}

	var movable := pieces.filter(func(p): return not bool(p.get("is_locked", false)))
	if movable.is_empty():
		return {}

	# Primary solver: exact Blueprint solution guidance (handles blockers, mirrors, bridges, blank blocks, bottom-up order)
	var target_hint := _compute_target_hint(input, status, win_opts)
	if not target_hint.is_empty():
		return target_hint

	# Secondary uncapped heuristic fallback (for custom/daily puzzles lacking target poses or unexpected states)
	var has_vip_err: bool = status["shaded_vip_balconies"].size() > 0
	var has_ditch_err: bool = status["shaded_regular_balconies"].size() > max_ditch
	var baseline_cooled: int = status["satisfied_shade_seekers"].size()

	if has_vip_err or has_ditch_err:
		var offending: Array = status["shaded_vip_balconies"] if has_vip_err else status["shaded_regular_balconies"]
		var best_fix := {}
		for p in movable:
			var is_mir := PuzzleRules.is_mirror_block(str(p.get("shape", "")))
			if is_mir:
				var mcand := _eval_piece(p, input, false, baseline_cooled)
				if not mcand.is_empty() and (best_fix.is_empty() or int(mcand["score"]) > int(best_fix["score"])):
					best_fix = mcand
				continue
			if p["position"].z >= PuzzleRules.STAGING_Z_MIN or not PuzzleRules.does_shape_block_sun(str(p.get("shape", ""))):
				continue
			var pblocks := PuzzleRules.derive_blocks_from_pieces([p])
			var hits := false
			for bwc in offending:
				if PuzzleRules.is_balcony_shaded_by_blocks(bwc.x, bwc.y, pblocks, sun_pos):
					hits = true
					break
			if not hits:
				continue
			var cand := _eval_piece(p, input, false, baseline_cooled)
			if not cand.is_empty() and (best_fix.is_empty() or int(cand["score"]) > int(best_fix["score"])):
				best_fix = cand
		if not best_fix.is_empty():
			var fp: Dictionary = best_fix["piece"]
			var is_m := PuzzleRules.is_mirror_block(str(fp.get("shape", "")))
			var rot_note := " (rotated)" if int(best_fix["steps"]) > 0 else ""
			var reason := "Aim Mirror Block to rescue balcony" if is_m else (
				"Move %s to uncover Gold VIP%s" % [_piece_label(fp), rot_note] if has_vip_err
				else "Shift %s to clear shade%s" % [_piece_label(fp), rot_note]
			)
			return _build_hint_dict(
				fp, best_fix["pos"], best_fix["dims"], best_fix["rotation"],
				"mirror-rescue" if is_m else ("fix-vip" if has_vip_err else "clear-ditch"),
				reason
			)

	var unplaced := movable.filter(func(p): return not PuzzleRules.is_piece_in_central_zone(p, allowed_set))
	if status["unsatisfied_shade_seekers"].size() > 0:
		var shade_cands: Array = []
		for p in unplaced:
			if PuzzleRules.does_shape_block_sun(str(p.get("shape", ""))):
				shade_cands.append(p)
		for p in movable:
			if p["position"].z <= PuzzleRules.GRID_Z_MAX and PuzzleRules.does_shape_block_sun(str(p.get("shape", ""))):
				shade_cands.append(p)
		var best_cool := {}
		for p in shade_cands:
			var cand := _eval_piece(p, input, true, baseline_cooled)
			if not cand.is_empty() and int(cand["vip_shaded"]) == 0 and int(cand["regular_shaded"]) <= max_ditch:
				if best_cool.is_empty() or int(cand["score"]) > int(best_cool["score"]):
					best_cool = cand
		if not best_cool.is_empty():
			var cp: Dictionary = best_cool["piece"]
			var rot_note := " (rotated)" if int(best_cool["steps"]) > 0 else ""
			return _build_hint_dict(
				cp, best_cool["pos"], best_cool["dims"], best_cool["rotation"],
				"cool-shade-seeker",
				"Place %s to cool Shade-Seeker%s" % [_piece_label(cp), rot_note]
			)

	# Evaluate all movable pieces cleanly (uncapped)
	var pool := unplaced if not unplaced.is_empty() else movable
	pool.sort_custom(func(a, b):
		var va: int = a["dims"].x * a["dims"].y * a["dims"].z
		var vb: int = b["dims"].x * b["dims"].y * b["dims"].z
		return va > vb
	)
	var best_place := {}
	for p in pool:
		var cand := _eval_piece(p, input, false, baseline_cooled)
		if not cand.is_empty() and (best_place.is_empty() or int(cand["score"]) > int(best_place["score"])):
			best_place = cand
	if not best_place.is_empty():
		var bp: Dictionary = best_place["piece"]
		var rot_note := " (rotated)" if int(best_place["steps"]) > 0 else ""
		var lbl := _piece_label(bp)
		return _build_hint_dict(
			bp, best_place["pos"], best_place["dims"], best_place["rotation"],
			"place-safe",
			"Move %s to best spot%s" % [lbl, rot_note]
		)

	return {}

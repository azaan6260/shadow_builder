class_name HintSolver
extends RefCounted

## Real-time 3D Architectural Blueprint Hint Solver (Godot 4 port of src/utils/hintSolver.ts).
## Priority 1: Relocate piece shading a Gold VIP or exceeding Ditch permit.
## Priority 2: Place solid block to cool an overheating Cool-Blue Shade-Seeker.
## Priority 3: Place largest unplaced piece cleanly (flagging hollow blank blocks).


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


static func _eval_piece(
	piece: Dictionary,
	input: Dictionary,
	require_shade_gain: bool,
	baseline_cooled: int
) -> Dictionary:
	var pieces: Array = input["pieces"]
	var allowed_cells: Array = input["allowed_floor_cells"]
	var allowed_set: Dictionary = input["allowed_floor_set"]
	var windows: Array = input["window_coordinates"]
	var max_h: int = input["max_height"]
	var max_ditch: int = input["max_allowed_shaded"]
	var sun_pos: Vector3 = input["sun_position"]
	var pid: String = piece["id"]
	var ppos: Vector3i = piece["position"]

	var others := pieces.filter(func(p): return p["id"] != pid)
	var settled_others := PuzzleRules.settle_pieces_with_gravity(others)
	var settled_other_blocks := PuzzleRules.derive_blocks_from_pieces(settled_others)
	var settled_map := {}
	for s in settled_others:
		settled_map[s["id"]] = s

	var win_opts := {
		"max_height": max_h,
		"max_allowed_shaded": max_ditch,
		"vip_balconies": input["vip_balconies"],
		"shade_seeker_balconies": input["shade_seeker_balconies"],
		"sun_position": sun_pos,
	}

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
					if cz < PuzzleRules.GRID_Z_MIN or cz + vdims.z - 1 > PuzzleRules.GRID_Z_MAX:
						continue
					var drop_y := PuzzleRules.calculate_gravity_drop(cx, cz, settled_other_blocks, pid, vdims)
					if drop_y + vdims.y > max_h:
						continue
					var cand_pos := Vector3i(cx, drop_y, cz)
					if cand_pos == ppos and int(variant["steps"]) == 0:
						continue

					var test_pieces: Array[Dictionary] = []
					for p in pieces:
						if p["id"] == pid:
							var np: Dictionary = p.duplicate(true)
							np["dims"] = vdims
							np["rotation"] = variant["rotation"]
							np["position"] = cand_pos
							test_pieces.append(np)
						else:
							test_pieces.append(settled_map.get(p["id"], p))

					if not PuzzleRules.is_valid_piece_position(test_pieces, pid, cand_pos, vdims, allowed_set, max_h):
						continue
					var settled_all := PuzzleRules.settle_pieces_with_gravity(test_pieces)
					var res := PuzzleRules.check_win_condition(settled_all, windows, allowed_set, win_opts)
					if not res["is_height_valid"]:
						continue

					var cooled: int = res["satisfied_shade_seekers"].size()
					if require_shade_gain and cooled <= baseline_cooled:
						continue

					var vip_sh: int = res["shaded_vip_balconies"].size()
					var reg_sh: int = res["shaded_regular_balconies"].size()
					var rescued: int = res["mirror_rescued_balconies"].size()
					var over_ditch := maxi(0, reg_sh - max_ditch)
					var score := (
						-vip_sh * 10000
						- over_ditch * 3000
						- reg_sh * 40
						+ cooled * 600
						+ rescued * 1800
						- (drop_y + vdims.y) * 18
						- int(variant["steps"]) * 12
						+ (50000 if res["is_win"] else 0)
					)
					if best.is_empty() or score > int(best["score"]):
						best = {
							"piece": piece,
							"pos": cand_pos,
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

	var status := PuzzleRules.check_win_condition(pieces, windows, allowed_set, {
		"max_height": input["max_height"],
		"max_allowed_shaded": max_ditch,
		"vip_balconies": input["vip_balconies"],
		"shade_seeker_balconies": input["shade_seeker_balconies"],
		"sun_position": sun_pos,
	})
	if status["is_win"]:
		return {}

	var movable := pieces.filter(func(p): return not bool(p.get("is_locked", false)))
	if movable.is_empty():
		return {}

	var short_name := func(n: String) -> String:
		return n.split(" (")[0]

	var has_vip_err: bool = status["shaded_vip_balconies"].size() > 0
	var has_ditch_err: bool = status["shaded_regular_balconies"].size() > max_ditch
	var baseline_cooled: int = status["satisfied_shade_seekers"].size()

	# Priority 1: Fix VIP or excess regular balcony shading (either shift offender OR aim a Mirror Block!)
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
			if p["position"].z >= PuzzleRules.STAGING_Z_MIN or not PuzzleRules.does_shape_block_sun(p["shape"]):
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
			if int(best_fix["vip_shaded"]) < status["shaded_vip_balconies"].size() or int(best_fix["regular_shaded"]) < status["shaded_regular_balconies"].size():
				var fp: Dictionary = best_fix["piece"]
				var is_m := PuzzleRules.is_mirror_block(str(fp.get("shape", "")))
				var rot_note := " (rotated)" if int(best_fix["steps"]) > 0 else ""
				var reason := ("Aim Mirror Block to rescue balcony%s" if is_m else ("Relocate %s to uncover Gold VIP%s" if has_vip_err else "Shift %s within balcony permit%s"))
				if is_m:
					reason = reason % [rot_note]
				else:
					reason = reason % [short_name.call(fp["name"]), rot_note]
				return {
					"piece_id": fp["id"],
					"piece_name": "Mirror Block" if is_m else short_name.call(fp["name"]),
					"target_pos": best_fix["pos"],
					"target_dims": best_fix["dims"],
					"target_rotation": best_fix["rotation"],
					"action_type": "mirror-rescue" if is_m else ("fix-vip" if has_vip_err else "clear-ditch"),
					"is_blank_block": false,
					"reason": reason,
				}

	var unplaced := movable.filter(func(p): return not PuzzleRules.is_piece_in_central_zone(p, allowed_set))

	# Priority 2: Cool overheating Shade-Seeker balcony
	if status["unsatisfied_shade_seekers"].size() > 0:
		var shade_cands: Array = []
		for p in unplaced:
			if PuzzleRules.does_shape_block_sun(p["shape"]):
				shade_cands.append(p)
		for p in movable:
			if p["position"].z <= PuzzleRules.GRID_Z_MAX and PuzzleRules.does_shape_block_sun(p["shape"]):
				shade_cands.append(p)
		var best_cool := {}
		for i in range(mini(8, shade_cands.size())):
			var cand := _eval_piece(shade_cands[i], input, true, baseline_cooled)
			if not cand.is_empty() and int(cand["vip_shaded"]) == 0 and int(cand["regular_shaded"]) <= max_ditch:
				if best_cool.is_empty() or int(cand["score"]) > int(best_cool["score"]):
					best_cool = cand
		if not best_cool.is_empty():
			var cp: Dictionary = best_cool["piece"]
			var rot_note := " & rotate" if int(best_cool["steps"]) > 0 else ""
			return {
				"piece_id": cp["id"],
				"piece_name": short_name.call(cp["name"]),
				"target_pos": best_cool["pos"],
				"target_dims": best_cool["dims"],
				"target_rotation": best_cool["rotation"],
				"action_type": "cool-shade-seeker",
				"is_blank_block": false,
				"reason": "Place %s%s to cool Shade-Seeker" % [short_name.call(cp["name"]), rot_note],
			}

	# Priority 3: Place largest unplaced piece cleanly
	unplaced.sort_custom(func(a, b):
		var va: int = a["dims"].x * a["dims"].y * a["dims"].z
		var vb: int = b["dims"].x * b["dims"].y * b["dims"].z
		return va > vb
	)
	var best_place := {}
	for i in range(mini(6, unplaced.size())):
		var cand := _eval_piece(unplaced[i], input, false, baseline_cooled)
		if not cand.is_empty() and (best_place.is_empty() or int(cand["score"]) > int(best_place["score"])):
			best_place = cand
			if int(cand["vip_shaded"]) == 0 and int(cand["regular_shaded"]) <= max_ditch:
				break
	if not best_place.is_empty():
		var bp: Dictionary = best_place["piece"]
		var shp := str(bp["shape"])
		var is_blank := shp == "pipe-frame"
		var is_bridge := PuzzleRules.is_bridge_plate(shp)
		var is_mirror := PuzzleRules.is_mirror_block(shp)
		var rot_note := " (rotated)" if int(best_place["steps"]) > 0 else ""
		var tp: Vector3i = best_place["pos"]
		var label: String = "Blank Block" if is_blank else "Bridge Plate" if is_bridge else "Mirror Block" if is_mirror else str(short_name.call(bp["name"]))
		return {
			"piece_id": bp["id"],
			"piece_name": label,
			"target_pos": tp,
			"target_dims": best_place["dims"],
			"target_rotation": best_place["rotation"],
			"action_type": "place-safe",
			"is_blank_block": is_blank,
			"reason": "%s → [%d,%d,%d]%s" % [label, tp.x, tp.y, tp.z, rot_note],
		}

	return {}

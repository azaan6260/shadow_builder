extends SceneTree

## Headless Godot 4 verification test suite for PrismGrid 3D.
## Run with: godot4 --headless --path godot --script res://tests/test_puzzle_rules.gd

var _failures := 0
var _checks := 0


func _assert_true(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: ", msg)


func _init() -> void:
	var repo_script = load("res://scripts/core/LevelRepository.gd")
	var repo = repo_script.new()
	repo.ensure_loaded()

	_assert_true(repo.levels.size() == 40, "Expected 40 verbatim levels, got %d" % repo.levels.size())
	_assert_true(repo.sun_presets.has("morning") and repo.sun_presets.has("noon") and repo.sun_presets.has("afternoon"), "Sun presets present")
	_assert_true(repo.achievements.size() >= 11, "Expected >=11 achievements including light-tunnel-master")

	# 1. Rotation exactness (4 rotations around any axis returns original dims)
	var d := Vector3i(2, 1, 1)
	var r := Vector3.ZERO
	for _i in range(4):
		var res := PuzzleRules.rotate_piece_by_axis(d, r, "y")
		d = res["dims"]
		r = res["rotation"]
	_assert_true(d == Vector3i(2, 1, 1), "4x Y-rotation restores original dims")

	# 2. Blank block transparency & Light Tunnel detection
	_assert_true(not PuzzleRules.does_shape_block_sun("pipe-frame"), "pipe-frame must not block sun")
	_assert_true(PuzzleRules.does_shape_block_sun("cube"), "cube must block sun")
	var probe_pipe := [{
		"id": "p", "shape": "pipe-frame", "position": Vector3i(2, 0, -2), "dims": Vector3i(1, 1, 1)
	}]
	var pblocks := PuzzleRules.derive_blocks_from_pieces(probe_pipe)
	_assert_true(not PuzzleRules.is_balcony_shaded_by_blocks(2, 0, pblocks, PuzzleRules.DEFAULT_LIGHT_POSITION), "pipe-frame must not shade balcony")
	var hits := PuzzleRules.find_pipe_frames_on_balcony_ray(2, 0, pblocks, PuzzleRules.DEFAULT_LIGHT_POSITION)
	_assert_true(hits.size() == 1 and hits[0] == "2,0,-2", "Light tunnel detects pipe-frame [2,0,-2] on balcony (2,0) ray")

	# 3. Gravity drop stacking
	var stack_blocks := PuzzleRules.derive_blocks_from_pieces([
		{"id": "a", "shape": "cube", "position": Vector3i(0, 0, 0), "dims": Vector3i(1, 2, 1)}
	])
	_assert_true(PuzzleRules.calculate_gravity_drop(0, 0, stack_blocks, "", Vector3i(1, 1, 1)) == 2, "Gravity stacks on top of 2-tall pillar")

	# 3b. Strict no-ghost Bridge Plate rules: naked block rejected on garden, Bridge Plate anchors & supports block over gap!
	var gap_allowed := {"0,0": true}
	var solo_garden := [{"id": "s1", "shape": "cube", "position": Vector3i(1, 0, 0), "dims": Vector3i(1, 1, 1)}]
	_assert_true(not PuzzleRules.is_valid_piece_position(solo_garden, "s1", Vector3i(1, 0, 0), Vector3i(1, 1, 1), gap_allowed, 5), "Solid block rejected directly on garden cell")
	var bridge_and_top := [
		{"id": "br1", "shape": "bridge-plate", "position": Vector3i(0, 0, 0), "dims": Vector3i(2, 1, 1)},
		{"id": "top1", "shape": "cube", "position": Vector3i(1, 1, 0), "dims": Vector3i(1, 1, 1)},
	]
	_assert_true(PuzzleRules.is_valid_piece_position(bridge_and_top, "br1", Vector3i(0, 0, 0), Vector3i(2, 1, 1), gap_allowed, 5), "Bridge Plate anchors on pad (0,0) and spans garden (1,0)")
	_assert_true(PuzzleRules.is_valid_piece_position(bridge_and_top, "top1", Vector3i(1, 1, 0), Vector3i(1, 1, 1), gap_allowed, 5), "Solid block stands legally atop Bridge Plate over garden gap")
	_assert_true(PuzzleRules.does_shape_block_sun("bridge-plate"), "bridge-plate casts a thin realistic shadow")
	_assert_true(not PuzzleRules.is_balcony_shaded_by_blocks(0, 1, [{"id": "brt", "shape": "bridge-plate", "x": 0, "y": 0, "z": -2, "visible": true}], PuzzleRules.DEFAULT_LIGHT_POSITION), "ground-level thin Bridge Plate must not shade high balcony (0,1)")

	# 3b2. Flush thin Bridge Plate visual seating & Y-only orientation constraint
	var vis_centers := PuzzleRules.compute_all_piece_visual_centers(bridge_and_top)
	var br_center: Vector3 = vis_centers["br1"]
	var top_center: Vector3 = vis_centers["top1"]
	var expected_br_top := PuzzleRules.FLOOR_WORLD_Y + PuzzleRules.BRIDGE_PLATE_THICKNESS * PuzzleRules.BLOCK_SPACING
	var actual_top_bottom := top_center.y - 0.5 * PuzzleRules.BLOCK_SPACING
	_assert_true(absf((br_center.y + 0.5 * PuzzleRules.BRIDGE_PLATE_THICKNESS * PuzzleRules.BLOCK_SPACING) - expected_br_top) < 0.001, "Bridge Plate top sits at thin BRIDGE_PLATE_THICKNESS height")
	_assert_true(absf(actual_top_bottom - expected_br_top) < 0.001, "Cube on Bridge Plate sits flush with zero air gap")
	var br_orients := HintSolver._get_unique_orientations({"shape": "bridge-plate", "dims": Vector3i(2, 1, 1), "rotation": Vector3.ZERO})
	var br_flat_ok := br_orients.size() == 2
	for bo in br_orients:
		var bod: Vector3i = bo["dims"]
		if bod.y != 1:
			br_flat_ok = false
	_assert_true(br_flat_ok, "HintSolver restricts Bridge Plate strictly to flat Y-axis rotations")

	# 3b3. Elevated two-tower 3x1x1 Skybridge rules: both ends required, multi-level stacking above air gap allowed!
	var two_twr_allowed := {"-1,0": true, "1,0": true}
	var sky_ok := [
		{"id": "tw_l", "shape": "cube", "position": Vector3i(-1, 0, 0), "dims": Vector3i(1, 1, 1)},
		{"id": "tw_r", "shape": "cube", "position": Vector3i(1, 0, 0), "dims": Vector3i(1, 1, 1)},
		{"id": "sky", "shape": "bridge-plate", "position": Vector3i(-1, 1, 0), "dims": Vector3i(3, 1, 1)},
		{"id": "top_a", "shape": "cube", "position": Vector3i(0, 2, 0), "dims": Vector3i(1, 1, 1)},
		{"id": "top_b", "shape": "cube", "position": Vector3i(0, 3, 0), "dims": Vector3i(1, 1, 1)},
	]
	_assert_true(PuzzleRules.is_valid_piece_position(sky_ok, "sky", Vector3i(-1, 1, 0), Vector3i(3, 1, 1), two_twr_allowed, 5), "3x1x1 Skybridge resting on two towers is valid")
	_assert_true(PuzzleRules.is_valid_piece_position(sky_ok, "top_a", Vector3i(0, 2, 0), Vector3i(1, 1, 1), two_twr_allowed, 5), "Block rests on elevated skybridge over air gap")
	_assert_true(PuzzleRules.is_valid_piece_position(sky_ok, "top_b", Vector3i(0, 3, 0), Vector3i(1, 1, 1), two_twr_allowed, 5), "Second block stacks cleanly above skybridge air gap")
	var sky_cantilever := [
		{"id": "tw_l", "shape": "cube", "position": Vector3i(-1, 0, 0), "dims": Vector3i(1, 1, 1)},
		{"id": "sky", "shape": "bridge-plate", "position": Vector3i(-1, 1, 0), "dims": Vector3i(3, 1, 1)},
	]
	_assert_true(not PuzzleRules.is_valid_piece_position(sky_cantilever, "sky", Vector3i(-1, 1, 0), Vector3i(3, 1, 1), two_twr_allowed, 5), "Cantilevered skybridge with only one tower end must be rejected")

	# 3c. Mirror Block directional rescue (Godot forward -Z rotated by rot.y gives X = -sin(rot.y))
	_assert_true(not PuzzleRules.does_shape_block_sun("mirror-block"), "mirror-block must not block sun")
	_assert_true(PuzzleRules.get_mirror_beam_dx(Vector3(0.0, 0.0, 0.0)) == 0, "Mirror at rot.y=0 aims straight north (dx=0)")
	_assert_true(PuzzleRules.get_mirror_beam_dx(Vector3(0.0, PI * 0.5, 0.0)) == -1, "Mirror at rot.y=+PI/2 aims west (dx=-1)")
	_assert_true(PuzzleRules.get_mirror_beam_dx(Vector3(0.0, -PI * 0.5, 0.0)) == 1, "Mirror at rot.y=-PI/2 aims east (dx=+1)")
	var mir_win_pieces := [
		{"id": "blk", "shape": "cube", "position": Vector3i(0, 0, -2), "dims": Vector3i(1, 1, 1), "rotation": Vector3.ZERO},
	]
	var m_allowed := {"0,-2": true, "1,0": true}
	var m_shaded := PuzzleRules.check_win_condition(mir_win_pieces, [Vector2i(0, 0)], m_allowed, {"max_height": 4})
	_assert_true(m_shaded["shaded_regular_balconies"].size() == 1, "Cube at (0,0,-2) shades balcony (0,0)")
	mir_win_pieces.append({"id": "mir", "shape": "mirror-block", "position": Vector3i(1, 0, 0), "dims": Vector3i(1, 1, 1), "rotation": Vector3(0.0, PI * 0.5, 0.0)})
	var m_rescued := PuzzleRules.check_win_condition(mir_win_pieces, [Vector2i(0, 0)], m_allowed, {"max_height": 4})
	_assert_true(m_rescued["mirror_rescued_balconies"].size() == 1 and m_rescued["shaded_regular_balconies"].size() == 0, "Mirror aimed west rescues shaded balcony (0,0)")
	_assert_true(m_rescued["is_win"], "Mirror rescue completes win condition")

	# 4. Validate all 20 PRECISION v6 levels: <=5 pads, zero spare pieces, ray-critical Blanks, two-tower load-bearing Skybridges, required Mirrors!
	for lvl_idx in range(repo.levels.size()):
		var lvl: Dictionary = repo.levels[lvl_idx]
		var num: String = lvl["number"]
		var allowed := {}
		for fc in lvl["allowed_floor_cells"]:
			allowed["%d,%d" % [fc.x, fc.y]] = true
		_assert_true(lvl["allowed_floor_cells"].size() <= 5, "Level %s has ultra-tight buildable pads (<=5, got %d)" % [num, lvl["allowed_floor_cells"].size()])

		# Initial state checks
		var init_pieces := PuzzleRules.settle_pieces_with_gravity(lvl["pieces"])
		var init_seen := {}
		var init_overlap := false
		var init_strict_ok := true
		for p in init_pieces:
			for c in PuzzleRules.get_occupied_cells(p["position"], p["dims"]):
				var ck := "%d,%d,%d" % [c.x, c.y, c.z]
				if init_seen.has(ck):
					init_overlap = true
				init_seen[ck] = true
			if not PuzzleRules.is_valid_piece_position(init_pieces, p["id"], p["position"], p["dims"], allowed, lvl["max_height"]):
				init_strict_ok = false
		_assert_true(not init_overlap, "Level %s initial state has no overlaps" % num)
		_assert_true(init_strict_ok, "Level %s initial state has zero ghost overhangs" % num)

		var init_status := PuzzleRules.check_win_condition(init_pieces, lvl["window_coordinates"], allowed, {
			"max_height": lvl["max_height"],
			"max_allowed_shaded": lvl["max_allowed_shaded"],
			"vip_balconies": lvl["vip_balconies"],
			"shade_seeker_balconies": lvl["shade_seeker_balconies"],
			"sun_position": lvl["sun_position"],
		})
		_assert_true(not init_status["is_win"], "Level %s does not start pre-solved" % num)
		_assert_true(init_status["angry_balconies_count"] >= (2 if lvl_idx >= 2 else 1), "Level %s shows yelling/overheating clues on start" % num)
		_assert_true(int(lvl["max_allowed_shaded"]) == 0, "Level %s enforces strict zero collateral shade (maxD=0)" % num)
		_assert_true(init_status["blank_blocks_in_staging"] + init_status["blank_blocks_placed"] >= 1, "Level %s includes >=1 ray-critical blank block" % num)

		# Target solution checks
		var target_raw: Array = []
		var locked_ok := true
		for p in lvl["pieces"]:
			var tp: Dictionary = p.duplicate(true)
			if bool(tp.get("is_locked", false)) and tp["initial_position"] != tp["target_position"]:
				locked_ok = false
			tp["position"] = tp["target_position"]
			tp["rotation"] = tp.get("target_rotation", tp["rotation"])
			target_raw.append(tp)
		_assert_true(locked_ok, "Level %s locked cores stay pinned in target" % num)

		var target_pieces := PuzzleRules.settle_pieces_with_gravity(target_raw)
		var tgt_seen := {}
		var tgt_overlap := false
		var tgt_strict_ok := true
		for p in target_pieces:
			for c in PuzzleRules.get_occupied_cells(p["position"], p["dims"]):
				var tk := "%d,%d,%d" % [c.x, c.y, c.z]
				if tgt_seen.has(tk):
					tgt_overlap = true
				tgt_seen[tk] = true
			if not PuzzleRules.is_valid_piece_position(target_pieces, p["id"], p["position"], p["dims"], allowed, lvl["max_height"]):
				tgt_strict_ok = false
		_assert_true(not tgt_overlap, "Level %s target state has no overlaps" % num)
		_assert_true(tgt_strict_ok, "Level %s target state has zero ghost overhangs" % num)

		var win_opts := {
			"max_height": lvl["max_height"],
			"max_allowed_shaded": lvl["max_allowed_shaded"],
			"vip_balconies": lvl["vip_balconies"],
			"shade_seeker_balconies": lvl["shade_seeker_balconies"],
			"sun_position": lvl["sun_position"],
		}
		var target_status := PuzzleRules.check_win_condition(target_pieces, lvl["window_coordinates"], allowed, win_opts)
		_assert_true(target_status["is_win"], "Level %s target solution wins" % num)
		_assert_true(target_status["all_blocks_placed"], "Level %s target uses 100%% of all blocks" % num)
		_assert_true(target_status["current_max_top_y"] <= lvl["max_height"], "Level %s target respects height cap" % num)
		_assert_true(target_status["light_tunnel_count"] >= 1, "Level %s target uses >=1 Blank Block Light Tunnel" % num)

		# Every Blank Block MUST be ray-critical (swapping it to a solid cube breaks the win!)
		for p in target_pieces:
			if str(p["shape"]) == "pipe-frame":
				var swapped := PuzzleRules.clone_pieces(target_pieces)
				for sp in swapped:
					if sp["id"] == p["id"]:
						sp["shape"] = "cube"
				var sw_st := PuzzleRules.check_win_condition(swapped, lvl["window_coordinates"], allowed, win_opts)
				_assert_true(not sw_st["is_win"], "Level %s blank %s is strictly ray-critical" % [num, p["id"]])
			elif PuzzleRules.is_mirror_block(str(p["shape"])):
				var without_m: Array[Dictionary] = []
				for sp in target_pieces:
					if sp["id"] != p["id"]:
						without_m.append(sp.duplicate(true))
				var wm_st := PuzzleRules.check_win_condition(without_m, lvl["window_coordinates"], allowed, win_opts)
				_assert_true(not wm_st["is_win"], "Level %s mirror %s is strictly required" % [num, p["id"]])

		# L04+ MUST have an elevated two-tower Skybridge carrying blocks above the gap!
		if lvl_idx >= 3:
			var has_skybridge := false
			for p in target_pieces:
				if PuzzleRules.is_bridge_plate(str(p["shape"])) and p["position"].y >= 1:
					var bpos: Vector3i = p["position"]
					var bdims: Vector3i = p["dims"]
					var carries_gap := false
					for op in target_pieces:
						if op["id"] == p["id"]:
							continue
						var opos: Vector3i = op["position"]
						if opos.y >= bpos.y + 1 and opos.x >= bpos.x and opos.x < bpos.x + bdims.x and opos.z >= bpos.z and opos.z < bpos.z + bdims.z and not allowed.has("%d,%d" % [opos.x, opos.z]):
							carries_gap = true
					if carries_gap:
						has_skybridge = true
			_assert_true(has_skybridge, "Level %s connects two towers with load-bearing Skybridge" % num)
		if lvl_idx >= 7:
			_assert_true(target_status["mirrors_placed"] >= 1, "Level %s target places >=1 Mirror Block" % num)
			_assert_true(target_status["mirror_beam_links"].size() >= 1, "Level %s target has >=1 active Mirror beam link" % num)
		if (lvl_idx >= 25 and lvl_idx <= 29) or lvl_idx >= 35:
			var elev_bridges := 0
			for p in target_pieces:
				if PuzzleRules.is_bridge_plate(str(p["shape"])) and p["position"].y >= 1:
					elev_bridges += 1
			_assert_true(elev_bridges >= 2, "Level %s features Double-Deck Dual Skybridges (>=2 elevated bridges)" % num)

	# 5. Daily Challenge deterministic check
	var d1 = repo.get_daily_challenge_level("2026-12-24")
	var d2 = repo.get_daily_challenge_level("2026-12-24")
	_assert_true(d1["id"] == d2["id"] and d1["sun_preset"] == d2["sun_preset"] and d1["vip_balconies"] == d2["vip_balconies"], "Daily challenge deterministic")

	# 6. HintSolver returns valid auto-executable moves across districts (Levels 01, 04, 07, 10, 15, 20, 26, 33, 40)
	for li in [0, 3, 6, 9, 14, 19, 25, 32, 39]:
		var lv: Dictionary = repo.levels[li]
		var al := {}
		for fc in lv["allowed_floor_cells"]:
			al["%d,%d" % [fc.x, fc.y]] = true
		var start_p := PuzzleRules.settle_pieces_with_gravity(lv["pieces"])
		var hint := HintSolver.compute_blueprint_hint({
			"pieces": start_p,
			"window_coordinates": lv["window_coordinates"],
			"allowed_floor_cells": lv["allowed_floor_cells"],
			"allowed_floor_set": al,
			"max_height": lv["max_height"],
			"max_allowed_shaded": lv["max_allowed_shaded"],
			"vip_balconies": lv["vip_balconies"],
			"shade_seeker_balconies": lv["shade_seeker_balconies"],
			"sun_position": lv["sun_position"],
		})
		_assert_true(not hint.is_empty(), "HintSolver returns a move on Level %s" % lv["number"])
		if not hint.is_empty():
			var pid: String = hint["piece_id"]
			var applied: Array[Dictionary] = []
			for p in start_p:
				var np: Dictionary = p.duplicate(true)
				if np["id"] == pid:
					np["position"] = hint["target_pos"]
					np["dims"] = hint["target_dims"]
					np["rotation"] = hint["target_rotation"]
				applied.append(np)
			var settled_hint := PuzzleRules.settle_pieces_with_gravity(applied)
			var hint_valid := true
			for sp in settled_hint:
				if not PuzzleRules.is_valid_piece_position(settled_hint, sp["id"], sp["position"], sp["dims"], al, lv["max_height"]):
					hint_valid = false
			_assert_true(hint_valid, "HintSolver move on Level %s executes strictly with zero ghost overhangs" % lv["number"])

	print("PrismGrid Godot Tests: %d checks, %d failures" % [_checks, _failures])
	repo.free()
	quit(1 if _failures > 0 else 0)

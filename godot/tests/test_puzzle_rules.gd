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

	_assert_true(repo.levels.size() == 20, "Expected 20 verbatim levels, got %d" % repo.levels.size())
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

	# 4. Validate all 20 tuned levels: non-trivial start, zero overlaps, locked cores pinned, verified winning target + Light Tunnels!
	for lvl in repo.levels:
		var num: String = lvl["number"]
		var allowed := {}
		for fc in lvl["allowed_floor_cells"]:
			allowed["%d,%d" % [fc.x, fc.y]] = true

		# Initial state checks
		var init_pieces := PuzzleRules.settle_pieces_with_gravity(lvl["pieces"])
		var init_seen := {}
		var init_overlap := false
		for p in init_pieces:
			for c in PuzzleRules.get_occupied_cells(p["position"], p["dims"]):
				var ck := "%d,%d,%d" % [c.x, c.y, c.z]
				if init_seen.has(ck):
					init_overlap = true
				init_seen[ck] = true
		_assert_true(not init_overlap, "Level %s initial state has no overlaps" % num)

		var init_status := PuzzleRules.check_win_condition(init_pieces, lvl["window_coordinates"], allowed, {
			"max_height": lvl["max_height"],
			"max_allowed_shaded": lvl["max_allowed_shaded"],
			"vip_balconies": lvl["vip_balconies"],
			"shade_seeker_balconies": lvl["shade_seeker_balconies"],
			"sun_position": lvl["sun_position"],
		})
		_assert_true(not init_status["is_win"], "Level %s does not start pre-solved" % num)
		_assert_true(init_status["angry_balconies_count"] >= 1, "Level %s shows yelling/overheating clue on start" % num)
		_assert_true(init_status["blank_blocks_in_staging"] + init_status["blank_blocks_placed"] >= 2, "Level %s includes >=2 blank blocks" % num)

		# Target solution checks
		var target_raw: Array = []
		var locked_ok := true
		for p in lvl["pieces"]:
			var tp: Dictionary = p.duplicate(true)
			if bool(tp.get("is_locked", false)) and tp["initial_position"] != tp["target_position"]:
				locked_ok = false
			tp["position"] = tp["target_position"]
			target_raw.append(tp)
		_assert_true(locked_ok, "Level %s locked cores stay pinned in target" % num)

		var target_pieces := PuzzleRules.settle_pieces_with_gravity(target_raw)
		var tgt_seen := {}
		var tgt_overlap := false
		for p in target_pieces:
			for c in PuzzleRules.get_occupied_cells(p["position"], p["dims"]):
				var tk := "%d,%d,%d" % [c.x, c.y, c.z]
				if tgt_seen.has(tk):
					tgt_overlap = true
				tgt_seen[tk] = true
		_assert_true(not tgt_overlap, "Level %s target state has no overlaps" % num)

		var target_status := PuzzleRules.check_win_condition(target_pieces, lvl["window_coordinates"], allowed, {
			"max_height": lvl["max_height"],
			"max_allowed_shaded": lvl["max_allowed_shaded"],
			"vip_balconies": lvl["vip_balconies"],
			"shade_seeker_balconies": lvl["shade_seeker_balconies"],
			"sun_position": lvl["sun_position"],
		})
		_assert_true(target_status["is_win"], "Level %s target solution wins" % num)
		_assert_true(target_status["current_max_top_y"] <= lvl["max_height"], "Level %s target respects height cap" % num)
		_assert_true(target_status["light_tunnel_count"] >= 1, "Level %s target uses >=1 Blank Block Light Tunnel" % num)
		_assert_true(target_status["blank_blocks_placed"] >= 2, "Level %s target places >=2 Blank Blocks" % num)

	# 5. Daily Challenge deterministic check
	var d1 = repo.get_daily_challenge_level("2026-12-24")
	var d2 = repo.get_daily_challenge_level("2026-12-24")
	_assert_true(d1["id"] == d2["id"] and d1["sun_preset"] == d2["sun_preset"] and d1["vip_balconies"] == d2["vip_balconies"], "Daily challenge deterministic")

	# 6. HintSolver returns valid recommendations across districts (Levels 01, 05, 10, 15, 20)
	for li in [0, 4, 9, 14, 19]:
		var lv: Dictionary = repo.levels[li]
		var al := {}
		for fc in lv["allowed_floor_cells"]:
			al["%d,%d" % [fc.x, fc.y]] = true
		var hint := HintSolver.compute_blueprint_hint({
			"pieces": PuzzleRules.settle_pieces_with_gravity(lv["pieces"]),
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

	print("PrismGrid Godot Tests: %d checks, %d failures" % [_checks, _failures])
	repo.free()
	quit(1 if _failures > 0 else 0)

extends Node

## Autoload: Central reactive game state for PrismGrid 3D (Godot 4 port of usePuzzleStore.ts).
## Fixes Reset+Undo exploit by storing moves_count inside every history snapshot.

signal state_changed
signal level_loaded(level_def: Dictionary)
signal selection_changed(piece_id: String)
signal crane_transfer_requested(op: Dictionary)
signal hint_changed(hint: Dictionary)
signal balcony_reaction(kind: String, count: int)
signal level_cleared(summary: Dictionary)
signal out_of_moves_triggered
signal invalid_action(reason: String)

const HINTS_PER_LEVEL := 3

var active_level: Dictionary = {}
var active_level_id: String = ""
var is_daily_mode: bool = false
var daily_date_key: String = ""

var pieces: Array[Dictionary] = []
var window_coordinates: Array[Vector2i] = []
var allowed_floor_cells: Array[Vector2i] = []
var allowed_floor_set: Dictionary = {}
var max_height: int = 5
var max_allowed_shaded: int = 0
var vip_balconies: Array[Vector2i] = []
var shade_seeker_balconies: Array[Vector2i] = []
var par_moves: int = 20
var max_moves: int = 32
var sun_preset: String = "noon"
var sun_position: Vector3 = PuzzleRules.DEFAULT_LIGHT_POSITION

var selected_piece_id: String = ""
var active_hint: Dictionary = {}
var hints_remaining: int = HINTS_PER_LEVEL
var used_undo_this_attempt: bool = false
var used_hint_this_attempt: bool = false
var is_crane_animating: bool = false
var show_sun_rays: bool = true
var has_won: bool = false
var is_out_of_moves: bool = false

var history: Array[Dictionary] = []
var moves_count: int = 0
var win_status: Dictionary = {}

var _crane_seq: int = 0
var _solved_celebrated_id: String = ""
var _prev_shaded_vip: int = 0
var _prev_shaded_regular: int = 0
var _prev_unsat_seekers: int = 0
var _prev_cooled_seekers: int = 0
var _prev_angry_count: int = 0
var _prev_height_valid: bool = true


func _ready() -> void:
	LevelRepository.ensure_loaded()
	if LevelRepository.levels.size() > 0:
		load_level_by_id(LevelRepository.levels[0]["id"])


func load_level_by_id(level_id: String) -> void:
	var def := LevelRepository.get_level_by_id(level_id)
	if def.is_empty():
		return
	_apply_level_definition(def, false)


func load_daily_challenge(date_key: String = "") -> void:
	var def := LevelRepository.get_daily_challenge_level(date_key)
	if def.is_empty():
		return
	_apply_level_definition(def, false)


func reset_level() -> void:
	if active_level.is_empty():
		return
	# Preserve pre-reset snapshot WITH moves_count so Reset+Undo restores exact move count (no 0-move exploit!)
	_push_history()
	_apply_level_definition(active_level, true)


func _apply_level_definition(def: Dictionary, preserve_history: bool) -> void:
	active_level = def.duplicate(true)
	active_level_id = str(def["id"])
	is_daily_mode = bool(def.get("is_daily_challenge", false))
	daily_date_key = str(def.get("daily_date_key", ""))

	window_coordinates.clear()
	for wc in def.get("window_coordinates", []):
		window_coordinates.append(wc)

	allowed_floor_cells.clear()
	allowed_floor_set.clear()
	for fc in def.get("allowed_floor_cells", []):
		allowed_floor_cells.append(fc)
		allowed_floor_set["%d,%d" % [fc.x, fc.y]] = true

	max_height = int(def.get("max_height", 5))
	max_allowed_shaded = int(def.get("max_allowed_shaded", 0))

	vip_balconies.clear()
	for v in def.get("vip_balconies", []):
		vip_balconies.append(v)

	shade_seeker_balconies.clear()
	for s in def.get("shade_seeker_balconies", []):
		shade_seeker_balconies.append(s)

	par_moves = int(def.get("par_moves", 20))
	max_moves = int(def.get("max_moves", 32))
	sun_preset = str(def.get("sun_preset", "noon"))
	sun_position = def.get("sun_position", PuzzleRules.DEFAULT_LIGHT_POSITION)

	var fresh: Array[Dictionary] = []
	for p in def.get("pieces", []):
		var np: Dictionary = p.duplicate(true)
		np["position"] = p["initial_position"]
		fresh.append(np)
	pieces = PuzzleRules.settle_pieces_with_gravity(fresh)

	selected_piece_id = ""
	active_hint = {}
	hints_remaining = HINTS_PER_LEVEL
	used_undo_this_attempt = false
	used_hint_this_attempt = false
	is_crane_animating = false
	has_won = false
	is_out_of_moves = false
	moves_count = 0
	_solved_celebrated_id = ""
	if not preserve_history:
		history.clear()

	_recompute_status(false)
	_sync_reaction_baselines()
	level_loaded.emit(active_level)
	selection_changed.emit("")
	hint_changed.emit({})
	state_changed.emit()


func next_level() -> void:
	if is_daily_mode:
		load_level_by_id(LevelRepository.levels[0]["id"])
		return
	var idx := LevelRepository.get_level_index(active_level_id)
	var next_idx := (idx + 1) % LevelRepository.levels.size()
	load_level_by_id(LevelRepository.levels[next_idx]["id"])


func prev_level() -> void:
	if is_daily_mode:
		load_level_by_id(LevelRepository.levels[-1]["id"])
		return
	var idx := LevelRepository.get_level_index(active_level_id)
	var prev_idx := (idx - 1 + LevelRepository.levels.size()) % LevelRepository.levels.size()
	load_level_by_id(LevelRepository.levels[prev_idx]["id"])


func get_piece(piece_id: String) -> Dictionary:
	for p in pieces:
		if p["id"] == piece_id:
			return p
	return {}


func select_piece(piece_id: String) -> void:
	if piece_id != "":
		var p := get_piece(piece_id)
		if p.is_empty() or bool(p.get("is_locked", false)):
			invalid_action.emit("Anchored Concrete Core is fixed!")
			SoundManager.play_warning()
			return
	selected_piece_id = piece_id
	if piece_id != "":
		SoundManager.play_hover()
	selection_changed.emit(piece_id)
	state_changed.emit()


func deselect_if_matching(piece_id: String) -> void:
	if selected_piece_id == piece_id:
		selected_piece_id = ""
		selection_changed.emit("")
		state_changed.emit()


func cycle_selected_piece() -> void:
	var movable := pieces.filter(func(p): return not bool(p.get("is_locked", false)))
	if movable.is_empty():
		return
	var idx := -1
	for i in range(movable.size()):
		if movable[i]["id"] == selected_piece_id:
			idx = i
			break
	select_piece(movable[(idx + 1) % movable.size()]["id"])


func select_next_blank_block() -> void:
	select_next_tool_by_shape("pipe-frame")


func select_next_tool_by_shape(shape_name: String) -> void:
	var matches := pieces.filter(func(p): return not bool(p.get("is_locked", false)) and str(p["shape"]) == shape_name)
	if matches.is_empty():
		return
	var staging := matches.filter(func(p): return p["position"].z >= PuzzleRules.STAGING_Z_MIN)
	var pool := staging if staging.size() > 0 else matches
	var idx := -1
	for i in range(pool.size()):
		if pool[i]["id"] == selected_piece_id:
			idx = i
			break
	select_piece(pool[(idx + 1) % pool.size()]["id"])


func toggle_sun_rays() -> void:
	show_sun_rays = not show_sun_rays
	state_changed.emit()


func rotate_selected_piece(axis: String, dir: int = 1) -> bool:
	if selected_piece_id == "":
		cycle_selected_piece()
	if selected_piece_id == "":
		return false
	if not has_won and moves_count >= max_moves:
		SoundManager.play_warning()
		return false

	var target := get_piece(selected_piece_id)
	if target.is_empty() or bool(target.get("is_locked", false)):
		SoundManager.play_warning()
		return false

	# Bridge Plates are flat horizontal steel decks — restrict Z (and X) rotation so they stay flat!
	if PuzzleRules.is_bridge_plate(str(target.get("shape", ""))) and axis != "y":
		SoundManager.play_warning()
		invalid_action.emit("Bridge Plate rotates flat only (use Rot Y).")
		return false

	# Mirror Blocks swivel horizontally on their gimbal pedestal — Y rotates aim (Left / Center / Right)
	if PuzzleRules.is_mirror_block(str(target.get("shape", ""))) and axis != "y":
		SoundManager.play_warning()
		invalid_action.emit("Mirror swivels horizontally — use Rot Y to aim beam.")
		return false

	var next_dims: Vector3i = target["dims"]
	var next_rot: Vector3 = target["rotation"]
	if PuzzleRules.is_mirror_block(str(target.get("shape", ""))):
		var cur_dx := PuzzleRules.get_mirror_beam_dx(target["rotation"])
		var mirror_dirs := [-1, 0, 1]
		var idx := mirror_dirs.find(cur_dx)
		if idx == -1:
			idx = 1
		var step := 1 if dir >= 0 else -1
		var next_dx: int = mirror_dirs[(idx + step + 3) % 3]
		if next_dx == -1:
			next_rot = Vector3(0.0, PI * 0.5, 0.0) # Left (-1)
		elif next_dx == 0:
			next_rot = Vector3(0.0, 0.0, 0.0) # Straight (0)
		else:
			next_rot = Vector3(0.0, -PI * 0.5, 0.0) # Right (+1)
	else:
		var rot_res := PuzzleRules.rotate_piece_by_axis(target["dims"], target["rotation"], axis)
		next_dims = rot_res["dims"]
		next_rot = rot_res["rotation"]
	var orig_pos: Vector3i = target["position"]
	var was_staging := orig_pos.z >= PuzzleRules.STAGING_Z_MIN

	var others := pieces.filter(func(p): return p["id"] != selected_piece_id)
	var settled_others := PuzzleRules.settle_pieces_with_gravity(others)
	var settled_blocks := PuzzleRules.derive_blocks_from_pieces(settled_others)
	var settled_map := {}
	for s in settled_others:
		settled_map[s["id"]] = s

	var min_z := PuzzleRules.STAGING_Z_MIN if was_staging else PuzzleRules.GRID_Z_MIN
	var max_z := (PuzzleRules.ALL_Z_MAX - next_dims.z + 1) if was_staging else (PuzzleRules.GRID_Z_MAX - next_dims.z + 1)

	var offsets := [
		Vector2i(0, 0), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
		Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1),
		Vector2i(-2, 0), Vector2i(2, 0), Vector2i(0, -2), Vector2i(0, 2),
	]
	var chosen := Vector3i(-999, -999, -999)
	for off in offsets:
		var cx := clampi(orig_pos.x + off.x, PuzzleRules.GRID_MIN, PuzzleRules.GRID_MAX - next_dims.x + 1)
		var cz := clampi(orig_pos.z + off.y, min_z, max_z)
		var drop_y := PuzzleRules.calculate_gravity_drop(cx, cz, settled_blocks, selected_piece_id, next_dims)
		var cand := Vector3i(cx, drop_y, cz)
		var test_list: Array[Dictionary] = []
		for p in pieces:
			if p["id"] == selected_piece_id:
				var np: Dictionary = p.duplicate(true)
				np["dims"] = next_dims
				np["rotation"] = next_rot
				np["position"] = cand
				test_list.append(np)
			else:
				test_list.append(settled_map.get(p["id"], p))
		if PuzzleRules.is_valid_piece_position(test_list, selected_piece_id, cand, next_dims, allowed_floor_set, max_height):
			chosen = cand
			break

	if chosen.x == -999:
		SoundManager.play_warning()
		return false

	_push_history()
	var updated: Array[Dictionary] = []
	for p in pieces:
		if p["id"] == selected_piece_id:
			var np: Dictionary = p.duplicate(true)
			np["dims"] = next_dims
			np["rotation"] = next_rot
			np["position"] = chosen
			updated.append(np)
		else:
			updated.append(settled_map.get(p["id"], p))
	pieces = PuzzleRules.settle_pieces_with_gravity(updated)
	active_hint = {}
	SoundManager.play_toggle(chosen.z <= PuzzleRules.GRID_Z_MAX)
	_recompute_status(true)
	hint_changed.emit({})
	state_changed.emit()
	return true


func move_selected_with_gravity(
	target_x: int,
	target_z: int,
	prefer_left_x: bool = false,
	prefer_back_z: bool = false
) -> bool:
	if selected_piece_id == "":
		return false
	if not has_won and moves_count >= max_moves:
		SoundManager.play_warning()
		return false
	var target := get_piece(selected_piece_id)
	if target.is_empty() or bool(target.get("is_locked", false)):
		SoundManager.play_warning()
		return false

	var from_pos: Vector3i = target["position"]
	var res := PuzzleRules.resolve_best_placement_anchor(
		target, target_x, target_z, pieces, allowed_floor_set,
		prefer_left_x, prefer_back_z, true, max_height
	)
	var cand_pos: Vector3i = res["grid_pos"]
	if cand_pos == from_pos:
		selected_piece_id = ""
		selection_changed.emit("")
		state_changed.emit()
		return false
	if not bool(res["is_valid"]):
		SoundManager.play_warning()
		invalid_action.emit("Cannot place here (garden pad or height cap).")
		return false

	var settled_map := {}
	for s in res["settled_others"]:
		settled_map[s["id"]] = s

	_push_history()
	var moved_id := selected_piece_id
	var before_vis := PuzzleRules.compute_all_piece_visual_centers(pieces)
	var from_vis: Vector3 = before_vis.get(moved_id, PuzzleRules.get_piece_world_center(from_pos, target["dims"]))
	var vis_half_h := PuzzleRules.get_piece_visual_height(target) * 0.5

	var cand_pieces: Array[Dictionary] = []
	for p in pieces:
		if p["id"] == moved_id:
			var np: Dictionary = p.duplicate(true)
			np["position"] = cand_pos
			cand_pieces.append(np)
		else:
			cand_pieces.append(settled_map.get(p["id"], p))
	pieces = PuzzleRules.settle_pieces_with_gravity(cand_pieces)
	var final_piece := get_piece(moved_id)
	var final_pos: Vector3i = final_piece["position"]
	var after_vis := PuzzleRules.compute_all_piece_visual_centers(pieces)
	var to_vis: Vector3 = after_vis.get(moved_id, PuzzleRules.get_piece_world_center(final_pos, target["dims"]))

	moves_count += 1
	active_hint = {}
	selected_piece_id = ""
	is_crane_animating = true
	_crane_seq += 1

	SoundManager.play_toggle(final_pos.z <= PuzzleRules.GRID_Z_MAX)
	_recompute_status(false)
	crane_transfer_requested.emit({
		"seq": _crane_seq,
		"piece_id": moved_id,
		"from_pos": from_pos,
		"to_pos": final_pos,
		"dims": target["dims"],
		"from_visual_center": from_vis,
		"to_visual_center": to_vis,
		"visual_half_h": vis_half_h,
	})
	selection_changed.emit("")
	hint_changed.emit({})
	state_changed.emit()
	return true


func nudge_selected(delta: Vector3i) -> bool:
	if selected_piece_id == "":
		return false
	if not has_won and moves_count >= max_moves:
		SoundManager.play_warning()
		return false
	var target := get_piece(selected_piece_id)
	if target.is_empty() or bool(target.get("is_locked", false)):
		return false

	var from_pos: Vector3i = target["position"]
	var tdims: Vector3i = target["dims"]
	var clamped_x := clampi(from_pos.x + delta.x, PuzzleRules.GRID_MIN, PuzzleRules.GRID_MAX - tdims.x + 1)
	var clamped_z := clampi(from_pos.z + delta.z, PuzzleRules.GRID_Z_MIN, PuzzleRules.ALL_Z_MAX - tdims.z + 1)

	var others := pieces.filter(func(p): return p["id"] != selected_piece_id)
	var settled_others := PuzzleRules.settle_pieces_with_gravity(others)
	var settled_blocks := PuzzleRules.derive_blocks_from_pieces(settled_others)
	var drop_y := PuzzleRules.calculate_gravity_drop(clamped_x, clamped_z, settled_blocks, selected_piece_id, tdims)
	var cand_pos := Vector3i(clamped_x, drop_y, clamped_z)
	if cand_pos == from_pos:
		return false

	var settled_map := {}
	for s in settled_others:
		settled_map[s["id"]] = s
	var cand_pieces: Array[Dictionary] = []
	for p in pieces:
		if p["id"] == selected_piece_id:
			var np: Dictionary = p.duplicate(true)
			np["position"] = cand_pos
			cand_pieces.append(np)
		else:
			cand_pieces.append(settled_map.get(p["id"], p))
	if not PuzzleRules.is_valid_piece_position(cand_pieces, selected_piece_id, cand_pos, tdims, allowed_floor_set, max_height):
		SoundManager.play_warning()
		return false

	_push_history()
	var moved_id := selected_piece_id
	var before_vis := PuzzleRules.compute_all_piece_visual_centers(pieces)
	var from_vis: Vector3 = before_vis.get(moved_id, PuzzleRules.get_piece_world_center(from_pos, tdims))
	var vis_half_h := PuzzleRules.get_piece_visual_height(target) * 0.5

	pieces = PuzzleRules.settle_pieces_with_gravity(cand_pieces)
	var final_pos: Vector3i = get_piece(moved_id)["position"]
	var after_vis := PuzzleRules.compute_all_piece_visual_centers(pieces)
	var to_vis: Vector3 = after_vis.get(moved_id, PuzzleRules.get_piece_world_center(final_pos, tdims))

	moves_count += 1
	active_hint = {}
	is_crane_animating = true
	_crane_seq += 1

	SoundManager.play_toggle(final_pos.z <= PuzzleRules.GRID_Z_MAX)
	_recompute_status(false)
	hint_changed.emit({})
	crane_transfer_requested.emit({
		"seq": _crane_seq,
		"piece_id": moved_id,
		"from_pos": from_pos,
		"to_pos": final_pos,
		"dims": tdims,
		"from_visual_center": from_vis,
		"to_visual_center": to_vis,
		"visual_half_h": vis_half_h,
	})
	state_changed.emit()
	return true


func notify_crane_transfer_complete() -> void:
	is_crane_animating = false
	_recompute_status(true)
	state_changed.emit()


func request_blueprint_hint() -> Dictionary:
	if has_won or hints_remaining <= 0 or is_crane_animating:
		SoundManager.play_warning()
		return {}
	if not has_won and moves_count >= max_moves:
		SoundManager.play_warning()
		return {}
	var hint := HintSolver.compute_blueprint_hint({
		"pieces": pieces,
		"window_coordinates": window_coordinates,
		"allowed_floor_cells": allowed_floor_cells,
		"allowed_floor_set": allowed_floor_set,
		"max_height": max_height,
		"max_allowed_shaded": max_allowed_shaded,
		"vip_balconies": vip_balconies,
		"shade_seeker_balconies": shade_seeker_balconies,
		"sun_position": sun_position,
	})
	if hint.is_empty():
		SoundManager.play_warning()
		invalid_action.emit("No automatic hint move available right now.")
		return {}

	var pid := str(hint["piece_id"])
	var target := get_piece(pid)
	if target.is_empty():
		return {}

	var from_pos: Vector3i = target["position"]
	var target_pos: Vector3i = hint["target_pos"]
	var target_dims: Vector3i = hint["target_dims"]
	var target_rot: Vector3 = hint["target_rotation"]

	# Push undo snapshot BEFORE applying the auto-hint move (with moves_count preserved)
	_push_history()
	var before_vis := PuzzleRules.compute_all_piece_visual_centers(pieces)
	var from_vis: Vector3 = before_vis.get(pid, PuzzleRules.get_piece_world_center(from_pos, target["dims"]))
	var vis_half_h := PuzzleRules.get_piece_visual_height({"shape": target["shape"], "dims": target_dims}) * 0.5

	var others := pieces.filter(func(p): return p["id"] != pid)
	var settled_others := PuzzleRules.settle_pieces_with_gravity(others)
	var settled_map := {}
	for s in settled_others:
		settled_map[s["id"]] = s

	var cand_pieces: Array[Dictionary] = []
	for p in pieces:
		if p["id"] == pid:
			var np: Dictionary = p.duplicate(true)
			np["dims"] = target_dims
			np["rotation"] = target_rot
			np["position"] = target_pos
			cand_pieces.append(np)
		else:
			cand_pieces.append(settled_map.get(p["id"], p))

	pieces = PuzzleRules.settle_pieces_with_gravity(cand_pieces)
	var final_piece := get_piece(pid)
	var final_pos: Vector3i = final_piece["position"]
	var after_vis := PuzzleRules.compute_all_piece_visual_centers(pieces)
	var to_vis: Vector3 = after_vis.get(pid, PuzzleRules.get_piece_world_center(final_pos, target_dims))

	hints_remaining = maxi(0, hints_remaining - 1)
	used_hint_this_attempt = true
	moves_count += 1
	selected_piece_id = ""
	is_crane_animating = true
	_crane_seq += 1

	var applied_hint := hint.duplicate(true)
	applied_hint["reason"] = "Hint moved: %s" % str(hint.get("reason", ""))
	active_hint = applied_hint

	SoundManager.play_toggle(final_pos.z <= PuzzleRules.GRID_Z_MAX)
	_recompute_status(false)
	crane_transfer_requested.emit({
		"seq": _crane_seq,
		"piece_id": pid,
		"from_pos": from_pos,
		"to_pos": final_pos,
		"dims": target_dims,
		"from_visual_center": from_vis,
		"to_visual_center": to_vis,
		"visual_half_h": vis_half_h,
	})
	selection_changed.emit("")
	hint_changed.emit(active_hint)
	state_changed.emit()
	return applied_hint


func clear_hint() -> void:
	active_hint = {}
	hint_changed.emit({})
	state_changed.emit()


func undo() -> void:
	if history.is_empty():
		return
	var snap: Dictionary = history.pop_back()
	pieces = snap["pieces"]
	moves_count = int(snap["moves_count"])
	used_undo_this_attempt = true
	active_hint = {}
	is_crane_animating = false
	SoundManager.play_toggle(true)
	_recompute_status(false)
	_sync_reaction_baselines()
	hint_changed.emit({})
	state_changed.emit()


func _push_history() -> void:
	if history.size() >= 50:
		history.pop_front()
	history.append({
		"pieces": PuzzleRules.clone_pieces(pieces),
		"moves_count": moves_count,
	})


func _sync_reaction_baselines() -> void:
	_prev_shaded_vip = win_status.get("shaded_vip_balconies", []).size()
	_prev_shaded_regular = win_status.get("shaded_regular_balconies", []).size()
	_prev_unsat_seekers = win_status.get("unsatisfied_shade_seekers", []).size()
	_prev_cooled_seekers = win_status.get("satisfied_shade_seekers", []).size()
	_prev_angry_count = int(win_status.get("angry_balconies_count", 0))
	_prev_height_valid = bool(win_status.get("is_height_valid", true))


func _recompute_status(emit_reactions: bool) -> void:
	win_status = PuzzleRules.check_win_condition(pieces, window_coordinates, allowed_floor_set, {
		"max_height": max_height,
		"max_allowed_shaded": max_allowed_shaded,
		"vip_balconies": vip_balconies,
		"shade_seeker_balconies": shade_seeker_balconies,
		"sun_position": sun_position,
	})
	has_won = bool(win_status["is_win"])
	is_out_of_moves = (not has_won) and (not is_crane_animating) and moves_count >= max_moves

	if emit_reactions:
		var sv: int = win_status["shaded_vip_balconies"].size()
		var sr: int = win_status["shaded_regular_balconies"].size()
		var us: int = win_status["unsatisfied_shade_seekers"].size()
		var cs: int = win_status["satisfied_shade_seekers"].size()
		var ac: int = int(win_status["angry_balconies_count"])
		var hv: bool = bool(win_status["is_height_valid"])

		if not has_won:
			if not hv and _prev_height_valid:
				balcony_reaction.emit("height-cap", 1)
			elif sv > _prev_shaded_vip:
				SoundManager.play_balcony_yell("vip", sv - _prev_shaded_vip)
				balcony_reaction.emit("vip", sv - _prev_shaded_vip)
			elif sr > _prev_shaded_regular:
				SoundManager.play_balcony_yell("regular", sr - _prev_shaded_regular)
				balcony_reaction.emit("regular", sr - _prev_shaded_regular)
			elif us > _prev_unsat_seekers:
				SoundManager.play_balcony_yell("heat", us - _prev_unsat_seekers)
				balcony_reaction.emit("heat", us - _prev_unsat_seekers)
			elif cs > _prev_cooled_seekers:
				SoundManager.play_balcony_yell("relieved", 1)
				balcony_reaction.emit("shade-cooled", 1)
			elif ac < _prev_angry_count:
				SoundManager.play_balcony_yell("relieved", 1)
				balcony_reaction.emit("relieved", 1)

		_sync_reaction_baselines()

		if has_won and _solved_celebrated_id != active_level_id:
			_solved_celebrated_id = active_level_id
			var stars := ProgressStore.calculate_star_rating(moves_count, par_moves, sr, max_allowed_shaded)
			if is_daily_mode and daily_date_key != "":
				ProgressStore.save_daily_completion(daily_date_key, stars, moves_count)
			else:
				ProgressStore.save_level_completion(active_level_id, stars, moves_count)
			var has_core := pieces.any(func(p): return bool(p.get("is_locked", false)))
			var newly := ProgressStore.evaluate_and_unlock_achievements({
				"earned_stars": stars,
				"used_undo": used_undo_this_attempt,
				"used_hint": used_hint_this_attempt,
				"shaded_regular_count": sr,
				"max_allowed_shaded": max_allowed_shaded,
				"shade_seeker_count": shade_seeker_balconies.size(),
				"sun_preset": sun_preset,
				"has_locked_core": has_core,
				"is_daily_mode": is_daily_mode,
				"light_tunnel_count": int(win_status["light_tunnel_count"]),
			})
			SoundManager.play_puzzle_solved()
			level_cleared.emit({
				"stars": stars,
				"moves_count": moves_count,
				"par_moves": par_moves,
				"newly_unlocked": newly,
				"light_tunnel_count": int(win_status["light_tunnel_count"]),
			})
		elif is_out_of_moves:
			SoundManager.play_warning()
			out_of_moves_triggered.emit()

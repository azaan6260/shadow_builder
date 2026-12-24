extends Node

## Autoload: Loads all 20 exported levels verbatim from res://data/levels.json
## plus sun presets, facade themes, camera presets, achievements, and Daily Challenge generation.

const DATA_PATH := "res://data/levels.json"

var levels: Array[Dictionary] = []
var sun_presets: Dictionary = {}
var glass_themes: Dictionary = {}
var camera_presets: Array[Dictionary] = []
var achievements: Array[Dictionary] = []
var constants: Dictionary = {}
var _loaded := false


func _ready() -> void:
	ensure_loaded()


func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(DATA_PATH):
		push_error("LevelRepository: Missing %s" % DATA_PATH)
		return
	var text := FileAccess.get_file_as_string(DATA_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("LevelRepository: Failed to parse %s" % DATA_PATH)
		return
	constants = parsed.get("constants", {})
	sun_presets = parsed.get("sun_presets", {})
	glass_themes = parsed.get("glass_themes", {})
	for cp in parsed.get("camera_presets", []):
		camera_presets.append(cp)
	for ach in parsed.get("achievements", []):
		achievements.append(ach)
	for raw_lvl in parsed.get("levels", []):
		levels.append(_normalize_level(raw_lvl))


func _normalize_level(raw: Dictionary) -> Dictionary:
	var windows: Array[Vector2i] = []
	for wc in raw.get("windowCoordinates", []):
		windows.append(Vector2i(int(wc[0]), int(wc[1])))

	var allowed: Array[Vector2i] = []
	for fc in raw.get("allowedFloorCells", []):
		allowed.append(Vector2i(int(fc[0]), int(fc[1])))

	var vips: Array[Vector2i] = []
	for v in raw.get("vipBalconies", []):
		vips.append(Vector2i(int(v[0]), int(v[1])))

	var seekers: Array[Vector2i] = []
	for s in raw.get("shadeSeekerBalconies", []):
		seekers.append(Vector2i(int(s[0]), int(s[1])))

	var pieces: Array[Dictionary] = []
	for rp in raw.get("pieces", []):
		var dims_a: Array = rp.get("dims", [1, 1, 1])
		var base_a: Array = rp.get("baseDims", dims_a)
		var rot_a: Array = rp.get("rotation", [0.0, 0.0, 0.0])
		var trot_a: Array = rp.get("targetRotation", rot_a)
		var init_a: Array = rp.get("initialPosition", [0, 0, 3])
		var tgt_a: Array = rp.get("targetPosition", init_a)
		pieces.append({
			"id": str(rp.get("id", "")),
			"name": str(rp.get("name", "Module")),
			"shape": str(rp.get("shape", "cube")),
			"dims": Vector3i(int(dims_a[0]), int(dims_a[1]), int(dims_a[2])),
			"base_dims": Vector3i(int(base_a[0]), int(base_a[1]), int(base_a[2])),
			"rotation": Vector3(float(rot_a[0]), float(rot_a[1]), float(rot_a[2])),
			"target_rotation": Vector3(float(trot_a[0]), float(trot_a[1]), float(trot_a[2])),
			"position": Vector3i(int(init_a[0]), int(init_a[1]), int(init_a[2])),
			"initial_position": Vector3i(int(init_a[0]), int(init_a[1]), int(init_a[2])),
			"target_position": Vector3i(int(tgt_a[0]), int(tgt_a[1]), int(tgt_a[2])),
			"accent_color": str(rp.get("accentColor", "#38bdf8")),
			"is_locked": bool(rp.get("isLocked", false)),
		})

	var sp_arr: Array = raw.get("sunPosition", [0.0, 10.07, 12.0])
	return {
		"id": str(raw.get("id", "")),
		"number": str(raw.get("number", "01")),
		"title": str(raw.get("title", "Level")),
		"subtitle": str(raw.get("subtitle", "")),
		"window_coordinates": windows,
		"allowed_floor_cells": allowed,
		"max_height": int(raw.get("maxHeight", 5)),
		"max_allowed_shaded": int(raw.get("maxAllowedShaded", 0)),
		"vip_balconies": vips,
		"shade_seeker_balconies": seekers,
		"par_moves": int(raw.get("parMoves", 20)),
		"max_moves": int(raw.get("maxMoves", 32)),
		"sun_preset": str(raw.get("sunPreset", "noon")),
		"sun_position": Vector3(float(sp_arr[0]), float(sp_arr[1]), float(sp_arr[2])),
		"is_daily_challenge": bool(raw.get("isDailyChallenge", false)),
		"daily_date_key": str(raw.get("dailyDateKey", "")),
		"pieces": pieces,
	}


func get_level_by_id(level_id: String) -> Dictionary:
	ensure_loaded()
	for lvl in levels:
		if lvl["id"] == level_id:
			return lvl
	return levels[0] if levels.size() > 0 else {}


func get_level_index(level_id: String) -> int:
	ensure_loaded()
	for i in range(levels.size()):
		if levels[i]["id"] == level_id:
			return i
	return 0


func get_sun_preset_config(preset_id: String) -> Dictionary:
	ensure_loaded()
	return sun_presets.get(preset_id, sun_presets.get("noon", {}))


func get_sun_position(preset_id: String) -> Vector3:
	var cfg := get_sun_preset_config(preset_id)
	var lp: Array = cfg.get("lightPosition", [0.0, 10.07, 12.0])
	return Vector3(float(lp[0]), float(lp[1]), float(lp[2]))


func get_today_date_key() -> String:
	var dt := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [dt["year"], dt["month"], dt["day"]]


func get_daily_challenge_level(date_key: String = "") -> Dictionary:
	ensure_loaded()
	var dk := date_key if date_key != "" else get_today_date_key()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("prismgrid-daily-" + dk)

	var base_idx := clampi(3 + rng.randi_range(0, 15), 0, maxi(0, levels.size() - 1))
	var base: Dictionary = levels[base_idx].duplicate(true)
	var sun_pool := ["morning", "afternoon", "morning", "afternoon", "noon"]
	var sun_preset: String = sun_pool[rng.randi_range(0, sun_pool.size() - 1)]
	var sun_pos := get_sun_position(sun_preset)

	var max_h: int = base["max_height"]
	var max_ditch := 1 if rng.randf() < 0.55 else 0
	var seeker_count := 2 if rng.randf() < 0.5 else 1
	var vip_count := clampi(int(floor(float(base["window_coordinates"].size()) * 0.28)), 3, 5)
	var seed_offset := 1 + rng.randi_range(0, 10)

	var roles := _assign_balcony_roles_for_sun(
		base["window_coordinates"],
		base["allowed_floor_cells"],
		max_h,
		max_ditch,
		vip_count,
		seeker_count,
		sun_pos,
		seed_offset
	)

	var daily_pieces: Array[Dictionary] = []
	for p in base["pieces"]:
		var np: Dictionary = p.duplicate(true)
		np["id"] = "daily-%s-%s" % [dk, p["id"]]
		np["is_locked"] = false
		np["position"] = p["initial_position"]
		daily_pieces.append(np)

	var staging_count := 0
	for p in daily_pieces:
		if p["initial_position"].z >= PuzzleRules.STAGING_Z_MIN:
			staging_count += 1
	var central_count := daily_pieces.size() - staging_count
	var par_moves := staging_count + int(ceil(float(central_count) * 0.75)) + 4 + (1 if seeker_count > 0 else 0)

	base["id"] = "daily-" + dk
	base["number"] = "DAILY"
	base["title"] = "Daily: " + base["title"].substr(4 if base["title"].length() > 4 else 0)
	base["subtitle"] = "Daily Architect Challenge (%s)" % dk
	base["max_allowed_shaded"] = max_ditch
	base["vip_balconies"] = roles["vip"]
	base["shade_seeker_balconies"] = roles["seekers"]
	base["sun_preset"] = sun_preset
	base["sun_position"] = sun_pos
	base["par_moves"] = par_moves
	base["max_moves"] = par_moves + 11
	base["is_daily_challenge"] = true
	base["daily_date_key"] = dk
	base["pieces"] = daily_pieces
	return base


func _assign_balcony_roles_for_sun(
	windows: Array,
	allowed_cells: Array,
	max_h: int,
	max_ditch: int,
	vip_count: int,
	seeker_count: int,
	sun_pos: Vector3,
	seed_offset: int
) -> Dictionary:
	var info: Array[Dictionary] = []
	for wc in windows:
		var best_col := 9999
		var can_shade := false
		for fc in allowed_cells:
			for y in range(max_h):
				var probe: Array[Dictionary] = [{
					"id": "probe", "pieceId": "probe", "shape": "cube",
					"x": fc.x, "y": y, "z": fc.y, "visible": true,
				}]
				if not PuzzleRules.is_balcony_shaded_by_blocks(wc.x, wc.y, probe, sun_pos):
					continue
				can_shade = true
				var col := 0
				for ow in windows:
					if ow == wc:
						continue
					if PuzzleRules.is_balcony_shaded_by_blocks(ow.x, ow.y, probe, sun_pos):
						col += 1
				if col < best_col:
					best_col = col
		info.append({"coord": wc, "can_shade": can_shade, "best_col": best_col})

	var targetable := info.filter(func(b): return b["can_shade"] and b["best_col"] <= 1)
	targetable.sort_custom(func(a, b):
		if a["best_col"] != b["best_col"]:
			return a["best_col"] < b["best_col"]
		return a["coord"].y < b["coord"].y
	)
	var rotated_t := _rotate_array(targetable, seed_offset)
	var seekers: Array[Vector2i] = []
	var used := {}
	for cand in rotated_t:
		if seekers.size() >= seeker_count:
			break
		var wc: Vector2i = cand["coord"]
		if seekers.size() > 0 and seekers.any(func(s): return s.x == wc.x) and rotated_t.size() > seeker_count:
			continue
		seekers.append(wc)
		used["%d-%d" % [wc.x, wc.y]] = true

	var vip_pool := info.filter(func(b): return not used.has("%d-%d" % [b["coord"].x, b["coord"].y]))
	vip_pool.sort_custom(func(a, b):
		if a["can_shade"] != b["can_shade"]:
			return a["can_shade"]
		return a["coord"].y > b["coord"].y
	)
	var rotated_v := _rotate_array(vip_pool, seed_offset)
	var vips: Array[Vector2i] = []
	for cand in rotated_v:
		if vips.size() >= vip_count:
			break
		var rem_regular := windows.size() - seekers.size() - (vips.size() + 1)
		if max_ditch > 0 and rem_regular < 2:
			break
		vips.append(cand["coord"])

	return {"vip": vips, "seekers": seekers}


func _rotate_array(arr: Array, offset: int) -> Array:
	if offset <= 0 or arr.size() <= 1:
		return arr
	var k := offset % arr.size()
	var out: Array = []
	for i in range(k, arr.size()):
		out.append(arr[i])
	for i in range(k):
		out.append(arr[i])
	return out

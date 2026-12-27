extends Node

## Autoload: Persistent save store backed by user://prismgrid_save.json.
## Tracks campaign stars/moves, Daily Challenge streak, architect rank, facade theme,
## crane speed mode, audio channel mix, and unlocked achievements.

const SAVE_PATH := "user://prismgrid_save.json"

const ARCHITECT_RANKS := [
	{"min_stars": 0, "title": "Junior Drafter"},
	{"min_stars": 10, "title": "Site Engineer"},
	{"min_stars": 24, "title": "Urban Planner"},
	{"min_stars": 40, "title": "Lead Architect"},
	{"min_stars": 54, "title": "Skyline Grandmaster"},
	{"min_stars": 75, "title": "Master Urbanist"},
	{"min_stars": 100, "title": "Solar Sovereign"},
]

var level_progress: Dictionary = {}
var daily_progress: Dictionary = {
	"completed_dates": [],
	"best_stars_by_date": {},
	"best_moves_by_date": {},
	"current_streak": 0,
	"best_streak": 0,
}
var unlocked_achievements: Array[String] = []
var selected_theme: String = "cyan"
var crane_speed_mode: String = "brisk"
var haptics_enabled: bool = true
var is_muted: bool = false
var tutorial_completed: bool = false
var audio_mix: Dictionary = {
	"crane_sfx_enabled": true,
	"voice_enabled": true,
	"ambience_enabled": true,
}
var _last_haptic_ms: int = -1000


func _ready() -> void:
	load_all()


func load_all() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var text := FileAccess.get_file_as_string(SAVE_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var lp: Variant = parsed.get("level_progress", {})
	if typeof(lp) == TYPE_DICTIONARY:
		level_progress = lp
	var dp: Variant = parsed.get("daily_progress", {})
	if typeof(dp) == TYPE_DICTIONARY and (dp as Dictionary).size() > 0:
		daily_progress = dp
	unlocked_achievements.clear()
	var ua: Variant = parsed.get("unlocked_achievements", [])
	if typeof(ua) == TYPE_ARRAY:
		for id in ua:
			unlocked_achievements.append(str(id))
	selected_theme = str(parsed.get("selected_theme", "cyan"))
	crane_speed_mode = str(parsed.get("crane_speed_mode", "brisk"))
	haptics_enabled = bool(parsed.get("haptics_enabled", true))
	is_muted = bool(parsed.get("is_muted", false))
	tutorial_completed = bool(parsed.get("tutorial_completed", false))
	var am: Variant = parsed.get("audio_mix", {})
	if typeof(am) == TYPE_DICTIONARY and (am as Dictionary).size() > 0:
		var amd := am as Dictionary
		audio_mix = {
			"crane_sfx_enabled": bool(amd.get("crane_sfx_enabled", true)),
			"voice_enabled": bool(amd.get("voice_enabled", true)),
			"ambience_enabled": bool(amd.get("ambience_enabled", true)),
		}


func save_all() -> void:
	var payload := {
		"level_progress": level_progress,
		"daily_progress": daily_progress,
		"unlocked_achievements": unlocked_achievements,
		"selected_theme": selected_theme,
		"crane_speed_mode": crane_speed_mode,
		"haptics_enabled": haptics_enabled,
		"is_muted": is_muted,
		"tutorial_completed": tutorial_completed,
		"audio_mix": audio_mix,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(payload, "\t"))
		f.close()


func calculate_star_rating(moves_count: int, par_moves: int, shaded_regular: int, max_allowed_shaded: int) -> int:
	var within_par := moves_count <= par_moves
	var within_two := moves_count <= par_moves + 5
	var clean_shade := shaded_regular <= max_allowed_shaded
	if within_par and clean_shade:
		return 3
	if within_two:
		return 2
	return 1


func get_total_earned_stars() -> int:
	var total := 0
	for rec in level_progress.values():
		total += int(rec.get("best_stars", 0))
	return total


func get_career_star_points() -> int:
	var completed: Array = daily_progress.get("completed_dates", [])
	return get_total_earned_stars() + completed.size() * 2


func get_architect_rank() -> Dictionary:
	var score := get_career_star_points()
	var tier := 0
	for i in range(ARCHITECT_RANKS.size()):
		if score >= int(ARCHITECT_RANKS[i]["min_stars"]):
			tier = i
	var next_title := ""
	var stars_to_next := 0
	if tier + 1 < ARCHITECT_RANKS.size():
		next_title = str(ARCHITECT_RANKS[tier + 1]["title"])
		stars_to_next = maxi(0, int(ARCHITECT_RANKS[tier + 1]["min_stars"]) - score)
	return {
		"title": str(ARCHITECT_RANKS[tier]["title"]),
		"tier": tier + 1,
		"next_title": next_title,
		"stars_to_next": stars_to_next,
	}


func save_level_completion(level_id: String, stars: int, moves_count: int) -> void:
	var existing: Dictionary = level_progress.get(level_id, {})
	var best_stars := maxi(int(existing.get("best_stars", 0)), stars)
	var best_moves := mini(int(existing.get("best_moves", moves_count)), moves_count) if existing.size() > 0 else moves_count
	level_progress[level_id] = {
		"best_stars": best_stars,
		"best_moves": best_moves,
		"completed_at": int(Time.get_unix_time_from_system()),
	}
	save_all()


func save_daily_completion(date_key: String, stars: int, moves_count: int) -> void:
	var dates: Array = daily_progress.get("completed_dates", []).duplicate()
	if not dates.has(date_key):
		dates.append(date_key)
	dates.sort()

	var bs: Dictionary = daily_progress.get("best_stars_by_date", {}).duplicate()
	var bm: Dictionary = daily_progress.get("best_moves_by_date", {}).duplicate()
	bs[date_key] = maxi(int(bs.get(date_key, 0)), stars)
	bm[date_key] = mini(int(bm.get(date_key, moves_count)), moves_count) if bm.has(date_key) else moves_count

	var best_streak := maxi(int(daily_progress.get("best_streak", 0)), dates.size() if dates.size() == 1 else _calc_best_streak(dates))
	daily_progress = {
		"completed_dates": dates,
		"best_stars_by_date": bs,
		"best_moves_by_date": bm,
		"current_streak": _calc_current_streak(dates, date_key),
		"best_streak": best_streak,
	}
	save_all()


func _date_to_days(date_key: String) -> int:
	var parts := date_key.split("-")
	if parts.size() != 3:
		return 0
	return int(floor(float(Time.get_unix_time_from_datetime_dict({
		"year": int(parts[0]), "month": int(parts[1]), "day": int(parts[2]),
		"hour": 0, "minute": 0, "second": 0,
	})) / 86400.0))


func _calc_best_streak(dates: Array) -> int:
	var best := 0
	var run := 0
	var prev := -999999
	for dk in dates:
		var day := _date_to_days(str(dk))
		if day == prev + 1:
			run += 1
		else:
			run = 1
		prev = day
		if run > best:
			best = run
	return best


func _calc_current_streak(dates: Array, today_key: String) -> int:
	if dates.is_empty():
		return 0
	var today := _date_to_days(today_key)
	var last := _date_to_days(str(dates[-1]))
	if last != today and last != today - 1:
		return 0
	var streak := 1
	for i in range(dates.size() - 2, -1, -1):
		if _date_to_days(str(dates[i])) == _date_to_days(str(dates[i + 1])) - 1:
			streak += 1
		else:
			break
	return streak


func evaluate_and_unlock_achievements(ctx: Dictionary) -> Array[Dictionary]:
	var candidates: Array[String] = ["first-permit"]
	if int(ctx.get("earned_stars", 1)) == 3:
		candidates.append("three-star-par")
	if int(ctx.get("shade_seeker_count", 0)) > 0:
		candidates.append("shade-engineer")
	if int(ctx.get("max_allowed_shaded", 0)) > 0 and int(ctx.get("shaded_regular_count", 0)) > 0:
		candidates.append("ditch-tactician")
	if not bool(ctx.get("used_undo", false)) and not bool(ctx.get("used_hint", false)):
		candidates.append("pure-architect")
	if str(ctx.get("sun_preset", "noon")) != "noon":
		candidates.append("solar-shift-master")
	if bool(ctx.get("has_locked_core", false)):
		candidates.append("core-cantilever")
	if bool(ctx.get("is_daily_mode", false)):
		candidates.append("daily-devotee")
	if int(daily_progress.get("current_streak", 0)) >= 3:
		candidates.append("streak-builder")
	if get_total_earned_stars() >= 30:
		candidates.append("skyline-legend")
	if int(ctx.get("light_tunnel_count", 0)) > 0:
		candidates.append("light-tunnel-master")

	var newly: Array[Dictionary] = []
	for id in candidates:
		if not unlocked_achievements.has(id):
			unlocked_achievements.append(id)
			for ach in LevelRepository.achievements:
				if str(ach.get("id", "")) == id:
					newly.append(ach)
					break
	if newly.size() > 0:
		save_all()
	return newly


func set_theme(theme_id: String) -> bool:
	var cfg: Dictionary = LevelRepository.glass_themes.get(theme_id, {})
	if cfg.is_empty():
		return false
	if get_career_star_points() < int(cfg.get("unlockStars", 0)):
		return false
	selected_theme = theme_id
	save_all()
	return true


func set_crane_speed(mode: String) -> void:
	if mode in ["cinematic", "brisk", "express"]:
		crane_speed_mode = mode
		save_all()


func toggle_audio_channel(channel: String) -> void:
	if audio_mix.has(channel):
		audio_mix[channel] = not bool(audio_mix[channel])
		save_all()


func toggle_haptics() -> void:
	haptics_enabled = not haptics_enabled
	save_all()
	if haptics_enabled:
		trigger_haptic(24)


func trigger_haptic(duration_ms: int = 20) -> void:
	if not haptics_enabled:
		return
	if OS.has_feature("mobile"):
		var now_ms := Time.get_ticks_msec()
		if now_ms - _last_haptic_ms < 55:
			return
		_last_haptic_ms = now_ms
		Input.vibrate_handheld(clampi(duration_ms, 16, 85))


func mark_tutorial_completed() -> void:
	if not tutorial_completed:
		tutorial_completed = true
		save_all()


func reset_tutorial() -> void:
	tutorial_completed = false
	save_all()


func get_first_incomplete_level_id() -> String:
	for lvl in LevelRepository.levels:
		var lid := str(lvl["id"])
		if not level_progress.has(lid):
			return lid
	return str(LevelRepository.levels[0]["id"]) if LevelRepository.levels.size() > 0 else ""


func build_share_scorecard_text(ctx: Dictionary) -> String:
	var stars := int(ctx.get("earned_stars", 1))
	var star_bar := "★".repeat(stars) + "☆".repeat(3 - stars)
	var rank_title := str(get_architect_rank()["title"])
	return "\n".join([
		"Solar Block — %s" % str(ctx.get("level_title", "")),
		"Rating: %s | Moves: %d/%d Par" % [star_bar, int(ctx.get("moves_count", 0)), int(ctx.get("par_moves", 0))],
		"Site: %dF Cap | %s | %d/%d Balconies Happy" % [
			int(ctx.get("max_height", 5)),
			str(ctx.get("sun_label", "Noon")),
			int(ctx.get("happy_balconies", 0)),
			int(ctx.get("total_balconies", 0)),
		],
		"Rank: %s" % rank_title,
	])

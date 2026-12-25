class_name ProceduralTextures
extends RefCounted

## Generates crisp, lightweight, uncompressed RGBA8 ImageTextures at runtime
## for realistic architectural facades, paved concrete, weathered asphalt, grass,
## and bark — safe across every Android Vulkan GPU with zero external asset bloat.

static var _cache: Dictionary = {}


static func _hash(x: int, y: int, seed_val: int) -> float:
	var n := (x * 374761393 + y * 668265263 + seed_val * 1442695041) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n & 0xFFFF) / 65535.0


static func _tex_from_image(key: String, img: Image) -> ImageTexture:
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func get_asphalt_texture() -> ImageTexture:
	var key := "asphalt"
	if _cache.has(key):
		return _cache[key]
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in range(s):
		for x in range(s):
			var n1 := _hash(x, y, 11)
			var n2 := _hash(x >> 2, y >> 2, 23)
			var v := 0.14 + n1 * 0.055 + n2 * 0.03
			img.set_pixel(x, y, Color(v, v + 0.008, v + 0.022, 1.0))
	return _tex_from_image(key, img)


static func get_paver_texture(base_col: Color, line_col: Color, tiles: int = 4) -> ImageTexture:
	var key := "paver_%s_%s_%d" % [base_col.to_html(false), line_col.to_html(false), tiles]
	if _cache.has(key):
		return _cache[key]
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var step := maxi(8, s / tiles)
	for y in range(s):
		for x in range(s):
			var tx := x % step
			var ty := y % step
			var is_joint := tx < 2 or ty < 2
			if is_joint:
				img.set_pixel(x, y, line_col)
			else:
				var grain := (_hash(x, y, 37) - 0.5) * 0.05
				var tile_var := (_hash(x / step, y / step, 53) - 0.5) * 0.06
				var c := Color(
					clampf(base_col.r + grain + tile_var, 0.0, 1.0),
					clampf(base_col.g + grain + tile_var, 0.0, 1.0),
					clampf(base_col.b + grain + tile_var, 0.0, 1.0),
					1.0
				)
				img.set_pixel(x, y, c)
	return _tex_from_image(key, img)


static func get_grass_texture() -> ImageTexture:
	var key := "grass"
	if _cache.has(key):
		return _cache[key]
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in range(s):
		for x in range(s):
			var n1 := _hash(x, y, 71)
			var n2 := _hash(x >> 2, y >> 2, 83)
			var stripe := 0.025 if ((x / 16) % 2 == 0) else -0.015
			var r := clampf(0.18 + n1 * 0.07 + n2 * 0.06 + stripe, 0.0, 1.0)
			var g := clampf(0.42 + n1 * 0.14 + n2 * 0.09 + stripe, 0.0, 1.0)
			var b := clampf(0.13 + n1 * 0.04 + n2 * 0.03, 0.0, 1.0)
			img.set_pixel(x, y, Color(r, g, b, 1.0))
	return _tex_from_image(key, img)


static func get_facade_texture(wall_col: Color, glass_col: Color, cols: int, rows: int, seed_val: int) -> ImageTexture:
	var key := "facade_%s_%s_%d_%d_%d" % [wall_col.to_html(false), glass_col.to_html(false), cols, rows, seed_val]
	if _cache.has(key):
		return _cache[key]
	var w := 128
	var h := 192
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var cw := maxf(8.0, float(w) / float(cols))
	var rh := maxf(10.0, float(h) / float(rows))
	for y in range(h):
		var ri := int(float(y) / rh)
		var ly := fmod(float(y), rh) / rh
		for x in range(w):
			var ci := int(float(x) / cw)
			var lx := fmod(float(x), cw) / cw
			var noise := (_hash(x, y, seed_val) - 0.5) * 0.035
			var in_win := lx > 0.14 and lx < 0.86 and ly > 0.18 and ly < 0.80
			if in_win:
				# Realistic reflective sky-tinted glass with occasional warm interior rooms & blinds
				var room_seed := _hash(ci, ri, seed_val + 9)
				var is_mullion := absf(lx - 0.5) < 0.038
				if is_mullion:
					img.set_pixel(x, y, wall_col.darkened(0.32))
				elif room_seed > 0.80:
					# Warm sunlit interior glow
					var warm := Color("#fde68a").lerp(glass_col, 0.28 + ly * 0.25)
					img.set_pixel(x, y, warm)
				elif room_seed < 0.20 and ly < 0.45:
					# Interior Venetian blind shade
					img.set_pixel(x, y, wall_col.lightened(0.18).darkened(0.08))
				else:
					# Sky-to-ground gradient reflection on glass pane
					var refl := glass_col.lightened(0.28 * (1.0 - ly)).darkened(0.18 * ly)
					# Subtle diagonal sun highlight
					if absf((lx - 0.2) - (ly - 0.2) * 0.65) < 0.09:
						refl = refl.lightened(0.22)
					img.set_pixel(x, y, refl)
			else:
				var col := wall_col
				# Horizontal concrete floor spandrel ledge
				if ly < 0.10:
					col = wall_col.darkened(0.14)
				elif ly > 0.80 and ly < 0.87:
					col = wall_col.lightened(0.10) # Window sill
				img.set_pixel(x, y, Color(
					clampf(col.r + noise, 0.0, 1.0),
					clampf(col.g + noise, 0.0, 1.0),
					clampf(col.b + noise, 0.0, 1.0),
					1.0
				))
	return _tex_from_image(key, img)

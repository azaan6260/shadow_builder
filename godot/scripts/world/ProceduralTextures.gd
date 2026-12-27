class_name ProceduralTextures
extends RefCounted

## Generates crisp, lightweight, uncompressed RGBA8 ImageTextures at runtime
## for realistic architectural facades (with recessed multi-pane windows, sills,
## lintels, blinds, curtains & ground-floor storefronts/doors), travertine pavers,
## weathered asphalt, and lush grass — safe across every Android GPU.

static var _cache: Dictionary = {}


static func _hash(x: int, y: int, seed_val: int) -> float:
	var n := (x * 374761393 + y * 668265263 + seed_val * 1442695041) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n & 0xFFFF) / 65535.0


static func _tex_from_image(key: String, img: Image) -> ImageTexture:
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func get_asphalt_texture() -> ImageTexture:
	var key := "asphalt_v2"
	if _cache.has(key):
		return _cache[key]
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in range(s):
		for x in range(s):
			var n1 := _hash(x, y, 11)
			var n2 := _hash(x >> 2, y >> 2, 23)
			var n3 := _hash(x >> 4, y >> 4, 41)
			var v := 0.16 + n1 * 0.045 + n2 * 0.028 + n3 * 0.015
			img.set_pixel(x, y, Color(v, v + 0.006, v + 0.018, 1.0))
	return _tex_from_image(key, img)


static func get_paver_texture(base_col: Color, line_col: Color, tiles: int = 4) -> ImageTexture:
	var key := "paver_v2_%s_%s_%d" % [base_col.to_html(false), line_col.to_html(false), tiles]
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
			var is_bevel := (not is_joint) and (tx == 2 or ty == 2)
			if is_joint:
				img.set_pixel(x, y, line_col)
			else:
				var grain := (_hash(x, y, 37) - 0.5) * 0.042
				var tile_var := (_hash(x / step, y / step, 53) - 0.5) * 0.055
				var bev := 0.035 if is_bevel else 0.0
				var c := Color(
					clampf(base_col.r + grain + tile_var + bev, 0.0, 1.0),
					clampf(base_col.g + grain + tile_var + bev, 0.0, 1.0),
					clampf(base_col.b + grain + tile_var + bev, 0.0, 1.0),
					1.0
				)
				img.set_pixel(x, y, c)
	return _tex_from_image(key, img)


static func get_grass_texture() -> ImageTexture:
	var key := "grass_v2"
	if _cache.has(key):
		return _cache[key]
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in range(s):
		for x in range(s):
			var n1 := _hash(x, y, 71)
			var n2 := _hash(x >> 2, y >> 2, 83)
			var stripe := 0.022 if ((x / 16) % 2 == 0) else -0.014
			var r := clampf(0.19 + n1 * 0.06 + n2 * 0.05 + stripe, 0.0, 1.0)
			var g := clampf(0.43 + n1 * 0.12 + n2 * 0.08 + stripe, 0.0, 1.0)
			var b := clampf(0.14 + n1 * 0.04 + n2 * 0.03, 0.0, 1.0)
			img.set_pixel(x, y, Color(r, g, b, 1.0))
	return _tex_from_image(key, img)


static func get_stucco_texture(base_col: Color, seed_val: int) -> ImageTexture:
	var key := "stucco_v1_%s_%d" % [base_col.to_html(false), seed_val]
	if _cache.has(key):
		return _cache[key]
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in range(s):
		var course := -0.028 if (y % 32 == 0) else (0.012 if (y % 32 == 1) else 0.0)
		var row := y / 32
		for x in range(s):
			var fine := (_hash(x, y, seed_val) - 0.5) * 0.032
			var macro := (_hash(x >> 3, y >> 3, seed_val + 17) - 0.5) * 0.028
			var offset_x := (x + (row % 2) * 32) % 64
			var seam := -0.022 if offset_x == 0 else 0.0
			var block_var := (_hash((x + (row % 2) * 32) / 64, row, seed_val + 43) - 0.5) * 0.024
			var d := fine + macro + course + seam + block_var
			img.set_pixel(x, y, Color(
				clampf(base_col.r + d, 0.0, 1.0),
				clampf(base_col.g + d, 0.0, 1.0),
				clampf(base_col.b + d, 0.0, 1.0),
				1.0
			))
	return _tex_from_image(key, img)


static func get_brick_texture(base_col: Color, mortar_col: Color, seed_val: int) -> ImageTexture:
	var key := "brick_v1_%s_%s_%d" % [base_col.to_html(false), mortar_col.to_html(false), seed_val]
	if _cache.has(key):
		return _cache[key]
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var bh := 16
	var bw := 32
	for y in range(s):
		var row := y / bh
		var ly := y % bh
		var x_shift := (row % 2) * (bw / 2)
		for x in range(s):
			var sx := x + x_shift
			var col_i := sx / bw
			var lx := sx % bw
			if ly < 2 or lx < 2:
				var mn := (_hash(x, y, seed_val + 5) - 0.5) * 0.025
				img.set_pixel(x, y, Color(
					clampf(mortar_col.r + mn, 0.0, 1.0),
					clampf(mortar_col.g + mn, 0.0, 1.0),
					clampf(mortar_col.b + mn, 0.0, 1.0),
					1.0
				))
			else:
				var brick_var := (_hash(col_i, row, seed_val + 29) - 0.5) * 0.075
				var warm_shift := (_hash(col_i, row, seed_val + 61) - 0.5) * 0.025
				var grain := (_hash(x, y, seed_val + 97) - 0.5) * 0.032
				var bev := 0.022 if (ly == 2 or lx == 2) else (-0.018 if (ly == bh - 1) else 0.0)
				img.set_pixel(x, y, Color(
					clampf(base_col.r + brick_var + warm_shift + grain + bev, 0.0, 1.0),
					clampf(base_col.g + brick_var * 0.85 + grain + bev, 0.0, 1.0),
					clampf(base_col.b + brick_var * 0.7 - warm_shift + grain + bev, 0.0, 1.0),
					1.0
				))
	return _tex_from_image(key, img)


static func get_lobby_stone_texture(base_col: Color, seed_val: int) -> ImageTexture:
	var key := "lobby_stone_v1_%s_%d" % [base_col.to_html(false), seed_val]
	if _cache.has(key):
		return _cache[key]
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in range(s):
		var row := y / 24
		var ly := y % 24
		for x in range(s):
			var sx := x + (row % 2) * 24
			var lx := sx % 48
			if ly < 2 or lx < 2:
				img.set_pixel(x, y, base_col.darkened(0.22))
			else:
				var bv := (_hash(sx / 48, row, seed_val + 19) - 0.5) * 0.045
				var g := (_hash(x, y, seed_val + 7) - 0.5) * 0.028
				var bev := 0.024 if (ly == 2 or lx == 2) else 0.0
				img.set_pixel(x, y, Color(
					clampf(base_col.r + bv + g + bev, 0.0, 1.0),
					clampf(base_col.g + bv + g + bev, 0.0, 1.0),
					clampf(base_col.b + bv + g + bev, 0.0, 1.0),
					1.0
				))
	return _tex_from_image(key, img)


static func get_facade_texture(wall_col: Color, glass_col: Color, cols: int, rows: int, seed_val: int) -> ImageTexture:
	var key := "facade_v2_%s_%s_%d_%d_%d" % [wall_col.to_html(false), glass_col.to_html(false), cols, rows, seed_val]
	if _cache.has(key):
		return _cache[key]
	var w := 256
	var h := 384
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var cw := maxf(16.0, float(w) / float(cols))
	var rh := maxf(24.0, float(h) / float(rows))
	var frame_col := Color("#2f3640").lerp(wall_col.darkened(0.55), 0.25)
	var sill_col := wall_col.lightened(0.18)
	var ao_col := wall_col.darkened(0.32)
	var lintel_col := wall_col.lightened(0.10)
	var curtain_col := Color("#f1ece4")
	var sky_tint := Color("#b7daf2")

	for y in range(h):
		var ri := int(float(y) / rh)
		var ly := fmod(float(y), rh) / rh
		for x in range(w):
			var ci := int(float(x) / cw)
			var lx := fmod(float(x), cw) / cw
			# Architectural stucco / subtle panel seam noise
			var fine := (_hash(x, y, seed_val) - 0.5) * 0.028
			var macro := (_hash(x >> 3, y >> 3, seed_val + 17) - 0.5) * 0.032
			var subtle_course := -0.025 if (y % int(maxf(8.0, rh * 0.25)) == 0) else 0.0

			var win_l := 0.16
			var win_r := 0.84
			var win_t := 0.20
			var win_b := 0.78
			var in_outer := lx >= win_l and lx <= win_r and ly >= win_t and ly <= win_b
			var in_frame := lx >= win_l + 0.04 and lx <= win_r - 0.04 and ly >= win_t + 0.05 and ly <= win_b - 0.04
			var in_glass := lx >= win_l + 0.075 and lx <= win_r - 0.075 and ly >= win_t + 0.085 and ly <= win_b - 0.075

			if in_glass:
				var room_seed := _hash(ci, ri, seed_val + 9)
				var is_mullion := absf(lx - 0.5) < 0.028
				var is_transom := absf(ly - 0.38) < 0.024
				# Inner glass recess shadow along top & left panes
				var recess := 0.72 if (ly < win_t + 0.13 or lx < win_l + 0.115) else 1.0
				if is_mullion or is_transom:
					img.set_pixel(x, y, frame_col)
				else:
					var u := (lx - (win_l + 0.075)) / (win_r - win_l - 0.15)
					var v := (ly - (win_t + 0.085)) / (win_b - win_t - 0.16)
					var base_glass := sky_tint.lerp(glass_col.darkened(0.28), v * 0.82 + 0.12)
					# Subtle diagonal sun reflection streak
					var diag := absf((u * 0.85 + 0.05) - (v * 0.75 + 0.12))
					if diag < 0.11:
						base_glass = base_glass.lerp(Color("#e8f4fc"), 0.42 * (1.0 - diag / 0.11))
					elif absf(u - 0.72) < 0.04 and v < 0.65:
						base_glass = base_glass.lerp(Color("#e0f2fe"), 0.18)

					if room_seed > 0.76:
						# Cozy warm interior glow behind glass
						var warm := Color("#f6d28b").lerp(Color("#8c5e38"), v * 0.55)
						base_glass = base_glass.lerp(warm, 0.58)
					elif room_seed < 0.28 and (u < 0.22 or u > 0.78):
						# Soft sheer side curtains
						var fold := 0.90 + 0.10 * sin(u * 38.0)
						base_glass = base_glass.lerp(curtain_col * fold, 0.72)
					elif room_seed >= 0.28 and room_seed < 0.45 and v < 0.42:
						# Half-lowered venetian blind
						var slat := 0.86 if (int(v * 26.0) % 2 == 0) else 0.72
						base_glass = base_glass.lerp(Color("#e5dfd5") * slat, 0.78)
					else:
						# Dark interior depth silhouette in lower pane
						if v > 0.58:
							base_glass = base_glass.darkened(0.18)

					img.set_pixel(x, y, Color(
						base_glass.r * recess,
						base_glass.g * recess,
						base_glass.b * recess,
						1.0
					))
			elif in_frame:
				# Crisp dark aluminum casement frame
				img.set_pixel(x, y, frame_col)
			elif in_outer:
				# Recessed masonry reveal shadow around window
				var reveal := ao_col if (ly < win_t + 0.06 or lx < win_l + 0.05) else wall_col.darkened(0.12)
				img.set_pixel(x, y, reveal)
			else:
				var col := wall_col
				# Floor spandrel ledge + AO shadow underneath
				if ly < 0.075:
					col = wall_col.lightened(0.14)
				elif ly < 0.12:
					col = ao_col
				# Subtle projecting window lintel above & pale stone sill + cast shadow below
				elif lx >= win_l - 0.04 and lx <= win_r + 0.04 and ly >= win_t - 0.045 and ly < win_t:
					col = lintel_col
				elif lx >= win_l - 0.05 and lx <= win_r + 0.05 and ly > win_b and ly <= win_b + 0.05:
					col = sill_col
				elif lx >= win_l - 0.03 and lx <= win_r + 0.03 and ly > win_b + 0.05 and ly <= win_b + 0.09:
					col = ao_col
				# Small architectural AC box beneath occasional windows
				elif room_has_ac(ci, ri, seed_val) and lx > 0.30 and lx < 0.70 and ly > 0.85 and ly < 0.96:
					var is_grille := lx > 0.34 and lx < 0.56 and ly > 0.87 and ly < 0.94 and ((y % 3) == 0)
					col = Color("#64748b") if is_grille else Color("#cbd5e1")
				# Subtle vertical pilaster seam at bay edges
				elif lx < 0.025 or lx > 0.975:
					col = wall_col.darkened(0.08)

				var d := fine + macro + subtle_course
				img.set_pixel(x, y, Color(
					clampf(col.r + d, 0.0, 1.0),
					clampf(col.g + d, 0.0, 1.0),
					clampf(col.b + d, 0.0, 1.0),
					1.0
				))
	return _tex_from_image(key, img)


static func room_has_ac(ci: int, ri: int, seed_val: int) -> bool:
	return _hash(ci, ri, seed_val + 91) > 0.84


static func get_ground_floor_texture(stone_col: Color, glass_col: Color, bays: int, seed_val: int) -> ImageTexture:
	var key := "ground_v2_%s_%s_%d_%d" % [stone_col.to_html(false), glass_col.to_html(false), bays, seed_val]
	if _cache.has(key):
		return _cache[key]
	var w := 256
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bw := maxf(24.0, float(w) / float(bays))
	var frame := Color("#262b33")
	var brass := Color("#d4a44c")
	var warm_lobby := Color("#ebd099")
	var plinth_col := stone_col.darkened(0.24)
	var mid_bay := bays / 2

	for y in range(h):
		var ly := float(y) / float(h)
		for x in range(w):
			var bi := int(float(x) / bw)
			var lx := fmod(float(x), bw) / bw
			var noise := (_hash(x, y, seed_val + 3) - 0.5) * 0.032
			var is_door_bay := bi == mid_bay
			var in_arch := lx > 0.12 and lx < 0.88 and ly > 0.18 and ly < (0.97 if is_door_bay else 0.84)
			var in_inner := lx > 0.17 and lx < 0.83 and ly > 0.24 and ly < (0.95 if is_door_bay else 0.80)

			if in_inner:
				if is_door_bay:
					# Recessed double glass lobby entrance doors with brass handles & warm interior light
					var is_stile := absf(lx - 0.50) < 0.032 or absf(ly - 0.38) < 0.028
					var is_handle := ly > 0.62 and ly < 0.72 and (absf(lx - 0.45) < 0.02 or absf(lx - 0.55) < 0.02)
					if is_stile:
						img.set_pixel(x, y, frame)
					elif is_handle:
						img.set_pixel(x, y, brass)
					else:
						var glow := warm_lobby.lerp(glass_col.darkened(0.35), clampf((ly - 0.24) * 1.1, 0.0, 0.85))
						img.set_pixel(x, y, glow)
				else:
					# Ground-floor storefront display window with warm interior & sky reflection
					var diag := absf((lx - 0.2) - (ly - 0.25) * 0.75)
					var gcol := glass_col.darkened(0.36).lerp(warm_lobby, 0.38 if ly > 0.48 else 0.14)
					if diag < 0.08:
						gcol = gcol.lerp(Color("#e2f2fc"), 0.35)
					if absf(lx - 0.5) < 0.022:
						gcol = frame
					img.set_pixel(x, y, gcol)
			elif in_arch:
				img.set_pixel(x, y, frame)
			else:
				var col := stone_col
				if ly < 0.10:
					col = stone_col.lightened(0.16) # Cornice top lip
				elif ly < 0.15:
					col = stone_col.darkened(0.24) # Under-cornice shadow
				elif ly > 0.88:
					col = plinth_col # Dressed stone curb plinth
				elif lx < 0.05 or lx > 0.95:
					col = stone_col.darkened(0.10) # Pilaster seam
				elif (y % 16) == 0:
					col = stone_col.darkened(0.12) # Ashlar stone course line
				img.set_pixel(x, y, Color(
					clampf(col.r + noise, 0.0, 1.0),
					clampf(col.g + noise, 0.0, 1.0),
					clampf(col.b + noise, 0.0, 1.0),
					1.0
				))
	return _tex_from_image(key, img)

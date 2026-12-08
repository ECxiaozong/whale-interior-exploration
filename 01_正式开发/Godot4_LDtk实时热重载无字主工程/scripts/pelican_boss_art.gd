extends Node
## 鹈鹕首领、鱼群、海胆、徽章、石柱封门与古代壁画的纯像素纹理工坊（100% ImageTexture，无矢量占位）。

static func _bake_rows(rows: Array, pal: Dictionary) -> ImageTexture:
	var h := rows.size()
	var w := String(rows[0]).length()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		var r: String = rows[y]
		for x in mini(w, r.length()):
			var ch := r[x]
			if pal.has(ch):
				img.set_pixel(x, y, pal[ch])
	return ImageTexture.create_from_image(img)

static func fish_tex() -> ImageTexture:
	var rows := [
		"....oooo......",
		"...ocHcco..o..",
		".oochHHccooc..",
		"ohHchWWcoooo..",
		"ooochccccco...",
		"...oocccoo....",
		"....ooooo....."
	]
	var pal := {
		".": Color(0, 0, 0, 0), "o": Color("#071324"),
		"c": Color("#4cd6e8"), "h": Color("#8ff6ff"),
		"H": Color("#c9feff"), "W": Color("#ffffff"),
	}
	return _bake_rows(rows, pal)

static func urchin_tex(primed := false) -> ImageTexture:
	var rows := [
		"......oo......",
		"..o...oo...o..",
		"...oo.dd.oo...",
		".oo.dmHHmd.oo.",
		"..odmHmmHmdo..",
		"oodmmHooHmmdoo",
		"oodmmHooHmmdoo",
		"..odmHmmHmdo..",
		".oo.dmHHmd.oo.",
		"...oo.dd.oo...",
		"..o...oo...o..",
		"......oo......"
	]
	var pal := {
		".": Color(0, 0, 0, 0),
		"o": Color("#1a0818") if not primed else Color("#4a1208"),
		"d": Color("#631d52") if not primed else Color("#cc3818"),
		"m": Color("#a8347a") if not primed else Color("#ff7830"),
		"H": Color("#ff74b8") if not primed else Color("#fff0a4"),
	}
	return _bake_rows(rows, pal)

static func badge_tex() -> ImageTexture:
	var rows := [
		"....oooooo....",
		"..ooyyyyyyoo..",
		".oyyHHHHHHyyo.",
		".oyHdddddHyyo.",
		"oyHdyyyyyyHdyo",
		"oyHdyyHyyHHdyo",
		"oyHdyyyyyyHdyo",
		"oyHddddyyHHdyo",
		".oyHddddddyyo.",
		".oyyddddddyyo.",
		"..ooyyyyyyoo..",
		"....oooooo...."
	]
	var pal := {
		".": Color(0, 0, 0, 0), "o": Color("#090e1c"),
		"y": Color("#d89c32"), "H": Color("#ffe98a"), "d": Color("#5a3918"),
	}
	return _bake_rows(rows, pal)

static func pipe_tex() -> ImageTexture:
	var w := 24
	var h := 68
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var deep := Color("#040712")
	var metal_d := Color("#1c2b3a")
	var metal_m := Color("#365066")
	var metal_l := Color("#6288a4")
	var outline := Color("#0a111d")
	for py in h:
		for px in w:
			var c := deep
			if py < 6 or py >= h - 6:
				c = outline if (py == 0 or py == h - 1) else (metal_l if px > w - 8 else (metal_m if px > 4 else metal_d))
			elif px >= w - 6:
				c = outline if px == w - 1 else (metal_l if (py % 8) < 4 else metal_m)
			elif px >= w - 9:
				c = metal_d
			img.set_pixel(px, py, c)
	return ImageTexture.create_from_image(img)

static func pelican_head_tex(mouth_open := false) -> ImageTexture:
	var w := 46
	var h := 34
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var outline := Color("#070d19")
	var body_d := Color("#667c8c")
	var body_m := Color("#9fb6c4")
	var body_l := Color("#dbeaf0")
	var beak_m := Color("#d98b34")
	var beak_l := Color("#ffd074")
	var pouch_d := Color("#9a4c28")
	var eye_red := Color("#ff3858")
	var eye_gl := Color("#ffd8df")
	for py in h:
		for px in w:
			var c := Color(0, 0, 0, 0)
			if px < 19 and py >= 4 and py <= 26:
				var dx := float(px - 10) / 9.0
				var dy := float(py - 14) / 11.0
				var r := dx * dx + dy * dy
				if r <= 1.05:
					c = outline if r > 0.85 else (body_l if py < 12 else (body_m if py < 20 else body_d))
			elif px >= 17 and px < 44:
				var u_top := 10.0 + float(px - 17) * 0.12
				var u_bot := 16.0 + float(px - 17) * 0.04
				var jaw_drop := 9.0 if mouth_open else 1.5
				var l_top := 16.0 + jaw_drop * float(px - 17) / 26.0
				var l_bot := 23.0 + jaw_drop * 0.9 * float(px - 17) / 26.0 + sin(clampf(float(px - 17) / 25.0, 0.0, 1.0) * PI) * 4.5
				if py >= int(u_top) and py <= int(u_bot):
					c = outline if (py == int(u_top) or px == 43) else (beak_l if py < int(u_top) + 3 else beak_m)
				elif py >= int(l_top) and py <= int(l_bot):
					c = outline if (py == int(l_bot) or px == 43) else pouch_d
			if c.a > 0.0:
				img.set_pixel(px, py, c)
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			if dx * dx + dy * dy <= 4:
				img.set_pixel(13 + dx, 11 + dy, outline if (dx * dx + dy * dy >= 3) else eye_red)
	img.set_pixel(13, 11, eye_gl)
	return ImageTexture.create_from_image(img)

static func mural_pelican_tex() -> ImageTexture:
	var w := 48
	var h := 32
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bg := Color(0.11, 0.17, 0.24, 0.86)
	var border := Color("#1c2b3a")
	var carve := Color("#3d6175")
	var highlight := Color("#74b4c6")
	img.fill(bg)
	for px in w:
		img.set_pixel(px, 0, border)
		img.set_pixel(px, h - 1, border)
	for py in h:
		img.set_pixel(0, py, border)
		img.set_pixel(w - 1, py, border)
	# 波浪底纹 + 左侧巨鸟伸喙轮廓 + 右侧小鱼剪影
	for px in range(2, w - 2):
		var wy := 24 + int(roundf(sin(float(px) * 0.35) * 1.5))
		img.set_pixel(px, wy, carve)
		if px % 5 == 0 and wy + 2 < h - 2:
			img.set_pixel(px, wy + 2, carve)
	for py in range(7, 21):
		for px in range(5, 25):
			var head := Vector2(px - 10, py - 12).length() <= 4.5
			var neck := px <= 9 and py >= 12 and py <= 22
			var beak := px >= 12 and px <= 23 and py >= 10 and py <= (16 if px < 20 else 14)
			if head or neck or beak:
				img.set_pixel(px, py, highlight if (py < 13 and px > 10) else carve)
	img.set_pixel(11, 11, bg)
	for fx in [31, 39]:
		for dx in range(-2, 3):
			img.set_pixel(fx + dx, 16, highlight if dx == 0 else carve)
			img.set_pixel(fx + dx, 17, carve)
	return ImageTexture.create_from_image(img)

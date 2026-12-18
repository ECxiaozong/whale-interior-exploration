extends Node2D
## 第五幕双界专属中景与前景贴墙修饰层（无碰撞、100% 像素级烘焙）：
## - 表界（镜轴上方）：爱琴海希腊殿堂（不与背景罗马柱重复！专注挑空圣光斜柱、白金齿饰檐口、45° 白金拱托斜切角、台基小贝壳点缀）
## - 里界（镜轴下方）：暗黑哥特 × 粗壮血肉藤蔓腐化（3–5px 立体粗血藤盘踞洞顶与拐角、被粗藤缠住的惨白小鱼骨头、锯齿腐化斜切角与血滴）

const UP_TRIM := [
	Color("#636db3", 1.0),  # 0 外轮廓
	Color("#a6b0de", 1.0),  # 1 阴影
	Color("#dce2f7", 1.0),  # 2 底面
	Color("#eef1fc", 1.0),  # 3 亮面
	Color("#fbfcff", 1.0),  # 4 高光
	Color("#e8d6a4", 1.0),  # 5 金饰
]
const LO_VINE := [
	Color("#0a0103", 0.94), # 0 黑描边
	Color("#3b0610", 0.92), # 1 暗血藤阴影
	Color("#750d1c", 0.94), # 2 深猩红藤身
	Color("#b31629", 0.96), # 3 亮猩红反光
	Color("#e03546", 0.96), # 4 湿润高光血点
	Color("#29091c", 0.88), # 5 紫黑腐化细筋
]
const LO_BONE := [
	Color("#24151b", 0.95), # 0 骨影描边
	Color("#8a7a80", 0.94), # 1 灰骨暗面
	Color("#cfc3c7", 0.96), # 2 惨白骨面
	Color("#f0e9ec", 0.98), # 3 骨缘高光
]
const LO_TRIM := [
	Color("#090204", 1.0),  # 0 黑轮廓
	Color("#190b10", 1.0),  # 1 黑炭岩
	Color("#2b0811", 1.0),  # 2 深血岩
	Color("#540b16", 1.0),  # 3 暗红岩
	Color("#851422", 1.0),  # 4 猩红血肉
	Color("#c91e30", 1.0),  # 5 亮血滴
]

var _mid_sprite: Sprite2D = null
var _trim_sprite: Sprite2D = null

static func _hhash(x: int, y: int, seed_val: int) -> int:
	var n: int = (x * 374761393 + y * 668265263 + seed_val * 1442695041) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return (n ^ (n >> 16)) & 0xff

static func _is_solid(raw: PackedInt32Array, w: int, h: int, x: int, y: int) -> bool:
	if x < 0 or x >= w or y < 0 or y >= h:
		return true
	var idx := y * w + x
	if idx < 0 or idx >= raw.size():
		return true
	var k := raw[idx]
	return k == 1 or k == 2 or k == 3 or k == 4 or k == 6 or k == 7

static func _put(img: Image, x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	var dst := img.get_pixel(x, y)
	if dst.a <= 0.001 or c.a >= 0.999:
		img.set_pixel(x, y, c)
	else:
		var out_a := c.a + dst.a * (1.0 - c.a)
		if out_a > 0.001:
			var r := (c.r * c.a + dst.r * dst.a * (1.0 - c.a)) / out_a
			var g := (c.g * c.a + dst.g * dst.a * (1.0 - c.a)) / out_a
			var b := (c.b * c.a + dst.b * dst.a * (1.0 - c.a)) / out_a
			img.set_pixel(x, y, Color(r, g, b, out_a))

static func _vine_dot(img: Image, cx: int, cy: int, rad: int) -> void:
	# 画一个带黑边+体积明暗的粗血肉藤蔓像素圆截面
	for dy in range(-rad - 1, rad + 2):
		for dx in range(-rad - 1, rad + 2):
			var d2 := dx * dx + dy * dy
			if d2 > (rad + 1) * (rad + 1):
				continue
			if d2 > rad * rad:
				_put(img, cx + dx, cy + dy, LO_VINE[0])
			else:
				var c: Color
				if dx <= -rad + 1 and dy <= 0:
					c = LO_VINE[3]
				elif dx == 0 and dy == -rad + 1:
					c = LO_VINE[4]
				elif dx >= rad - 1 or dy >= rad - 1:
					c = LO_VINE[1]
				else:
					c = LO_VINE[2]
				_put(img, cx + dx, cy + dy, c)

func rebuild(raw: PackedInt32Array, w: int, h: int, mirror_px: float, origin: Vector2, single_realm: String = "") -> void:
	if w <= 0 or h <= 0 or raw.is_empty() or (mirror_px <= 0.0 and single_realm.is_empty()):
		visible = false
		return
	visible = true
	position = origin
	var pw := w * 16
	var ph := h * 16
	var axis_y := ph if single_realm == "upper" else (0 if single_realm == "lower" else clampi(int(round(mirror_px)), 16, ph - 16))
	var axis_row := h if single_realm == "upper" else (0 if single_realm == "lower" else clampi(int(round(mirror_px / 16.0)), 1, h - 1))

	var mid := Image.create(pw, ph, false, Image.FORMAT_RGBA8)
	var trim := Image.create(pw, ph, false, Image.FORMAT_RGBA8)

	if single_realm != "lower":
		_paint_aegean_midground(mid, raw, w, h, axis_y, axis_row)
		_paint_greek_trim(trim, raw, w, h, axis_y, axis_row)
	if single_realm != "upper":
		_paint_gothic_vines_and_bones(mid, raw, w, h, axis_y, axis_row)
		_paint_gothic_trim(trim, raw, w, h, axis_y, axis_row)

	if _mid_sprite == null:
		_mid_sprite = Sprite2D.new()
		_mid_sprite.name = "Act5DualMidground"
		_mid_sprite.centered = false
		_mid_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_mid_sprite.z_index = -3
		add_child(_mid_sprite)
	_mid_sprite.texture = ImageTexture.create_from_image(mid)

	if _trim_sprite == null:
		_trim_sprite = Sprite2D.new()
		_trim_sprite.name = "Act5DualTrim"
		_trim_sprite.centered = false
		_trim_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_trim_sprite.z_index = 2
		add_child(_trim_sprite)
	_trim_sprite.texture = ImageTexture.create_from_image(trim)

# =============================================================================
# 表界中景：爱琴海希腊神殿（不重复画罗马柱！专注圣光柱 + 齿饰檐口 + 台基微贝壳）
# =============================================================================
func _paint_aegean_midground(img: Image, raw: PackedInt32Array, w: int, h: int, axis_y: int, axis_row: int) -> void:
	# 1. 挑高穹顶斜射爱琴海圣光柱（温暖乳白+浅金像素斜光）
	for gx in range(2, w - 2):
		for gy in range(1, axis_row - 1):
			if _is_solid(raw, w, h, gx, gy):
				continue
			if _is_solid(raw, w, h, gx, gy - 1) and not _is_solid(raw, w, h, gx - 1, gy) and not _is_solid(raw, w, h, gx + 1, gy):
				if (_hhash(gx, gy, 19) % 4) == 0:
					var sx := gx * 16 + 3
					var sy := gy * 16
					var max_len := mini(104, axis_y - sy)
					for step in range(max_len):
						var rx := sx + int(step * 0.34)
						var alpha := 0.16 * (1.0 - float(step) / float(max_len))
						if alpha <= 0.01:
							break
						for bw in range(14):
							if ((rx + bw + step) & 1) == 0:
								_put(img, rx + bw, sy + step, Color(1.0, 0.97, 0.88, alpha))

	# 2. 天花板实墙下沿挂精致白金希腊齿饰檐口（dentil cornice）
	for gx in range(1, w - 1):
		for gy in range(1, axis_row):
			if not _is_solid(raw, w, h, gx, gy) and _is_solid(raw, w, h, gx, gy - 1):
				var bx := gx * 16
				var by := gy * 16
				for px in 16:
					_put(img, bx + px, by, Color("#5c65a8", 0.58))
					_put(img, bx + px, by + 1, Color("#eef1fc", 0.62))
					if (px % 4) < 2:
						_put(img, bx + px, by + 2, Color("#e8d6a4", 0.60))
						_put(img, bx + px, by + 3, Color("#5c65a8", 0.45))

# =============================================================================
# 里界中景：3–5px 粗壮血肉藤蔓网络 + 被粗藤缠绕的惨白小鱼骨头
# =============================================================================
func _paint_gothic_vines_and_bones(img: Image, raw: PackedInt32Array, w: int, h: int, axis_y: int, axis_row: int) -> void:
	var ph := img.get_height()
	var pw := img.get_width()
	var bone_spots: Array[Vector2i] = []

	# 1. 从里界所有实顶垂挂的粗壮立体血肉主藤（半径 2 = 直径 5px + 黑边！）
	for gx in range(2, w - 2):
		for gy in range(axis_row, h - 1):
			if _is_solid(raw, w, h, gx, gy) or not _is_solid(raw, w, h, gx, gy - 1):
				continue
			var hv := _hhash(gx, gy, 83)
			if hv % 3 != 0:
				continue
			var sx := gx * 16 + 4 + (hv % 8)
			var sy := maxi(gy * 16, axis_y)
			var vlen := 24 + (hv % 34)
			var dir := 1 if (hv & 2) != 0 else -1
			var mid_x := sx
			var mid_y := sy + 12
			for s in range(vlen):
				var vy := sy + s
				if vy >= ph - 4:
					break
				var sway := int(round(sin(float(s) * 0.16 + float(gx) * 0.7) * 4.5 + float(s) * 0.22 * float(dir)))
				var vx := clampi(sx + sway, 4, pw - 5)
				if _is_solid(raw, w, h, vx / 16, vy / 16):
					break
				var rad := 2 if s < int(vlen * 0.55) else 1
				_vine_dot(img, vx, vy, rad)
				if s == int(vlen * 0.45):
					mid_x = vx
					mid_y = vy
				# 粗藤侧向分叉棘枝
				if s > 8 and s % 14 == 0:
					var bdir := -dir if ((s / 14) & 1) == 1 else dir
					for k in range(1, 10):
						var bx := vx + bdir * k
						var by := vy + int(k * 0.55)
						if bx < 2 or bx >= pw - 2 or by >= ph - 2 or _is_solid(raw, w, h, bx / 16, by / 16):
							break
						_vine_dot(img, bx, by, 1 if k < 5 else 0)
			if vlen >= 34 and (hv % 6 == 0):
				bone_spots.append(Vector2i(mid_x, mid_y))

	# 2. 横跨里界墙角/洞顶的弧形悬链粗藤（Catenary thick flesh vines）
	for gy in range(axis_row + 1, h - 1):
		var run_start := -1
		for gx in range(1, w):
			var open_here := not _is_solid(raw, w, h, gx, gy) and _is_solid(raw, w, h, gx, gy - 1)
			if open_here and run_start < 0:
				run_start = gx
			elif (not open_here or gx == w - 1) and run_start >= 0:
				var run_end := gx - 1
				var span := run_end - run_start + 1
				if span >= 3:
					var x0 := run_start * 16 + 2
					var x1 := (run_end + 1) * 16 - 2
					var y0 := gy * 16 + 2
					var droop := mini(22, 8 + span * 2)
					for px in range(x0, x1 + 1):
						var t := float(px - x0) / float(maxi(1, x1 - x0))
						var sag := int(round(sin(t * PI) * float(droop)))
						var py := y0 + sag
						if py < ph - 2 and not _is_solid(raw, w, h, px / 16, py / 16):
							_vine_dot(img, px, py, 2 if (t > 0.25 and t < 0.75) else 1)
				run_start = -1

	# 3. 在粗藤交汇的中景节点上绘制「被藤蔓缠住的小鱼骨头」
	for i in range(mini(3, bone_spots.size())):
		var pt := bone_spots[i]
		_draw_entangled_fishbone(img, pt.x, pt.y)

func _draw_entangled_fishbone(img: Image, cx: int, cy: int) -> void:
	# 22x10 惨白小鱼骨头（鱼头+脊椎+弧形鱼刺+尾鳍），再用 2 道猩红粗藤勒紧！
	var rows := [
		"...111................",
		".113431...1..1..1..11.",
		"1341443111311311311321",
		".1233321..2..2..2..11.",
		"..11221...............",
	]
	var ox := cx - 11
	var oy := cy - 3
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var ch := row[x]
			if ch != ".":
				_put(img, ox + x, oy + y, LO_BONE[int(ch) - 1])
	# 两道暗红粗藤斜向缠死鱼骨中段
	for d in range(-4, 5):
		_vine_dot(img, cx - 3 + d / 2, cy + d, 1)
		_vine_dot(img, cx + 4 - d / 2, cy + d, 1)

# =============================================================================
# 表界前景贴墙修饰：45° 阶梯希腊白石拱托斜切角
# =============================================================================
func _paint_greek_trim(img: Image, raw: PackedInt32Array, w: int, h: int, _axis_y: int, axis_row: int) -> void:
	for gx in range(0, w):
		for gy in range(0, axis_row):
			if _is_solid(raw, w, h, gx, gy):
				continue
			var s_up := _is_solid(raw, w, h, gx, gy - 1)
			var s_lt := _is_solid(raw, w, h, gx - 1, gy)
			var s_rt := _is_solid(raw, w, h, gx + 1, gy)
			var bx := gx * 16
			var by := gy * 16
			if s_up and s_lt:
				_draw_greek_corbel(img, bx, by, 1, 1, 9)
			if s_up and s_rt:
				_draw_greek_corbel(img, bx + 15, by, -1, 1, 9)

func _draw_greek_corbel(img: Image, ox: int, oy: int, dx_sign: int, dy_sign: int, size: int) -> void:
	for y in range(size):
		var span := size - y
		for x in range(span):
			var px := ox + x * dx_sign
			var py := oy + y * dy_sign
			var c: Color
			if x == span - 1:
				c = UP_TRIM[0]
			elif x == span - 2:
				c = UP_TRIM[5] if (y % 3 == 1) else UP_TRIM[4]
			elif y == 0 or x == 0:
				c = UP_TRIM[1]
			else:
				c = UP_TRIM[3] if ((x + y) & 1) == 0 else UP_TRIM[2]
			_put(img, px, py, c)

# =============================================================================
# 里界前景贴墙修饰：崎岖腐化锯齿斜切角 + 粗血藤棘刺与垂滴
# =============================================================================
func _paint_gothic_trim(img: Image, raw: PackedInt32Array, w: int, h: int, _axis_y: int, axis_row: int) -> void:
	for gx in range(0, w):
		for gy in range(axis_row, h):
			if _is_solid(raw, w, h, gx, gy):
				continue
			var s_up := _is_solid(raw, w, h, gx, gy - 1)
			var s_dn := _is_solid(raw, w, h, gx, gy + 1)
			var s_lt := _is_solid(raw, w, h, gx - 1, gy)
			var s_rt := _is_solid(raw, w, h, gx + 1, gy)
			var bx := gx * 16
			var by := gy * 16
			var seed_v := _hhash(gx, gy, 131)

			if s_up and s_lt:
				_draw_corrupt_corner(img, bx, by, 1, 1, 9 + (seed_v % 5), seed_v)
			if s_up and s_rt:
				_draw_corrupt_corner(img, bx + 15, by, -1, 1, 9 + ((seed_v >> 2) % 5), seed_v + 7)
			if s_dn and s_lt:
				_draw_corrupt_corner(img, bx, by + 15, 1, -1, 8 + ((seed_v >> 1) % 5), seed_v + 13)
			if s_dn and s_rt:
				_draw_corrupt_corner(img, bx + 15, by + 15, -1, -1, 8 + ((seed_v >> 3) % 5), seed_v + 19)

			# 顶面下垂血肉尖刺与粗血滴
			if s_up and not s_dn:
				for k in range(3):
					var h2 := _hhash(gx * 3 + k, gy, 211)
					if h2 % 2 == 0:
						var px := bx + 2 + k * 5 + (h2 % 2)
						var dlen := 4 + (h2 % 8)
						for dy in range(dlen):
							var c := LO_TRIM[5] if dy == dlen - 1 else (LO_TRIM[4] if dy > 0 else LO_TRIM[0])
							_put(img, px, by + dy, c)
							if dy < 3:
								_put(img, px + 1, by + dy, LO_TRIM[0])
			# 底面偶发向上刺出的暗红腐化肉牙
			if s_dn and not s_up:
				var h3 := _hhash(gx, gy, 251)
				if h3 % 2 == 0:
					var px := bx + 3 + (h3 % 9)
					var ulen := 3 + (h3 % 4)
					for dy in range(ulen):
						_put(img, px, by + 15 - dy, LO_TRIM[4] if dy == ulen - 1 else LO_TRIM[2])
						if dy < 2:
							_put(img, px - 1, by + 15 - dy, LO_TRIM[0])
							_put(img, px + 1, by + 15 - dy, LO_TRIM[0])

func _draw_corrupt_corner(img: Image, ox: int, oy: int, dx_sign: int, dy_sign: int, size: int, seed_v: int) -> void:
	for y in range(size):
		var jag := ((_hhash(y, seed_v, 311) % 3) - 1) if (y > 1 and y < size - 1) else 0
		var span := maxi(1, size - y + jag)
		for x in range(span):
			var px := ox + x * dx_sign
			var py := oy + y * dy_sign
			var c: Color
			if x == span - 1:
				c = LO_TRIM[0]
			elif x == span - 2:
				c = LO_TRIM[4] if ((y + seed_v) % 2 == 0) else LO_TRIM[3]
			elif ((x * 3 + y + seed_v) % 5) == 0:
				c = LO_TRIM[2]
			else:
				c = LO_TRIM[1]
			_put(img, px, py, c)

extends RefCounted
## 公共机关共用鲸骨、凹槽和铜扣。开关相位、压板信号色由各自机关提供。
const INK := Color("#15152b")
const WELL := Color("#29253e")
const SHADE := Color("#51445d")
const BONE := Color("#a69691")
const EDGE := Color("#e5cda5")
const GLINT := Color("#fff0c7")
const BRONZE := Color("#b07048")

static var _crates := {}

static func crate(size: Vector2) -> ImageTexture:
	var extent := Vector2i(size.round()).maxi(1)
	if _crates.has(extent):
		return _crates[extent]
	var img := Image.create(extent.x, extent.y, false, Image.FORMAT_RGBA8)
	var w := extent.x
	var h := extent.y
	img.fill(INK)
	if w >= 3 and h >= 3:
		img.fill_rect(Rect2i(1, 1, w - 2, h - 2), BONE)
	if mini(w, h) >= 12:
		img.fill_rect(Rect2i(2, 1, w - 4, 1), EDGE)
		img.fill_rect(Rect2i(1, h - 2, w - 2, 1), SHADE)
		img.fill_rect(Rect2i(2, 3, w - 4, h - 6), INK)
		img.fill_rect(Rect2i(3, 4, w - 6, h - 7), WELL)
		var large := mini(w, h) >= 24
		if large:
			_inlay(img, w, h)
		# 每只箱只有一副交叉骨撑，和箱形压板的符号对应。长箱也只保留一个中心扣。
		for y in range(3, h - 3):
			var t := float(y - 3) / (h - 7)
			var dx := roundi(t * (w - 7))
			var flare := 1 + int(large) + int(large and (t < 0.13 or t > 0.87))
			for x in [3 + dx, w - 4 - dx]:
				img.fill_rect(Rect2i(x - flare, y, flare * 2 + 1, 1), SHADE)
				img.fill_rect(Rect2i(x - flare + 1, y, flare, 1), BONE)
				img.set_pixel(x - flare + 1, y, EDGE if large or y < 5 else BONE)
		for x in [0, w - 1]:
			for y in [0, h - 1]:
				img.set_pixel(x, y, Color.TRANSPARENT)
		for x in [2, w - 5]:
			for y in [1, h - 4]:
				img.fill_rect(Rect2i(x, y, 3, 3), SHADE)
				img.fill_rect(Rect2i(x, y, 3, 2), BRONZE)
				img.set_pixel(x, y, GLINT)
				img.set_pixel(x + 1, y + 1, WELL)
		var mid := Vector2i(w / 2, h / 2)
		if large:
			for i in range(-5, 5):
				var span := 6 - absi(i if i >= 0 else i + 1)
				img.fill_rect(Rect2i(mid.x - span, mid.y + i, span * 2, 1), INK)
				img.fill_rect(Rect2i(mid.x - span + 1, mid.y + i, span * 2 - 2, 1), EDGE if i < 0 else BONE)
		img.fill_rect(Rect2i(mid - Vector2i(2, 2), Vector2i(4, 4)), SHADE)
		img.fill_rect(Rect2i(mid - Vector2i.ONE, Vector2i(2, 2)), BRONZE)
		img.set_pixelv(mid - Vector2i.ONE, GLINT)
	_crates[extent] = ImageTexture.create_from_image(img)
	return _crates[extent]

static func _inlay(img: Image, w: int, h: int) -> void:
	# 沿内侧嵌两排弧形短肋，留出外壳的吸盘和黏液边。
	for x in [3, w - 5]:
		img.fill_rect(Rect2i(x, 4, 2, h - 8), SHADE)
	for i in range(8, h / 2 - 2, 9):
		for step in 7:
			var y := i + step * step / 9
			for x in [5 + step, w - 6 - step]:
				img.fill_rect(Rect2i(x, y, 1, 2), SHADE)
				img.fill_rect(Rect2i(x, h - 2 - y, 1, 2), SHADE)
				if step < 3:
					img.set_pixel(x, y, BONE)
					img.set_pixel(x, h - y - 1, BONE)

static var _spikes := {}

## 同一排牙根贴在碰撞底边。只沿排布方向增加齿数，尖端每级仍为一像素。
static func spikes(size: Vector2, facing: String) -> ImageTexture:
	# Tiled 保留了 15.5px 的旧刺，向内取整可兼容原有透明边距。
	var extent := Vector2i(size.floor()).maxi(1)
	var key := [extent, facing]
	if _spikes.has(key):
		return _spikes[key]
	var lateral := facing in ["left", "right"]
	var w := extent.y if lateral else extent.x
	var h := extent.x if lateral else extent.y
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var teeth := maxi(1, roundi(w / 5.5))
	var depth := mini(13, h - 1)
	img.fill_rect(Rect2i(0, h - 1, w, 1), INK)
	for i in teeth:
		var x := floori((i + 0.5) * w / teeth)
		var height := maxi(1, depth - (1 if i % 2 == 0 else 0))
		for j in height:
			var y := h - 1 - j
			var t := float(j) / height
			var tip := x + int(t > 0.70)
			var width := 1 if t > 0.82 else (2 if t > 0.55 else 4)
			var start := clampi(tip - width / 2, 0, maxi(0, w - width))
			img.fill_rect(Rect2i(start - 1, y, width + 2, 1), INK)
			img.fill_rect(Rect2i(start, y, width, 1), SHADE)
			img.set_pixel(start, y, GLINT if t >= 0.64 else Color("#c1d4df"))
			if width >= 2 and start + 1 < w:
				img.set_pixel(start + 1, y, Color("#89a2b7"))
			if j == height / 2:
				img.fill_rect(Rect2i(x - 2, y, 2, 1), EDGE)
		img.fill_rect(Rect2i(x - 2, h - 2, 5, 1), SHADE)
		img.fill_rect(Rect2i(x - 1, h - 2, 2, 1), BONE)
	if lateral:
		img.rotate_90(CLOCKWISE if facing == "right" else COUNTERCLOCKWISE)
	elif facing == "down":
		img.flip_y()
	_spikes[key] = ImageTexture.create_from_image(img)
	return _spikes[key]

static var _gates := {}

## 两列肋骨向中缝合拢。门越长，肋数越多，门心只留一枚锁珠。
static func gate(extent: Vector2i, energy := false) -> ImageTexture:
	var key := [extent, energy]
	if _gates.has(key):
		return _gates[key]
	var w := extent.x
	var h := extent.y
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	if w < 6 or h < 12:
		img.fill(BONE)
		_gates[key] = ImageTexture.create_from_image(img)
		return _gates[key]
	var cap := mini(5, h / 2)
	if not energy:
		img.fill_rect(Rect2i(1, 0, w - 2, h), INK)
		img.fill_rect(Rect2i(2, 1, w - 4, h - 2), WELL)
		for y in range(cap, h - cap):
			var d := mini(y, h - 1 - y) - cap
			var curl := sin(d * 0.31)
			var rail := 1 + roundi(0.5 + curl * 0.5)
			for x in range(rail, w / 2):
				# 肋骨在外侧厚，向门心弯曲收尖。上下反向咬合。
				var t := float(x - rail) / maxf(1, w / 2 - rail)
				var band := posmod(d - roundi(5.0 * sqrt(t)), 9)
				var ink := WELL
				if x == rail:
					ink = EDGE if d % 9 < 3 else BONE
				elif band == 0:
					ink = BONE
				elif band <= 2:
					ink = BRONZE if x == rail + 1 else SHADE
				elif band == 3:
					ink = INK
				img.set_pixel(x, y, ink)
				img.set_pixel(w - 1 - x, y, ink)
		var radius := mini(5, w / 2 - 1)
		for i in range(-radius, radius + 1):
			var r := radius - absi(i)
			img.fill_rect(Rect2i(w/2 - r, h/2 + i, r*2+1, 1), INK)
			if r > 0:
				img.fill_rect(Rect2i(w/2 - r + 1, h/2 + i, r*2-1, 1), BRONZE if i >= 0 else EDGE)
	for i in cap:
		var inset: int = [1, 0, 0, 1, 2][i]
		for y in [i, h - 1 - i]:
			img.fill_rect(Rect2i(inset, y, w - 2*inset, 1), INK)
			img.fill_rect(Rect2i(inset+1, y, w - 2*inset - 2, 1), [INK, EDGE, BONE, SHADE, BRONZE][i])
			if i == 2:
				for x in [2, w - 4]:
					img.fill_rect(Rect2i(x, y, 2, 1), BRONZE)
	if energy:
		for y in range(cap, h - cap):
			for x in [w / 4, w - w / 4 - 1]:
				img.fill_rect(Rect2i(x-1, y, 3, 1), Color("#1c8c7c"))
				img.set_pixel(x, y, Color("#c8fff4") if y % 8 < 3 else Color("#48e6c8"))
	_gates[key] = ImageTexture.create_from_image(img)
	return _gates[key]

static var _skull_candles: ImageTexture = null

const SKULL_INK := {
	"B": Color("#d9d2bd"), "b": Color("#b3a992"), "d": Color("#8b8069"),
	"k": Color("#221a1d"), "w": Color("#e9e3d2"), "W": Color("#c9c1ab"),
	"C": Color("#f6eed6"), "c": Color("#d6c9a6"),
	"f": Color("#ff8a3c"), "F": Color("#ffd98a"), "r": Color("#d9502b"),
}

## 四帧横排贴图，帧坐标与通用烛台完全一致（x=0/16/32/48，y=16），
## 因此点亮、熄灭仍复用 prop_rect("candle", …) 的取帧逻辑。
## 烛火占 0..4 行，蜡身 5..7 行，颅骨 8..15 行：颅顶凿孔把残烛插进去。
const SKULL_BODY := [
	".......Cc.......",
	".......Cc.......",
	".......Cc.......",
	"....dBBkkBBd....",
	"...BBBBBBBBBB...",
	"...BBkkBBkkBB...",
	"...BBkkBBkkBB...",
	"...BBBbkkbBBB...",
	"....BwbwbwbB....",
	"....ddBBBBdd....",
	".....dddddd.....",
]

const SKULL_FRAMES := [
	[
		"................",
		"................",
		"................",
		"................",
		"................",
	],
	[
		"................",
		"................",
		"................",
		".......f........",
		"......fFf.......",
	],
	[
		"................",
		"................",
		".......f........",
		"......fFf.......",
		"......fFFf......",
	],
	[
		"................",
		"................",
		".......f........",
		"......fFf.......",
		".....rfFFr......",
	],
]

static var _whale_candle: ImageTexture

## 鲸歌同步烛：发光青蓝鲸鱼背驮一支白蜡烛，四帧横排（x=0/16/32/48，y=16）。
## 熄灭帧芯尖留一点红色火星提示「可点燃」；点亮帧换暖橙火焰、蜡身提亮。
## 鲸鱼用 UNSHADED 材质自发光；美术风格对齐参考图（青蓝鲸身 + 白蜡 + 橙焰）。
static func whale_candle() -> ImageTexture:
	if _whale_candle != null:
		return _whale_candle
	var rows := [
		"................",
		"................",
		".d...d...k......",
		".CCCdCC.PPPPP...",
		".CCCCC..PWWWP...",
		"..dCCC..PWWWP...",
		"..dCCd..PPPPP...",
		"...dCCCCCCCCCCC.",
		"....CCCCCCCCCCC.",
		"....dCWWCCWWWWW.",
		".....dWCCC.WWWW.",
		"......dCCCWdWWWC",
		".......dCCCddCC.",
		".........ddd....",
		"................",
		"................",
	]
	var palette := {"C": Color("#4dd8e8"), "c": Color("#2bb8d0"),
		"d": Color("#1586a4"), "P": Color("#fff9e8"), "W": Color("#f8dfb3"),
		"k": Color("#4a3020"), "E": Color("#e8452a"),
		"f": Color("#ff8a3c"), "F": Color("#ffd98a"), "r": Color("#d9502b")}
	# 点燃火苗逐帧长大；熄灭帧为空，芯尖红点单独绘制。
	var flames := [
		[],
		[[10,0,"f"], [9,1,"f"], [10,1,"F"], [11,1,"f"]],
		[[10,0,"f"], [9,0,"f"], [11,0,"f"], [9,1,"f"], [10,1,"F"], [11,1,"f"], [10,2,"r"]],
		[[10,0,"F"],
			[9,0,"f"],
			[11,0,"f"],
			[8,1,"f"],
			[9,1,"F"],
			[10,1,"f"],
			[11,1,"F"],
			[12,1,"f"],
			[9,2,"f"],
			[10,2,"F"],
			[11,2,"f"]],
	]
	var sheet := Image.create(64, 16 + rows.size(), false, Image.FORMAT_RGBA8)
	for frame in 4:
		var offset := Vector2i(frame * 16, 16)
		var unlit := frame == 0
		for y in rows.size():
			for x in rows[y].length():
				var key: String = rows[y][x]
				if not palette.has(key):
					continue
				var ink: Color = palette[key]
				# 熄灭态只压暗蜡烛（P/W），鲸鱼保持发光；点亮时 self_modulate 复位为白色。
				if unlit and (key == "P" or key == "W"):
					ink = ink.darkened(0.28)
				sheet.set_pixelv(offset + Vector2i(x, y), ink)
		if unlit:
			# 芯尖一点红色火星：熄灭但可点燃的提示。
			sheet.set_pixelv(offset + Vector2i(10, 1), palette["E"])
		else:
			for px in flames[frame]:
				sheet.set_pixelv(offset + Vector2i(int(px[0]), int(px[1])), palette[str(px[2])])
	_whale_candle = ImageTexture.create_from_image(sheet)
	return _whale_candle


## 颅顶插烛的骷髅：骨白颅骨直接坐在地上，颅顶凿孔插一支残烛，点亮时烛芯燃火。
static func skull_candle() -> ImageTexture:
	if _skull_candles != null:
		return _skull_candles
	var img := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	for frame in SKULL_FRAMES.size():
		var rows: Array = []
		rows.append_array(SKULL_FRAMES[frame])
		rows.append_array(SKULL_BODY)
		# 熄灭帧整体压暗：与普通烛台点亮/熄灭的明暗差保持一致。
		var dim := frame == 0
		for y in rows.size():
			var row: String = rows[y]
			for x in row.length():
				var key := row[x]
				if not SKULL_INK.has(key):
					continue
				var ink: Color = SKULL_INK[key]
				if dim:
					ink = ink.darkened(0.32)
				img.set_pixel(frame * 16 + x, 16 + y, ink)
	_skull_candles = ImageTexture.create_from_image(img)
	return _skull_candles

static func lock_pearl(canvas: Node2D, active: bool, radius: int, strength := 1.0) -> void:
	var lamp := Color("#79ffcb") if active else Color("#ffac47")
	for j in range(-radius, radius + 1):
		var span := radius - absi(j)
		canvas.draw_rect(Rect2(-span, j, span * 2 + 1, 1), Color(lamp, strength))
	canvas.draw_rect(Rect2(0, -1, 1, 2), Color(GLINT, strength))

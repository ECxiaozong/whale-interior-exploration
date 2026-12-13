extends Node
## 《动物井》风部件化巨型白鹈鹕首领纹理工坊（100% 纯像素 ImageTexture，零矢量抗锯齿）：
## 核心美学：深海 6 色阶冷青暗影体块（60% 沉入洞穴暗部）+ 月白锋利背光轮廓 + 琥珀长喙巨型皮囊。
## 部件清单：躯干(88x56)、折翼(68x40)、尾羽(26x20)、7节渐缩颈段、头骨+78px带钩上喙(92x32)、
##          4态伸缩下颌喉囊(84x48)、独立黑豆眼珠/眼睑、4帧流线型夜光银鱼(20x11)、飞溅水珠与落羽粒子。

const C_OUT := Color("#060e1a")     # 深渊墨靛轮廓（严禁 #000000 死黑）
const C_SHD2 := Color("#122234")    # 腹底/翼下重暗影（融于溶洞暗部）
const C_SHD1 := Color("#253d54")    # 背光冷青灰羽
const C_MID := Color("#54738c")     # 过渡灰蓝羽
const C_LIT := Color("#9cb9cc")     # 受光冷白羽
const C_RIM := Color("#dceef7")     # 月光亮白羽脊
const C_SPEC := Color("#f4fbff")    # 顶缘 1px 锋利高光
const C_WING_BLK := Color("#0d1724")# 现实白鹈鹕标志性黑灰初级飞羽

const C_LORES := Color("#8c7a84")   # 眼周裸露浅灰粉皮斑（写实鹈鹕特征）
const C_BEAK_OUT := Color("#170b08")
const C_POUCH_D := Color("#7a3c1a") # 喉囊深暗褶
const C_POUCH_M := Color("#c0702e") # 喉囊杏橙肉色（真鹈鹕浅橙黄）
const C_POUCH_L := Color("#e8a24c") # 喉囊透光亮部
const C_BEAK_M := Color("#cf8338")  # 上喙骨质琥珀黄
const C_BEAK_L := Color("#f0b85d")  # 喙脊高光黄
const C_BEAK_HOOK := Color("#d94e28")# 喙尖橘红弯钩（现实白鹈鹕甲钩）

static var _cache := {}

static func _bake_rows(rows: Array, pal: Dictionary) -> ImageTexture:
	var img := Image.create(String(rows[0]).length(), rows.size(), false, Image.FORMAT_RGBA8)
	_paint_rows(img, Vector2i.ZERO, rows, pal)
	return ImageTexture.create_from_image(img)

static func _paint_rows(img: Image, origin: Vector2i, rows: Array, pal: Dictionary) -> void:
	for y in rows.size():
		var r: String = rows[y]
		for x in mini(img.get_width() - origin.x, r.length()):
			if pal.has(r[x]):
				img.set_pixelv(origin + Vector2i(x, y), pal[r[x]])

static func _outline_alpha(img: Image, out_col: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var src := img.duplicate()
	for y in h:
		for x in w:
			if src.get_pixel(x, y).a > 0.5:
				continue
			var touch := false
			for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + off.x
				var ny: int = y + off.y
				if nx >= 0 and nx < w and ny >= 0 and ny < h and src.get_pixel(nx, ny).a > 0.5:
					touch = true
					break
			if touch:
				img.set_pixel(x, y, out_col)

static func body_tex() -> ImageTexture:
	if _cache.has("body"):
		return _cache["body"]
	var w := 88
	var h := 56
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# 庞大流线型浮水白羽躯干：背部高耸、前胸饱满厚重（x=68..84 鼓起承接粗长颈根）、底部切齐吃水线
	for y in range(4, h - 2):
		for x in range(4, w - 3):
			# 椭圆主体 + 前胸隆起 + 尾部上翘收尖
			var nx := (float(x) - 46.0) / 38.0
			var top_curve := 16.0 - sin(clampf((float(x) - 10.0) / 72.0, 0.0, 1.0) * PI) * 11.0
			if x < 18:
				top_curve += pow((18.0 - float(x)) / 14.0, 1.6) * 10.5
			if x > 56:
				top_curve -= sin(clampf((float(x) - 56.0) / 26.0, 0.0, 1.0) * PI) * 5.0
			var bot_curve := 51.0 - pow(maxf(0.0, (26.0 - float(x)) / 22.0), 1.75) * 23.0 - pow(maxf(0.0, (float(x) - 70.0) / 15.0), 1.8) * 12.0
			if float(y) < top_curve or float(y) > bot_curve or absf(nx) > 1.03:
				continue
			var v_ratio := (float(y) - top_curve) / maxf(1.0, bot_curve - top_curve)
			# 分层羽毛块面抖动：60% 中下腹沉入深海冷青暗影，仅上脊与前胸受月光勾亮
			var feather_step := sin(float(x) * 0.42 + float(y) * 0.25) * 0.06
			var shade := v_ratio + feather_step - (0.10 if x > 62 and v_ratio < 0.55 else 0.0)
			var col := C_SHD2
			if v_ratio < 0.07:
				col = C_SPEC if (x > 26 and x < 74 and x % 5 != 0) else C_RIM
			elif shade < 0.22:
				col = C_RIM
			elif shade < 0.40:
				col = C_LIT
			elif shade < 0.60:
				col = C_MID
			elif shade < 0.80:
				col = C_SHD1
			else:
				col = C_SHD2
			# 胸羽弧形鳞片笔触
			if int(x + y * 2) % 11 == 0 and v_ratio > 0.25 and v_ratio < 0.78:
				col = C_SHD1 if shade > 0.45 else C_MID
			img.set_pixel(x, y, col)
	_outline_alpha(img, C_OUT)
	# 水线底部柔和深影收口
	for x in w:
		if img.get_pixel(x, 52).a > 0.5:
			img.set_pixel(x, 52, C_SHD2)
	_cache["body"] = ImageTexture.create_from_image(img)
	return _cache["body"]

static func wing_tex() -> ImageTexture:
	if _cache.has("wing"):
		return _cache["wing"]
	var w := 68
	var h := 40
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# 独立折叠巨翼：左后方伸出黑色初级飞羽尖，上沿肩羽明亮，中部三排覆羽阶梯分明
	for y in range(3, h - 3):
		for x in range(3, w - 3):
			var t := float(x - 3) / float(w - 7) # 0=左后翼尖, 1=右前肩关节
			var top_y := 6.0 + (1.0 - sin(pow(t, 0.75) * PI * 0.88)) * 9.0
			var bot_y := 34.0 - (1.0 - t) * 7.0 - pow(maxf(0.0, t - 0.78) / 0.22, 1.6) * 10.0
			# 左侧初级飞羽分叉锯齿
			if t < 0.26:
				var notch := int((float(y) - top_y) / 4.5)
				if float(x) < 4.0 + float(notch % 2) * 4.0 + (1.0 - t) * 3.0 and (int(y) % 4 == 0):
					continue
			if float(y) < top_y or float(y) > bot_y:
				continue
			var vr := (float(y) - top_y) / maxf(1.0, bot_y - top_y)
			var col := C_MID
			# 现实白鹈鹕标志：翼尖与下缘初级飞羽呈墨黑灰，覆羽呈冷白阶梯
			if t < 0.28 and vr > 0.34:
				col = C_WING_BLK if vr > 0.56 or (y % 4 == 0) else C_SHD2
			elif vr < 0.11:
				col = C_SPEC if t > 0.35 else C_RIM
			elif vr < 0.30:
				col = C_RIM if ((x + y) % 7 != 0) else C_LIT
			elif vr < 0.56:
				col = C_LIT if (int(x * 0.5 + vr * 6.0) % 3 != 0) else C_MID
			elif vr < 0.78:
				col = C_MID if (x % 6 != 0) else C_SHD1
			else:
				col = C_SHD1
			# 三道覆羽层叠暗缝，赋予像素手工雕琢感
			if absf(vr - 0.34) < 0.045 or absf(vr - 0.62) < 0.045:
				if (x + int(vr * 10.0)) % 4 != 0:
					col = C_SHD1 if vr < 0.5 else C_SHD2
			img.set_pixel(x, y, col)
	_outline_alpha(img, C_OUT)
	_cache["wing"] = ImageTexture.create_from_image(img)
	return _cache["wing"]

static func tail_tex() -> ImageTexture:
	if _cache.has("tail"):
		return _cache["tail"]
	var w := 26
	var h := 20
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(2, h - 2):
		for x in range(2, w - 2):
			var t := float(x - 2) / 21.0
			var top_y := 4.0 + t * 4.0
			var bot_y := 11.0 + t * 6.0
			if float(y) >= top_y and float(y) <= bot_y:
				var vr := (float(y) - top_y) / maxf(1.0, bot_y - top_y)
				img.set_pixel(x, y, C_RIM if vr < 0.25 else (C_MID if vr < 0.65 else C_SHD2))
	_outline_alpha(img, C_OUT)
	_cache["tail"] = ImageTexture.create_from_image(img)
	return _cache["tail"]


static func neck_seg_tex(seg_idx: int) -> ImageTexture:
	var key := "neck_%d" % seg_idx
	if _cache.has(key):
		return _cache[key]
	# 7 节由胸根 (idx=0, rx=13, ry=12) 渐缩至颅底 (idx=6, rx=8, ry=8) 的圆润羽颈段
	var t := clampf(float(seg_idx) / 6.0, 0.0, 1.0)
	var rx := lerpf(13.0, 8.2, t)
	var ry := lerpf(11.8, 7.8, t)
	var w := 32
	var h := 32
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		for x in w:
			var dx := (float(x) - 15.5) / (rx + 1.5)
			var dy := (float(y) - 15.5) / ry
			var r2 := dx * dx + dy * dy
			if r2 > 1.0:
				continue
			# 仅在两侧颈壁描边，前后叠合端零横纹，7节叠合后融为一整根顺滑羽颈！
			if absf(dy) > 0.87:
				img.set_pixel(x, y, C_OUT)
				continue
			var col := C_LIT
			if dy < -0.58:
				col = C_SPEC if (absf(dx) < 0.45 and (x + seg_idx) % 3 != 0) else C_RIM
			elif dy < -0.18:
				col = C_RIM
			elif dy < 0.30:
				col = C_LIT
			elif dy < 0.64:
				col = C_MID
			else:
				col = C_SHD1
			img.set_pixel(x, y, col)
	_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]

static func upper_head_tex() -> ImageTexture:
	if _cache.has("head"):
		return _cache["head"]
	# 96x34 巨型头骨 + 66px 超长骨质上喙 + 喙尖凶猛下弯甲钩（锚点在颅底颈关节 (15, 19)）
	var w := 96
	var h := 34
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# 1. 后脑羽冠与颅骨 (x=3..31, y=4..25)
	for y in range(4, 27):
		for x in range(3, 32):
			var dx := (float(x) - 17.5) / 13.0
			var dy := (float(y) - 15.0) / 10.2
			# 后脑两簇白鹈鹕微翘枕冠羽
			var crest := (x < 9 and y >= 7 and y <= 14 and ((y == 8 and x >= 4) or (y == 11 and x >= 5)))
			if dx * dx + dy * dy > 1.0 and not crest:
				continue
			var col := C_LIT
			if dy < -0.58:
				col = C_SPEC if x > 11 else C_RIM
			elif dy < -0.18:
				col = C_RIM
			elif dy < 0.25:
				col = C_LIT
			elif dy < 0.62:
				col = C_MID
			else:
				col = C_SHD1
			# 眼周写实裸皮浅斑 (x=19..28, y=10..16)
			if x >= 19 and x <= 28 and y >= 10 and y <= 16 and (dx * dx + dy * dy < 0.86):
				col = C_LORES if y > 11 else C_LIT
			img.set_pixel(x, y, col)

	# 从眼眶向后散开的枕羽，暗面与羽颈同色。
	for plume in 5:
		for j in 10:
			var pos := Vector2i(13-j, 7+plume*3+roundi(sin(j*0.35)*1.5)-j/3)
			img.set_pixelv(pos, C_RIM if plume<3 else C_LIT)
			img.set_pixelv(pos+Vector2i.DOWN, C_LIT if plume<3 else C_MID)
	for j in 9:
		img.set_pixel(17+j, 10-absi(j-5)/3, C_BEAK_L)
	# 2. 64px 超长水平骨质上喙 + 末端鹰钩状甲钉 (x=26..92)
	for x in range(26, 93):
		var bt := float(x - 26) / 66.0
		var top_y := 11.0 + bt * 2.2 + (pow((bt - 0.86) / 0.14, 2.0) * 3.8 if bt > 0.86 else 0.0)
		var bot_y := 19.0 - bt * 1.4 + (pow((bt - 0.88) / 0.12, 1.5) * 6.5 if bt > 0.88 else 0.0)
		for y in range(int(floor(top_y)), int(ceil(bot_y)) + 1):
			if y < 1 or y >= h - 1:
				continue
			var col := C_BEAK_M
			if bt > 0.89:
				col = C_BEAK_HOOK if y > int(top_y) + 1 else C_BEAK_L
			elif y <= int(top_y) + 1:
				col = C_SPEC if (bt < 0.72 and x % 4 != 0) else C_BEAK_L
			elif y == int(top_y) + 2:
				col = C_BEAK_L
			elif y >= int(bot_y):
				col = C_POUCH_D
			elif y == int(top_y) + 4 and x < 78:
				col = C_POUCH_M # 上喙纵向鼻沟线，极增写实度
			img.set_pixel(x, y, col)
	_outline_alpha(img, C_BEAK_OUT)
	# 眼窝底槽留深色小凹槽，供独立实时追踪眼珠层叠在 (22, 13)
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			if dx * dx + dy * dy <= 4:
				img.set_pixel(22 + dx, 13 + dy, Color("#0a111a"))
	_cache["head"] = ImageTexture.create_from_image(img)
	return _cache["head"]

static func eye_pupil_tex(excited := false) -> ImageTexture:
	var key := "pupil_1" if excited else "pupil_0"
	if _cache.has(key):
		return _cache[key]
	# 写实冷漠小黑豆眼 + 1px 寒星反光（锁定飞鱼时瞳孔旁亮起锐利双星高光）
	var rows := [
		".ooo.",
		"oBBWo",
		"oBBBo",
		"oHBBo",
		".ooo.",
	] if excited else [
		".ooo.",
		"oBWBo",
		"oBBBo",
		"oBBBo",
		".ooo.",
	]
	var pal := {
		".": Color(0, 0, 0, 0),
		"o": Color("#1d2b38"),
		"B": Color("#05080f"),
		"W": Color("#f5fbff"),
		"H": Color("#a9e8ff"),
	}
	_cache[key] = _bake_rows(rows, pal)
	return _cache[key]

static func eyelid_tex() -> ImageTexture:
	if _cache.has("lid"):
		return _cache["lid"]
	var rows := [
		".lllll.",
		"lLLLLLl",
		"lmmmmml",
		".ooooo.",
	]
	var pal := {
		".": Color(0, 0, 0, 0), "l": C_LIT, "L": C_RIM, "m": C_LORES, "o": C_OUT,
	}
	_cache["lid"] = _bake_rows(rows, pal)
	return _cache["lid"]

static func pouch_jaw_tex(stage: int) -> ImageTexture:
	var st := clampi(stage, 0, 3)
	var key := "pouch_%d" % st
	if _cache.has(key):
		return _cache[key]
	# 88x48 下颌骨与伸缩皮质大喉囊（铰链锚点在 (6, 4) 对应头骨口角 (26, 19)）
	# st=0 收拢窄褶, st=1 威慑微张, st=2 捕食吞天巨兜(深42px!), st=3 含鱼沉坠鼓胀皮兜
	var w := 88
	var h := 48
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var len_px: int = [62, 63, 64, 61][st]
	var max_sag: float = [6.5, 16.0, 39.5, 33.0][st]
	var jaw_drop_end: float = [1.0, 9.0, 22.0, 5.0][st]
	for x in range(4, 4 + len_px):
		var t := float(x - 4) / float(len_px)
		var rim_y := 4.0 + t * jaw_drop_end
		# 喉囊弧形下垂曲线：st=3 含鱼时重心偏中后部鼓出浑圆大鱼肚
		var skew := pow(t, 0.72) if st != 3 else pow(t, 0.58)
		var belly := sin(clampf(skew, 0.0, 1.0) * PI) * max_sag
		if st == 3:
			belly += sin(clampf(t * 1.4, 0.0, 1.0) * PI) * 4.5
		var bot_y := rim_y + maxf(2.5, belly)
		for y in range(int(floor(rim_y)), mini(h - 2, int(ceil(bot_y)) + 1)):
			var vr := (float(y) - rim_y) / maxf(1.0, bot_y - rim_y)
			var col := C_POUCH_M
			if y <= int(rim_y) + 1:
				col = C_BEAK_L if t > 0.15 else C_BEAK_M # 下颌硬骨缘
			elif vr < 0.24 and st == 2:
				col = Color("#2e120c") # 大张嘴时深不见底的口腔内壁阴影
			elif vr < 0.52:
				col = C_POUCH_L if (st >= 2 and absf(t - 0.46) < 0.24) else C_POUCH_M
			elif vr < 0.82:
				col = C_POUCH_M
			else:
				col = C_POUCH_D
			# 皮囊放射状弹性肌理褶皱
			if st >= 1 and vr > 0.28 and int(x - vr * 9.0) % 8 == 0:
				col = C_POUCH_D if vr > 0.55 else C_POUCH_M
			# st=3 含鱼态：半透明琥珀皮囊中心隐约透出挣扎的深色鱼影！
			if st == 3 and t > 0.26 and t < 0.64 and vr > 0.36 and vr < 0.72:
				col = Color("#3a2824") if vr > 0.48 else Color("#6e4328")
			img.set_pixel(x, y, col)
	_outline_alpha(img, C_BEAK_OUT)
	_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


static func fish_tex(frame := 0) -> ImageTexture:
	var f := posmod(frame, 4)
	var key := "fish_%d" % f
	if _cache.has(key):
		return _cache[key]
	# 20x11 四帧流线型深海银鳞沙丁鱼（头朝右：深青鱼背 + 银白侧线鳞光 + 分叉摆尾，彻底告别荧光胶囊球！）
	var frames := [
		[
			".......oooooo.......",
			".....ooddddddoo.....",
			"oo..odddmmmmdddoo...",
			"oTooodmmHHHHmmdddo..",
			".oTodmHHWWWWHEmddoo.",
			"..oodmmmmmmmgmmdddo.",
			".oTodmsSSSSssmmddo..",
			"oTooodsSSSSssddoo...",
			"oo...oooooooooo.....",
			"........oo..........",
			"....................",
		],
		[
			".......oooooo.......",
			".....ooddddddoo.....",
			".oo.odddmmmmdddoo...",
			".oToodmmHHHHmmdddo..",
			"..oodmHHWWWWHEmddoo.",
			"..oodmmmmmmmgmmdddo.",
			"..oodmsSSSSssmmddo..",
			".oToodsSSSSssddoo...",
			".oo..oooooooooo.....",
			".......oo...........",
			"....................",
		],
		[
			".......oooooo.......",
			".....ooddddddoo.....",
			"....odddmmmmdddoo...",
			"oo.oodmmHHHHmmdddo..",
			"oToodmHHWWWWHEmddoo.",
			".oTodmmmmmmmgmmdddo.",
			"oToodmsSSSSssmmddo..",
			"oo..odsSSSSssddoo...",
			".....oooooooooo.....",
			"........oo..........",
			"....................",
		],
		[
			".......oooooo.......",
			".....ooddddddoo.....",
			".oo.odddmmmmdddoo...",
			".oToodmmHHHHmmdddo..",
			"..oodmHHWWWWHEmddoo.",
			"..oodmmmmmmmgmmdddo.",
			"..oodmsSSSSssmmddo..",
			".oToodsSSSSssddoo...",
			".oo..oooooooooo.....",
			".........oo.........",
			"....................",
		],
	]
	var pal := {
		".": Color(0, 0, 0, 0),
		"o": Color("#06101c"),
		"T": Color("#6edbec"), # 尾鳍半透青灰
		"d": Color("#285c89"), # 深海青蓝鱼背
		"m": Color("#409bb8"), # 中调青鳞
		"g": Color("#132838"), # 鳃裂弧线
		"s": Color("#528097"), # 下腹暗银
		"S": Color("#afdeec"), # 银腹受光
		"H": Color("#70e8fa"), # 侧线幽蓝微光
		"W": Color("#dff7ff"), # 鳞脊高光
		"E": Color("#05080f"), # 写实黑鱼眼
	}
	_cache[key] = _bake_rows(frames[f], pal)
	return _cache[key]

static func urchin_tex(primed := false, frame := 0) -> ImageTexture:
	var key := "urch_%d_%d" % [int(primed), posmod(frame, 2)]
	if _cache.has(key):
		return _cache[key]
	var rows := [
		".......oo.......",
		"..o....ss....o..",
		"...o..oSSo..o...",
		".o..oo.dd.oo..o.",
		"..os.oddddo.so..",
		"...odddmmdddo...",
		".oo.dmmoommd.oo.",
		"oSSsdmomomddsSSo",
		".oo.dmmoommd.oo.",
		"...odddmmdddo...",
		"..os.oddddo.so..",
		".o..oo.dd.oo..o.",
		"...o..oSSo..o...",
		"..o....ss....o..",
		".......oo.......",
	] if frame % 2 == 0 else [
		".......oo.......",
		"...o...ss...o...",
		"....o.oSSo.o....",
		"..o.oo.dd.oo.o..",
		"...osoddddoso...",
		".o.odddmmdddo.o.",
		"oSSsdmmoommdSSSo",
		".oo.dmomommd.oo.",
		"oSSsdmmoommdSSSo",
		".o.odddmmdddo.o.",
		"...osoddddoso...",
		"..o.oo.dd.oo.o..",
		"....o.oSSo.o....",
		"...o...ss...o...",
		".......oo.......",
	]
	var pal := {
		".": Color(0, 0, 0, 0),
		"o": Color("#080d18") if not primed else Color("#4a1208"),
		"d": Color("#562d53") if not primed else Color("#cc3818"),
		"m": Color("#934260") if not primed else Color("#ff7830"),
		"s": Color("#d76a71") if not primed else Color("#ffb848"),
		"S": Color("#ffb192") if not primed else Color("#fff4b0"),
	}
	_cache[key] = _bake_rows(rows, pal)
	return _cache[key]

static func feather_particle_tex(variant := 0) -> ImageTexture:
	var key := "fth_%d" % posmod(variant, 2)
	if _cache.has(key):
		return _cache[key]
	var rows := [
		"..ooo..",
		".oWWLo.",
		"oWLLmo.",
		".ommmo.",
		"..ooo..",
	] if variant % 2 == 0 else [
		".oooo..",
		"oWWWLo.",
		".oLLmo.",
		"..ooo..",
	]
	var pal := {".": Color(0, 0, 0, 0), "o": C_OUT, "W": C_SPEC, "L": C_RIM, "m": C_MID}
	_cache[key] = _bake_rows(rows, pal)
	return _cache[key]

static func splash_drop_tex(big := false) -> ImageTexture:
	var key := "drop_1" if big else "drop_0"
	if _cache.has(key):
		return _cache[key]
	var rows := [
		".oo.",
		"oWWo",
		"oCCo",
		".oo.",
	] if big else [
		".o.",
		"oWo",
		".o.",
	]
	var pal := {".": Color(0, 0, 0, 0), "o": Color("#091c2e"), "W": Color("#e6fbff"), "C": Color("#6bd6f0")}
	_cache[key] = _bake_rows(rows, pal)
	return _cache[key]

static func badge_tex() -> ImageTexture:
	var rows := [
		"....oooooo....",
		"..ooyyyyyyoo..",
		".oyyHHHHHHyyo.",
		".oyHddWWddHyo.",
		"oyHdWWWWyyHdyo",
		"oyHdWWyyyyHdyo",
		"oyHdyyBBBBHdyo",
		"oyHddddyyHHdyo",
		".oyHddddddyyo.",
		".oyyddddddyyo.",
		"..ooyyyyyyoo..",
		"....oooooo....",
	]
	var pal := {
		".": Color(0, 0, 0, 0), "o": Color("#090e1c"),
		"y": Color("#d89c32"), "H": Color("#ffe98a"), "d": Color("#4a2f16"),
		"W": Color("#f2fbff"), "B": Color("#f08c2e"),
	}
	return _bake_rows(rows, pal)

# 巢底落在石台上，后沿托住尾羽，前沿遮住一小段腹羽。只在首次加载时铺枝。
static func nest_tex(front: bool) -> ImageTexture:
	var key := "nest_front" if front else "nest_back"
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(124, 36, false, Image.FORMAT_RGBA8)
	var bark := [Color("#251e29"), Color("#4f3434"), Color("#724632"), Color("#90603e"), Color("#be8954")]
	for x in range(10, 111):
		var curve := pow(absf(x-62.0)/58.0, 3.0)
		var top := 26 - roundi(8*curve) if front else 19 - roundi(9*curve)
		var bottom := 35 - roundi(14*curve)
		img.fill_rect(Rect2i(x, top, 1, bottom-top), bark[0])
	var rng := RandomNumberGenerator.new()
	rng.seed = 651 if front else 652
	for layer in range(4, -1, -1):
		for i in 10:
			var x0 := i*12 + rng.randi_range(-6, 3)
			var span := rng.randi_range(17, 32)
			var tilt := rng.randi_range(-3, 3)
			var base := (25 if front else 17) + layer*2 + rng.randi_range(-1, 1)
			var trim := rng.randi_range(0, 7) + layer*2
			var tone := rng.randi_range(2, 3)
			for j in span:
				var x := x0 + j
				if x < trim or x > 122-trim:
					continue
				var arc := pow(absf(x-62.0)/61.0, 3.0)
				var y := base + roundi(tilt*(2.0*j/span-1.0) - 10*arc)
				if y > 32 or y < 1 or (x > 108 and y > 25):
					continue
				img.set_pixel(x, y+2, bark[0])
				img.set_pixel(x, y+1, bark[1])
				img.set_pixel(x, y, bark[tone] if j%9 else bark[1])
				if j < 6 and layer < 2:
					img.set_pixel(x, y-1, bark[4])
	if front:
		# 碎草横穿枝层，枝尖露出巢沿。
		for i in 17:
			var x0 := rng.randi_range(7, 103)
			var y0 := 29 - roundi(11 * pow(absf(x0-62.0)/60.0, 3.0))
			var rise := rng.randf_range(0.22, 0.57)
			var side := 1 if i % 2 else -1
			for j in rng.randi_range(10, 19):
				var x := x0 + side*j
				if x < 1 or x >= 123:
					break
				var y := y0 - roundi(j * rise)
				img.set_pixel(x, y+1, bark[0])
				img.set_pixel(x, y, bark[3] if i%3 else bark[2])
		# 外伸的两根分叉枯枝打破巢沿的圆弧，枝梢指向池面。
		var twig := {"a": bark[1], "b": bark[2], "c": bark[3], "d": bark[4]}
		_paint_rows(img, Vector2i(94, 6), [
			".................c............",
			".................bc...........",
			"..................bc........cd",
			"..................abc.....cca.",
			"...................bc..cccb...",
			"...................dcccbba....",
			"................cccbba........",
			"......c......dccbbaa..........",
			".......cb..cccbaa.............",
			"........cccbaa.........ccccc..",
			".......ccbbaa......dcccbb.....",
			".....ccbbba.....cccbbba.......",
			"...cccbba....cccbbaa..........",
			".cccbbaa.ccccbbba.............",
			"cbbbaa.ccbbbaa................",
		], twig)
		_paint_rows(img, Vector2i(0, 2), [
			".....c..........",
			".....bc.........",
			"......b.........",
			"c.....bc........",
			".cc....b........",
			"..bcc..bc.......",
			"....bc.bc.......",
			".....bccb.......",
			"......bccb......",
			".......abc......",
			".cc......bc.....",
			"...ccc...abc....",
			"......cc..abc...",
			"........cc.bb...",
			"..........ccc...",
			"...........bcc..",
			".............cc.",
		], twig)
		# 一根掉落的飞羽斜插在巢口，羽轴收进枝间。
		for i in 24:
			var y := 7 + roundi(i*0.92)
			var w := mini(5, mini(i, 21-i))
			for k in range(-w, w+1):
				if absi(k) >= 3 and (i+k/2)%5 == 0:
					continue
				img.set_pixel(9+i+k, y, C_MID if k < 0 else C_LIT)
			img.set_pixel(9+i, y, C_RIM)
		_paint_rows(img, Vector2i(67, 25), [
			"..................bbb..",
			"b.....b..b..b....bbbbb.",
			"bb...b..b..b..b.bb.bbbb",
			".bbbbbbbbbbbbbbbbbbbbbb",
			"bb...b..b..b..b..bbbb..",
			"b.....b..b..b.....bbbbb",
		], {"b": Color("#a49d8e")})
	_outline_alpha(img, C_OUT)
	_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]

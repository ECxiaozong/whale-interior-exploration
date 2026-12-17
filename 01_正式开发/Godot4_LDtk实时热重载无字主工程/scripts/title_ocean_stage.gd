extends RefCounted
## 一镜到底海面舞台与《大白鲨》反差开场像素美术渲染器（320x180 逻辑像素网格，零文字、零 #000 死黑、零抗锯齿矢量）。
## 所有动态生成贴图均绑定在实例上，随场景释放零 RID 残留。

const HIPPO_SHEET := preload("res://assets/sprites/hippo_base_sheet.png")
const HUD_ICONS := preload("res://assets/ui/hud_icons_sheet.png")

const LOGICAL_W := 320
const LOGICAL_H := 180
const WATER_Y := 56
const ABYSS_DARK := Color("#040712")

var _crest_tex: ImageTexture
var _orange_tex: ImageTexture
var _fin_tex: ImageTexture
var _whale_closed_tex: ImageTexture
var _whale_open_tex: ImageTexture

func _init() -> void:
	_crest_tex = _build_crest_tex()
	_orange_tex = _build_orange_tex()
	_fin_tex = _build_fin_tex()
	_whale_closed_tex = _build_abyss_whale_tex(false)
	_whale_open_tex = _build_abyss_whale_tex(true)

func _build_orange_tex() -> ImageTexture:
	var rows := [
		"....oooo....",
		"...osssso...",
		"..ooossooo..",
		".olhhllmmmo.",
		".olhllmmmmo.",
		".olllmmmmddo",
		".ommmmmmmddo",
		".ommmmmmdddo",
		".odmmmmmddo.",
		"..oddddddo..",
		"...oooooo...",
		"............",
	]
	var pal := {
		"o": Color("#2a1216"), "s": Color("#5fd97e"), "h": Color("#fff5c0"),
		"l": Color("#ffb94e"), "m": Color("#f56e36"), "d": Color("#b53724"),
	}
	return _stamp_rows(rows, pal)

func _build_fin_tex() -> ImageTexture:
	var rows := [
		"........oo....",
		".......ohmo...",
		"......ohmmmo..",
		".....ohmmmmmo.",
		"....ohmmmmmmdo",
		"...ohmmmmmmddo",
		"..ohmmmmmmmddo",
		".ohmmmmmmmmddo",
		"ohmmmmmmmmmddo",
		"oooooooooooooo",
	]
	var pal := {
		"o": Color("#091526"), "h": Color("#6ccbe0"),
		"m": Color("#234564"), "d": Color("#13283f"),
	}
	return _stamp_rows(rows, pal)

func _stamp_rows(rows: Array, pal: Dictionary) -> ImageTexture:
	var h := rows.size()
	var w := String(rows[0]).length()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		var line := String(rows[y])
		for x in w:
			var ch := line[x]
			if pal.has(ch):
				img.set_pixel(x, y, pal[ch])
	return ImageTexture.create_from_image(img)

func _build_crest_tex() -> ImageTexture:
	# 96x34 纯无字巨鲸徽章：饱满抹香鲸/座头鲸剪影 + 喷水星芒 + 胸鳍 + 暗蓝柔光衬底防云层穿帮
	var w := 96
	var h := 34
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var outline := Color("#081628")
	var hi := Color("#c8fcff")
	var mid := Color("#5cd7e8")
	var lo := Color("#236888")
	var belly := Color("#93efe6")
	var gold := Color("#ffe26d")
	# 鲸躯轮廓：左高扬尾鳍(12..23) -> 尾柄(24..34) -> 饱满背脊与方圆巨鲸额头(35..80)
	for x in range(12, 82):
		var top := 99
		var bot := -1
		if x < 23:
			var sp := 23 - x
			top = 13 - int(sp * 0.75)
			bot = 15 + int(sp * 0.55)
		elif x < 34:
			var u := float(x - 23) / 11.0
			top = int(round(lerpf(14.0, 12.0, u)))
			bot = int(round(lerpf(17.0, 21.0, u)))
		else:
			var u := float(x - 34) / 47.0
			# 前额浑圆厚实（经典像素巨鲸大头轮廓）
			var dome := sin(pow(u, 0.72) * PI)
			top = int(round(14.5 - dome * 6.5))
			bot = int(round(19.5 + sin(u * PI * 0.92) * 5.2))
			if u > 0.86:
				top += int(round((u - 0.86) * 26.0))
				bot -= int(round((u - 0.86) * 18.0))
		for y in range(maxi(1, top), mini(h - 2, bot + 1)):
			if x < 21 and absi(y - 14) < (20 - x) / 2:
				continue
			var col := mid
			if y == top or y == bot or x == 81 or (x == 12):
				col = outline
			elif y <= top + 2:
				col = hi
			elif y >= bot - 3 and x > 38:
				col = belly if (x + y) % 2 == 0 else lo
			elif y >= bot - 1:
				col = lo
			img.set_pixel(x, y, col)
	# 下垂胸鳍 + 微笑鲸口线 + 金色鲸眼
	for fx in range(48, 58):
		for fy in range(23, 28 - (fx - 48) / 3):
			img.set_pixel(fx, fy, outline if (fy == 27 - (fx - 48) / 3 or fx == 48) else lo)
	for mx in range(69, 80):
		img.set_pixel(mx, 20 + (mx - 69) / 5, outline)
	img.set_pixel(67, 17, outline)
	img.set_pixel(68, 17, gold)
	# 鲸顶喷水双弧水珠 + 顶部祭坛金星 (cx=62)
	for sy in range(5, 9):
		img.set_pixel(62, sy, hi)
	img.set_pixel(59, 6, mid)
	img.set_pixel(65, 6, mid)
	for dx in range(-3, 4):
		img.set_pixel(62 + dx, 3, Color("#fff8cf") if dx == 0 else gold)
	for dy in range(-2, 3):
		img.set_pixel(62, 3 + dy, Color("#fff8cf") if dy == 0 else gold)
	# 底部双层海浪托纹
	for x in range(20, 78):
		var wy := 29 + int(round(sin(float(x) * 0.30) * 1.2))
		img.set_pixel(x, wy, Color("#7bf4ff") if x % 3 != 0 else lo)
	return ImageTexture.create_from_image(img)

func _build_abyss_whale_tex(mouth_open: bool) -> ImageTexture:
	# 184x140 《大白鲨》海报式水下垂直仰视深渊巨鲸（140px 高确保浮出水面时底缘仍稳稳铺满屏幕底边无截断线）
	var w := 184
	var h := 140
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx := w / 2
	var rim := Color("#2c5b7c")
	var skin_hi := Color("#17344f")
	var skin_mid := Color("#0c1c30")
	var skin_lo := Color("#060d1c")
	var maw_in := Color("#160d29")
	var maw_deep := Color("#060916")
	var tooth := Color("#dff3fc")
	for y in range(4, h):
		var v := float(y - 4) / float(h - 4)
		var half_w := int(round((34.0 if mouth_open else 20.0) + pow(v, 0.56) * 56.0))
		# 张口态顶部直接豁开成宽阔 U 型深渊巨口，带弧形下颌唇线与鲸齿列
		var u_norm := clampf(v / 0.46, 0.0, 1.0)
		var jaw_gap := int(round(sqrt(maxf(0.0, 1.0 - u_norm * u_norm)) * 46.0)) if (mouth_open and v < 0.46) else 0
		for dx in range(-half_w, half_w + 1):
			var ax := absi(dx)
			var px := cx + dx
			if px < 0 or px >= w:
				continue
			if mouth_open and jaw_gap > 0 and ax < jaw_gap:
				var edge_dist := jaw_gap - ax
				var on_lip := v > 0.40 or edge_dist <= 3
				if on_lip and ((ax + y) / 3) % 2 == 0:
					img.set_pixel(px, y, tooth if edge_dist >= 2 else Color("#8ab6cc"))
				else:
					var throat_col := maw_in if ((px + y) % 3 == 0 and v < 0.30) else maw_deep
					img.set_pixel(px, y, throat_col)
				continue
			var edge := half_w - ax
			var col := skin_mid
			if edge == 0:
				col = rim
			elif edge <= 3:
				col = skin_hi
			elif v > 0.58 or (ax < half_w / 2 and (px + y) % 2 == 0):
				col = skin_lo
			if ax < half_w - 6 and ax % 7 == 0 and y > 44 and (y % 3 != 0):
				col = Color("#132a42")
			img.set_pixel(px, y, col)
	return ImageTexture.create_from_image(img)

func draw_stage(canvas: CanvasItem, t: float, intro_t: float, in_intro: bool, crest_alpha: float) -> void:
	# intro_t 节拍：0..2.8 扑腾追橘 | 2.8..5.8 小背鳍虚惊(小河豚) | 5.8..9.2 深渊巨鲸睁眼上浮 | 9.2..11.8 巨口漩涡吞入
	var dark_mix := 0.0
	if in_intro and intro_t > 5.6:
		dark_mix = clampf((intro_t - 5.6) / 2.8, 0.0, 0.78)
	var swallow := clampf((intro_t - 9.15) / 2.35, 0.0, 1.0) if in_intro else 0.0
	# 1. 分带像素晴空与落日海平线（随巨鲸逼近渐沉入诡谲深青）
	var sky_bands := [
		[0, 14, Color("#1c3f5c"), Color("#091628")],
		[14, 28, Color("#2d6785"), Color("#0d2238")],
		[28, 41, Color("#569eab"), Color("#15354c")],
		[41, 50, Color("#9be0cf"), Color("#1f4961")],
		[50, WATER_Y, Color("#ffe6a3"), Color("#29586c")],
	]
	for b in sky_bands:
		var c: Color = (b[2] as Color).lerp(b[3] as Color, dark_mix)
		canvas.draw_rect(Rect2(0, int(b[0]), LOGICAL_W, int(b[1]) - int(b[0])), c)
	# 像素暖阳与云带
	var sun_col := Color("#fff3bd").lerp(Color("#6cb5c4"), dark_mix)
	canvas.draw_rect(Rect2(242, 18, 14, 14), Color(sun_col.r, sun_col.g, sun_col.b, 0.28))
	canvas.draw_rect(Rect2(245, 21, 8, 8), sun_col)
	var cloud_x := int(floor(fmod(t * 4.0, 360.0))) - 40
	var cloud_c := Color("#d8faf2").lerp(Color("#294e66"), dark_mix)
	canvas.draw_rect(Rect2(cloud_x, 19, 26, 3), cloud_c)
	canvas.draw_rect(Rect2(cloud_x + 5, 17, 14, 2), cloud_c)
	canvas.draw_rect(Rect2((cloud_x + 170) % 340 - 20, 27, 20, 2), cloud_c)

	# 2. 水下 2/3 深渊渐变（致敬《大白鲨》上窄下深构图，底色严守 #040712 绝不触碰 #000000）
	var sea_bands := [
		[WATER_Y, 72, Color("#154866"), Color("#0a2338")],
		[72, 94, Color("#0f334d"), Color("#08192c")],
		[94, 124, Color("#0a2036"), Color("#061122")],
		[124, 152, Color("#061224"), Color("#050b18")],
		[152, LOGICAL_H, ABYSS_DARK, ABYSS_DARK],
	]
	for sb in sea_bands:
		var sc: Color = (sb[2] as Color).lerp(sb[3] as Color, dark_mix)
		canvas.draw_rect(Rect2(0, int(sb[0]), LOGICAL_W, int(sb[1]) - int(sb[0])), sc)
	# 水下 2px 阶梯像素天光束与浮游荧光微粒
	var ray_alpha := (1.0 - dark_mix * 0.85) * 0.14
	if ray_alpha > 0.01:
		for r_i in 4:
			var rx0 := 46 + r_i * 68 + int(round(sin(t * 0.8 + float(r_i)) * 3.0))
			for step in 18:
				canvas.draw_rect(Rect2(rx0 - step, WATER_Y + 2 + step * 4, 8, 4), Color(0.56, 0.96, 1.0, ray_alpha * (1.0 - float(step) / 19.0)))
	for m_i in 14:
		var mx := int(posmod(int(m_i * 47 + floor(t * (3.0 + float(m_i % 3)))), LOGICAL_W))
		var my := WATER_Y + 12 + int(posmod(int(m_i * 29 - floor(t * (2.0 + float(m_i % 4)) * (3.0 if swallow > 0.0 else 1.0))), 108))
		canvas.draw_rect(Rect2(mx, my, 1, 1), Color(0.45, 0.94, 1.0, 0.36 + 0.22 * sin(t * 2.4 + float(m_i))))

	# 3. 水底巨鲸：标题页隐约巡游暗影 vs 开场动画垂直上浮睁眼张口！
	_draw_whale_and_actors(canvas, t, intro_t, in_intro, swallow, crest_alpha)

func _draw_whale_and_actors(canvas: CanvasItem, t: float, intro_t: float, in_intro: bool, swallow: float, crest_alpha: float) -> void:
	var cx := 160
	# A. 深渊巨鲸层
	if not in_intro or intro_t < 5.5:
		# 标题态水底隐约水平巡游巨影（埋伏笔，不抢存档卡视线）
		var sx := int(round(128.0 + sin(t * 0.35) * 26.0))
		var sy := 138 + int(round(cos(t * 0.5) * 2.0))
		canvas.draw_texture_rect(_whale_closed_tex, Rect2(sx - 56, sy, 112, 54), false, Color(0.55, 0.78, 0.95, 0.24))
	else:
		var rise := clampf((intro_t - 5.5) / 3.5, 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - rise, 2.2)
		var wy := int(round(lerpf(168.0, 48.0, eased) - swallow * 6.0))
		var mouth_open := intro_t >= 9.05
		var wtex := _whale_open_tex if mouth_open else _whale_closed_tex
		canvas.draw_texture_rect(wtex, Rect2(cx - 92, wy, 184, 140), false, Color(1, 1, 1, clampf(rise * 1.35, 0.0, 1.0)))
		# 7.0s 古神双鲸眼骤然睁开（稳嵌在巨鲸两侧太阳穴内，青金异光 + 竖瞳）
		if intro_t >= 7.0:
			var eye_open := clampf((intro_t - 7.0) / 0.35, 0.0, 1.0)
			var ey := wy + (46 if mouth_open else 40)
			var ex_off := 49 if mouth_open else 38
			var eh := maxi(1, int(round(3.0 * eye_open)))
			for sgn: int in [-1, 1]:
				var ex: int = cx + sgn * ex_off
				canvas.draw_rect(Rect2(ex - 4, ey - eh, 8, eh * 2), Color(0.32, 0.95, 1.0, 0.32 * eye_open))
				canvas.draw_rect(Rect2(ex - 3, ey - maxi(1, eh - 1), 6, maxi(1, (eh - 1) * 2)), Color("#ffe77a"))
				canvas.draw_rect(Rect2(ex, ey - maxi(1, eh - 1), 1, maxi(1, (eh - 1) * 2)), ABYSS_DARK)

	# B. 小背鳍冷幽默假动作（2.8s 逼近 -> 4.55s 蹦出呆萌小河豚吐泡泡游走）
	if in_intro and intro_t >= 2.8 and intro_t < 6.0:
		if intro_t < 4.55:
			var p := clampf((intro_t - 2.8) / 1.75, 0.0, 1.0)
			var fx := int(round(lerpf(28.0, 118.0, p)))
			var fy := WATER_Y - 9 + int(round(sin(intro_t * 14.0) * 1.0))
			canvas.draw_texture(_fin_tex, Vector2(fx, fy))
			canvas.draw_rect(Rect2(fx - 5, WATER_Y - 1, 5, 2), Color("#bbfbff"))
		else:
			var gp := clampf((intro_t - 4.55) / 1.45, 0.0, 1.0)
			var px := int(round(lerpf(118.0, 74.0, gp)))
			var py := WATER_Y - 11 - int(round(sin(minf(1.0, gp * 2.2) * PI) * 7.0))
			canvas.draw_texture_rect_region(HUD_ICONS, Rect2(px, py, 16, 16), Rect2(64, 16, 16, 16), Color(1, 1, 1, 1.0 - gp * 0.35))
			canvas.draw_rect(Rect2(px + 15, py - int(gp * 10.0), 2, 2), Color("#b8fbff"))

	# C. 漩涡倒灌水帘（巨口张开时海面下陷）
	if swallow > 0.01:
		var funnel_w := int(round(lerpf(14.0, 42.0, swallow)))
		for col_i in range(-funnel_w, funnel_w + 1, 2):
			var depth := int(round((1.0 - float(absi(col_i)) / float(maxi(1, funnel_w))) * 36.0 * swallow))
			canvas.draw_rect(Rect2(cx + col_i, WATER_Y - 1, 2, depth + 4), Color("#5cd7e8") if absi(col_i) % 4 == 0 else Color("#154866"))

	# D. 小河马与漂浮红橘子（复用官方 32x32 精灵帧）
	var bob := sin(t * 2.8) * 1.6
	var hx := 134.0
	var ox := 178.0
	if in_intro:
		var chase := clampf(intro_t / 2.5, 0.0, 1.0)
		hx = lerpf(118.0, 148.0, chase)
		ox = lerpf(172.0, 168.0, chase)
		if intro_t >= 3.1 and intro_t < 4.7:
			hx -= sin(clampf((intro_t - 3.1) / 0.5, 0.0, 1.0) * PI * 0.5) * 5.0
	var sink_y := pow(swallow, 1.65) * 56.0
	hx = lerpf(hx, float(cx - 4), swallow * 0.85)
	ox = lerpf(ox, float(cx + 8), swallow * 0.85)
	var hy := float(WATER_Y - 20) + bob + sink_y
	var oy := float(WATER_Y - 7) + sin(t * 3.3 + 1.1) * 1.5 + sink_y * 1.06
	var anim_row := 1 if (in_intro and (intro_t < 2.6 or swallow > 0.05)) else 0
	var frame := int(floor(t * (9.0 if anim_row == 1 else 5.0))) % 4
	var hippo_alpha := 1.0 - clampf((swallow - 0.72) / 0.25, 0.0, 1.0)
	if hippo_alpha > 0.02:
		canvas.draw_texture_rect_region(HIPPO_SHEET, Rect2(round(hx), round(hy), 32, 32),
			Rect2(frame * 32, anim_row * 32, 32, 32), Color(1, 1, 1, hippo_alpha))
		canvas.draw_texture_rect(_orange_tex, Rect2(round(ox), round(oy), 12, 12), false, Color(1, 1, 1, hippo_alpha))
		# 虚惊像素感叹水珠（纯像素块 '!' 符号，零字体）
		if in_intro and ((intro_t >= 3.25 and intro_t < 4.55) or (intro_t >= 7.05 and intro_t < 9.4)):
			var ex_x := int(round(hx + 15.0))
			var ex_y := int(round(hy - 7.0))
			var alert_c := Color("#ffe26d") if intro_t < 5.0 else Color("#ff6e7a")
			canvas.draw_rect(Rect2(ex_x, ex_y, 2, 4), alert_c)
			canvas.draw_rect(Rect2(ex_x, ex_y + 5, 2, 2), alert_c)

	# E. 海面像素波浪高光盖在河马下半身，营造真实泡水感
	for wx in range(0, LOGICAL_W, 4):
		if swallow > 0.15 and absi(wx - cx) < int(34.0 * swallow):
			continue
		var wave_off := int(round(sin(t * 3.2 + float(wx) * 0.16) * 1.2))
		canvas.draw_rect(Rect2(wx, WATER_Y + wave_off, 4, 2), Color("#7bf4ff").lerp(Color("#397890"), clampf(intro_t - 5.6, 0.0, 1.0) * 0.6 if in_intro else 0.0))
		canvas.draw_rect(Rect2(wx, WATER_Y + 2 + wave_off, 4, 3), Color(0.08, 0.28, 0.40, 0.78))

	# F. 顶部纯无字巨鲸徽章与转场深渊遮幕
	if crest_alpha > 0.01:
		var cy := 5 + int(round(sin(t * 1.8) * 1.0))
		canvas.draw_texture_rect(_crest_tex, Rect2(cx - 48, cy, 96, 34), false, Color(1, 1, 1, crest_alpha))
	if in_intro and intro_t > 10.95:
		var curtain := clampf((intro_t - 10.95) / 0.75, 0.0, 1.0)
		canvas.draw_rect(Rect2(0, 0, LOGICAL_W, LOGICAL_H), Color(ABYSS_DARK.r, ABYSS_DARK.g, ABYSS_DARK.b, curtain))

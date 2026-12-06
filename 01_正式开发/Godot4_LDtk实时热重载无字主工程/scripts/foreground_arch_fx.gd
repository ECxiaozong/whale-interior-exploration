extends Node2D
## 像素级无缝前景建筑（z_index=6）：按当前幕骨砖色板自动压暗融合，主角可从背后穿过。
## 支持 sprite="fg_pillar"（通顶无缝刻槽巨柱）与 sprite="fg_bridge"（拱桥腹拱 + 前景低护栏）。

const Grid := preload("res://scripts/room_grid.gd")
const ACT1_PALETTE := [Color("#09111f"), Color("#182c46"), Color("#315478"), Color("#78aec8")]

var _kind := "fg_pillar"
var _rect := Rect2(Vector2(-8, -32), Vector2(16, 64))
var _act := 1
var _seed := 0

func configure(kind: String, size: Vector2, act: int, world_pos: Vector2) -> void:
	_kind = kind
	_rect = Rect2(-size * 0.5, size)
	_act = clampi(act, 1, 6)
	_seed = absi(int(roundf(world_pos.x)) * 73856093 ^ int(roundf(world_pos.y)) * 19349663)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	queue_redraw()

func _palette() -> Dictionary:
	var raw: Array = Grid.ACT_BONE_PALETTES.get(_act, ACT1_PALETTE)
	var c0: Color = raw[0]
	var c1: Color = raw[1]
	var c2: Color = raw[2]
	var c3: Color = raw[3]
	# 前景比中景砖墙略沉一档，形成自然近景纵深，同时保留同一幕的色相基因与微弱受光缘。
	return {
		"void": c0.darkened(0.45),
		"deep": c0.lerp(c1, 0.32),
		"body": c1.darkened(0.24),
		"mid": c1.lerp(c2, 0.30).darkened(0.16),
		"rim": c2.lerp(c3, 0.28).darkened(0.14),
		"moss": c2.lerp(c3, 0.45).darkened(0.25),
	}

func _draw() -> void:
	var p := _palette()
	if _kind == "fg_bridge":
		_draw_bridge(p)
	else:
		_draw_pillar(p)

func _draw_pillar(p: Dictionary) -> void:
	var x0 := floorf(_rect.position.x)
	var y0 := floorf(_rect.position.y)
	var w := maxf(8.0, roundf(_rect.size.x))
	var h := maxf(16.0, roundf(_rect.size.y))
	var inset := 2.0 if w >= 14.0 else 1.0
	var sx := x0 + inset
	var sw := maxf(4.0, w - inset * 2.0)

	# 1. 连续无中缝刻槽柱身（顶部/底部无缝衔接岩体，绝不出现半腰柱头）
	draw_rect(Rect2(sx, y0, sw, h), p.body)
	# 左右外描边与深暗凹槽（左侧受光 1px 细缘，右侧沉暗过渡）
	draw_rect(Rect2(sx, y0, 1.0, h), p.void)
	draw_rect(Rect2(sx + sw - 1.0, y0, 1.0, h), p.void)
	draw_rect(Rect2(sx + 1.0, y0, 1.0, h), p.rim)
	draw_rect(Rect2(sx + sw - 2.0, y0, 1.0, h), p.deep)
	# 纵贯刻槽（偶数宽度对称排布 2 条石槽）
	if sw >= 10.0:
		var fl1 := floorf(sx + sw * 0.34)
		var fl2 := floorf(sx + sw * 0.64)
		draw_rect(Rect2(fl1, y0 + 6.0, 2.0, maxf(0.0, h - 12.0)), p.deep)
		draw_rect(Rect2(fl1 + 2.0, y0 + 6.0, 1.0, maxf(0.0, h - 12.0)), p.mid)
		draw_rect(Rect2(fl2, y0 + 6.0, 2.0, maxf(0.0, h - 12.0)), p.deep)

	# 2. 离散古骨石块横缝（每 14–18px 一道细缝 + 微弱磨损缺口，自然融入洞腔砖砌节奏）
	var y := y0 + 12.0
	var idx := 0
	while y < y0 + h - 10.0:
		draw_rect(Rect2(sx + 1.0, y, sw - 2.0, 1.0), p.void)
		draw_rect(Rect2(sx + 1.0, y + 1.0, sw - 3.0, 1.0), p.mid)
		if ((_seed + idx * 17) % 3) == 0:
			var nx := sx + 2.0 + float((_seed + idx * 11) % maxi(1, int(sw - 5.0)))
			draw_rect(Rect2(nx, y - 1.0, 2.0, 2.0), p.deep)
		y += 14.0 + float((_seed + idx * 7) % 5)
		idx += 1

	# 3. 顶部与底部渐扩石托（紧贴上下洞壁岩体，消除硬截断边缘）
	for step in 3:
		var pad := float(3 - step) * 2.0
		var cw := sw + pad * 2.0
		var cx := sx - pad
		var ty := y0 + float(step) * 2.0
		var by := y0 + h - float(step + 1) * 2.0
		draw_rect(Rect2(cx, ty, cw, 2.0), p.deep if step == 2 else p.body)
		draw_rect(Rect2(cx, ty, cw, 1.0), p.void if step == 0 else p.mid)
		draw_rect(Rect2(cx + 1.0, ty + 1.0, 1.0, 1.0), p.rim)
		draw_rect(Rect2(cx, by, cw, 2.0), p.deep if step == 2 else p.body)
		draw_rect(Rect2(cx, by, cw, 1.0), p.mid if step == 2 else p.void)
		draw_rect(Rect2(cx + 1.0, by, 1.0, 1.0), p.rim)

	# 4. 顶部石托垂落的极少量像素苔须（呼应第二幕湿润胃壁）
	for i in 3:
		var mx := x0 + float((_seed + i * 19) % maxi(2, int(w - 2.0)))
		var mlen := 3.0 + float((_seed + i * 7) % 5)
		draw_rect(Rect2(mx, y0 + 6.0, 1.0, mlen), p.moss)

func _draw_bridge(p: Dictionary) -> void:
	var x0 := floorf(_rect.position.x)
	var y0 := floorf(_rect.position.y)
	var w := maxf(32.0, roundf(_rect.size.x))
	var h := maxf(16.0, roundf(_rect.size.y))
	# 桥面基线位于矩形上沿下 5px 处：上方 5px 为前景矮石栏（主角跑过时轻遮脚部），下方为流畅弧形石拱。
	var deck_y := y0 + 5.0
	var arch_h := maxf(8.0, h - 5.0)
	var half_w := w * 0.5

	# 1. 前景低矮古石护栏与残缺垛口（z=6，跑过桥面时露出小河马全身，仅脚踝前掠过深色石栏）
	draw_rect(Rect2(x0, deck_y - 2.0, w, 3.0), p.deep)
	draw_rect(Rect2(x0, deck_y - 2.0, w, 1.0), p.rim)
	var px := x0 + 2.0
	var post_idx := 0
	while px < x0 + w - 4.0:
		var post_w := 4.0
		var broken := ((_seed + post_idx * 13) % 5) == 0 and post_idx > 0
		var post_h := 3.0 if broken else 5.0
		draw_rect(Rect2(px, deck_y - post_h, post_w, post_h), p.body)
		draw_rect(Rect2(px, deck_y - post_h, post_w, 1.0), p.rim)
		draw_rect(Rect2(px + post_w - 1.0, deck_y - post_h, 1.0, post_h), p.void)
		px += 16.0
		post_idx += 1

	# 2. 桥腹抛物线石拱（逐 2px 像素阶梯描绘，彻底无锯齿矢量感）
	var col_w := 2.0
	var cx := 0.0
	while cx < w:
		var nx := (cx + 1.0 - half_w) / maxf(1.0, half_w)
		# 抛物线拱腹：中央薄（5px），两端平滑弯垂至 arch_h（自然融进两侧桥墩/洞壁）
		var depth := roundf(5.0 + (arch_h - 5.0) * pow(absf(nx), 2.35))
		var bx := x0 + cx
		draw_rect(Rect2(bx, deck_y + 1.0, col_w, depth), p.body)
		# 拱腹下沿 2px 深影与 1px 拱券骨脊高光
		draw_rect(Rect2(bx, deck_y + depth, col_w, 1.0), p.void)
		if depth >= 6.0:
			draw_rect(Rect2(bx, deck_y + depth - 1.0, col_w, 1.0), p.mid)
		# 砖块竖缝节奏
		if int(cx) % 12 == 0 and depth >= 7.0:
			draw_rect(Rect2(bx, deck_y + 2.0, 1.0, depth - 3.0), p.deep)
		cx += col_w

	# 3. 拱腹下方稀疏细苔须（极克制，增强有机融入度）
	for i in maxi(2, int(w / 28.0)):
		var tx := x0 + 10.0 + float(i) * 26.0 + float((_seed + i * 11) % 7)
		if tx >= x0 + w - 8.0:
			break
		var nx := (tx - (x0 + half_w)) / maxf(1.0, half_w)
		var base_y := deck_y + roundf(5.0 + (arch_h - 5.0) * pow(absf(nx), 2.35)) + 1.0
		var mlen := 3.0 + float((_seed + i * 5) % 4)
		draw_rect(Rect2(tx, base_y, 1.0, mlen), p.moss)

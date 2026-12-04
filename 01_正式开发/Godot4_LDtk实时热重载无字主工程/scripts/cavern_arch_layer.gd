extends Node2D
## 中后景鲸腔骨肋拱券、器官专属垂挂剪影与静谧遗迹地标（z=-3，平涂 2~3 阶明暗 + 1px 轮廓高光，零棋盘抖动）。

var _ribs: Array[Dictionary] = []
var _hangers: Array[Dictionary] = []
var _relics: Array[Dictionary] = []
var _pal: Dictionary = {}
var _act := 1

func _is_air(w: int, h: int, raw: PackedInt32Array, x: int, y: int) -> bool:
	if x < 0 or x >= w or y < 0 or y >= h:
		return false
	return raw[y * w + x] == 0

func configure(w: int, h: int, raw: PackedInt32Array, offset: Vector2, pal: Dictionary, act: int, blocked_rects: Array[Rect2]) -> void:
	_pal = pal
	_act = clampi(act, 1, 6)
	_ribs.clear()
	_hangers.clear()
	_relics.clear()

	# 1. 有机弯曲鲸肋拱券（取代笔直工业方柱：带拱肩弧度、椎骨节段缝与 1px 侧缘高光）
	for x in range(3, w - 3):
		if (x + 2) % 7 != 0:
			continue
		var run_start := -1
		for y in range(1, h - 1):
			var air := _is_air(w, h, raw, x, y)
			if air and run_start < 0:
				run_start = y
			elif not air and run_start >= 0:
				var span_tiles := y - run_start
				if span_tiles >= 4:
					var h_hash := absi(x * 73856093 ^ run_start * 19349663)
					var px := offset.x + float(x) * 16.0 + 4.0
					var py := offset.y + float(run_start) * 16.0
					var ph := float(span_tiles) * 16.0
					var curve_dir := 1.0 if (h_hash % 2 == 0) else -1.0
					_ribs.append({
						"x": px, "y": py, "h": ph,
						"dir": curve_dir,
						"arch_w": 18.0 if span_tiles >= 6 else 14.0
					})
				run_start = -1

	# 2. 六幕器官专属中后景垂挂物（口腔鲸须梳帘 / 胃与海岸断锚链 / 肺支气管环 / 心脏腱索 / 大脑神经树突）
	for x in range(2, w - 2):
		if (x + 5) % 5 != 0:
			continue
		for y in range(1, h - 4):
			if not _is_air(w, h, raw, x, y) or _is_air(w, h, raw, x, y - 1):
				continue
			var clear_rows := 0
			while y + clear_rows < h - 1 and _is_air(w, h, raw, x, y + clear_rows) and clear_rows < 7:
				clear_rows += 1
			if clear_rows < 3:
				continue
			var hh := absi(x * 83492791 ^ y * 2971215073)
			if hh % 3 != 0:
				break
			var hx := offset.x + float(x) * 16.0 + 3.0 + float(hh % 7)
			var hy := offset.y + float(y) * 16.0
			var hlen := minf(float(clear_rows) * 14.0, 22.0 + float(hh % 30))
			_hangers.append({
				"x": hx, "y": hy, "len": hlen,
				"phase": fmod(hx * 17.5 + hy * 105.6, TAU),
				"seed": hh
			})
			break

	# 3. 每房最多 1 尊静谧深海遗迹/古骨剪影（对标 Animal Well 静态雕像锚点，极低对比度不抢戏）
	_pick_relic_landmark(w, h, raw, offset, blocked_rects)
	set_process(_act in [1, 4, 5] and not _hangers.is_empty())
	queue_redraw()

func _pick_relic_landmark(w: int, h: int, raw: PackedInt32Array, offset: Vector2, blocked_rects: Array[Rect2]) -> void:
	var best_score := -1
	var best_pos := Vector2.ZERO
	var best_kind := 0
	for y in range(3, h - 2):
		for x in range(4, w - 5):
			if raw[y * w + x] == 0 or raw[(y - 1) * w + x] != 0:
				continue
			# 需要连续 3 格平整实心地面 + 上方 3×3 净空
			var flat_ok := true
			for dx in [-1, 0, 1]:
				if raw[y * w + (x + dx)] not in [1, 3, 4]:
					flat_ok = false
					break
				for dy in [1, 2, 3]:
					if not _is_air(w, h, raw, x + dx, y - dy):
						flat_ok = false
						break
			if not flat_ok:
				continue
			var world_r := Rect2(offset.x + float(x - 1) * 16.0, offset.y + float(y - 2) * 16.0, 48.0, 32.0)
			var hit_entity := false
			for br in blocked_rects:
				if br.grow(16.0).intersects(world_r):
					hit_entity = true
					break
			if hit_entity:
				continue
			var score := absi((x * 374761393) ^ (y * 668265263)) % 1000
			if score > best_score:
				best_score = score
				best_pos = Vector2(offset.x + float(x) * 16.0 + 8.0, offset.y + float(y) * 16.0)
				best_kind = (_act + x + y) % 3
	if best_score >= 0:
		_relics.append({"pos": best_pos, "kind": best_kind})

func _process(_dt: float) -> void:
	queue_redraw()

func _draw() -> void:
	if _pal.is_empty():
		return
	var t := Time.get_ticks_msec() * 0.001
	var shade: Color = _pal.back_wall
	shade.a = 0.44 if _act == 1 else 0.60
	var mid: Color = _pal.back_rib
	mid.a = 0.52 if _act == 1 else 0.68
	var rim: Color = _pal.stal
	rim.a = 0.36
	var dark_seam := Color(0.01, 0.02, 0.05, 0.46)

	# 1. 雕刻沟槽古鲸骨柱 + 拱顶弧托（与视差远景雕柱统一风格，告别僵硬平涂电线杆）
	for rib in _ribs:
		var rx: float = rib.x
		var ry: float = rib.y
		var rh: float = rib.h
		var dir: float = rib.dir
		var segs := maxi(4, int(rh / 8.0))
		for i in segs:
			var u := float(i) / float(segs)
			var bow := roundf(sin(u * PI) * 2.0 * dir)
			var seg_y := ry + float(i) * 8.0
			var seg_h := minf(8.0, ry + rh - seg_y)
			var w_px := 10.0 if (u > 0.12 and u < 0.88) else 12.0
			var sx := roundf(rx + bow - (w_px - 8.0) * 0.5)
			draw_rect(Rect2(sx, seg_y, w_px, seg_h), shade)
			# 纵向石柱沟槽纹
			draw_rect(Rect2(sx + 2.0, seg_y, 2.0, seg_h), mid)
			draw_rect(Rect2(sx + 6.0, seg_y, 2.0, seg_h), mid)
			draw_rect(Rect2(sx + (1.0 if dir > 0.0 else w_px - 2.0), seg_y, 1.0, seg_h), rim)
			if i > 0 and i % 3 == 0:
				draw_rect(Rect2(sx, seg_y, w_px, 1.0), dark_seam)
				draw_rect(Rect2(sx + 1.0, seg_y + 1.0, w_px - 2.0, 1.0), rim)
		var aw: float = rib.arch_w
		for step in 3:
			var sw := aw - float(step) * 4.0
			draw_rect(Rect2(roundf(rx + 4.0 - sw * 0.5), ry + float(step) * 3.0, sw, 3.0), mid if step == 0 else shade)
			draw_rect(Rect2(roundf(rx + 4.0 - sw * 0.5), ry + rh - float(step + 1) * 3.0, sw, 3.0), mid if step == 0 else shade)

	# 2. 器官专属中景垂挂物
	for h in _hangers:
		_draw_organ_hanger(h, t, shade, mid, rim)

	# 3. 静谧遗迹/古骨剪影地标
	for rel in _relics:
		_draw_relic(rel.pos, int(rel.kind), shade, mid, rim)

func _draw_organ_hanger(h: Dictionary, t: float, shade: Color, mid: Color, rim: Color) -> void:
	var hx: float = h.x
	var hy: float = h.y
	var hlen: float = h.len
	match _act:
		1: # 口腔：成排鲸须板梳帘（微幅呼吸摆动）
			for strand in 3:
				var sx := hx + float(strand - 1) * 4.0
				var slen := hlen * (1.0 - float(strand) * 0.18)
				var steps := int(slen / 3.0)
				for i in steps:
					var u := float(i) / maxf(1.0, float(steps))
					var sway := roundf(sin(t * 1.1 + float(h.phase) + float(strand) * 0.7 - u * 1.6) * u * 2.0)
					draw_rect(Rect2(sx + sway, hy + float(i) * 3.0, 2.0 if i < 3 else 1.0, 3.0), mid if strand == 1 else shade)
		2, 6: # 胃袋/海岸：沉船锈蚀断锚链（极克制 10% 人类航海遗痕）
			var links := int(hlen / 5.0)
			for i in links:
				var ly := hy + float(i) * 5.0
				if i % 2 == 0:
					draw_rect(Rect2(hx - 1.0, ly, 3.0, 4.0), mid)
					draw_rect(Rect2(hx, ly + 1.0, 1.0, 2.0), Color(0, 0, 0, 0.45))
				else:
					draw_rect(Rect2(hx, ly, 1.0, 5.0), rim)
		4: # 心脏：慢节拍搏动心腱索
			var pulse := 1.0 + 0.12 * sin(t * 2.4 + float(h.phase))
			var steps := int(hlen / 3.0)
			for i in steps:
				var u := float(i) / maxf(1.0, float(steps))
				var dx := roundf(sin(u * PI) * 2.5 * pulse)
				draw_rect(Rect2(hx + dx, hy + float(i) * 3.0, 2.0, 3.0), mid)
		5: # 鲸脑：分叉神经树突与突触微星点
			var steps := int(hlen / 3.0)
			for i in steps:
				var py := hy + float(i) * 3.0
				draw_rect(Rect2(hx, py, 1.0, 3.0), mid)
				if i > 2 and i % 3 == 0:
					var side := 1.0 if ((int(h.seed) + i) % 2 == 0) else -1.0
					draw_rect(Rect2(hx + side * 2.0, py + 1.0, 2.0, 1.0), shade)
					var glint: Color = _pal.moss_glow
					glint.a = 0.22 + 0.14 * sin(t * 2.0 + float(i) + float(h.phase))
					draw_rect(Rect2(hx + side * 4.0, py + 1.0, 1.0, 1.0), glint)
		_: # 肺腔：环状气道软骨短垂柱
			var rings := int(hlen / 4.0)
			for i in rings:
				var ry := hy + float(i) * 4.0
				draw_rect(Rect2(hx - 2.0, ry, 5.0, 2.0), mid)
				draw_rect(Rect2(hx - 1.0, ry + 2.0, 3.0, 2.0), shade)

func _draw_relic(pos: Vector2, kind: int, shade: Color, mid: Color, rim: Color) -> void:
	var x := roundf(pos.x)
	var y := roundf(pos.y)
	match kind:
		0: # 半掩鲸椎骨拱龛
			draw_rect(Rect2(x - 10.0, y - 4.0, 20.0, 4.0), shade)
			draw_rect(Rect2(x - 7.0, y - 14.0, 4.0, 10.0), mid)
			draw_rect(Rect2(x + 3.0, y - 14.0, 4.0, 10.0), mid)
			draw_rect(Rect2(x - 5.0, y - 18.0, 10.0, 4.0), mid)
			draw_rect(Rect2(x - 4.0, y - 19.0, 8.0, 1.0), rim)
		1: # 残破沉船半轮舵（稀疏深海沉船遗迹）
			draw_rect(Rect2(x - 9.0, y - 3.0, 18.0, 3.0), shade)
			draw_rect(Rect2(x - 7.0, y - 11.0, 14.0, 8.0), shade)
			draw_rect(Rect2(x - 5.0, y - 13.0, 10.0, 2.0), mid)
			draw_rect(Rect2(x - 1.0, y - 16.0, 2.0, 13.0), mid)
			draw_rect(Rect2(x - 9.0, y - 9.0, 18.0, 2.0), mid)
			draw_rect(Rect2(x - 1.0, y - 16.0, 1.0, 2.0), rim)
		_: # 远古菊石螺旋化石
			draw_rect(Rect2(x - 8.0, y - 12.0, 16.0, 12.0), shade)
			draw_rect(Rect2(x - 6.0, y - 14.0, 12.0, 2.0), mid)
			draw_rect(Rect2(x - 4.0, y - 10.0, 8.0, 6.0), mid)
			draw_rect(Rect2(x - 2.0, y - 8.0, 4.0, 3.0), shade)
			draw_rect(Rect2(x - 5.0, y - 14.0, 6.0, 1.0), rim)

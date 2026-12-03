extends Node2D
## 多层嵌套深海洞腔装饰系统：背墙骨柱拱券（z=-3）+ 程序化水帘/酸液垂瀑（z=-2）+ 物理交互海草/顶刺/转角骨肋/荧光苔藓（z=1）+ 前景深暗剪影（z=4）。

const WATERFALL_SHADER := preload("res://scripts/cavern_waterfall.gdshader")

const ACT_PALETTES := {
	1: { # 口腔：深海冷蓝 + 珊瑚青荧光苔
		"back_wall": Color("#0e2536"), "back_rib": Color("#16354a"),
		"stal": Color("#38586e"), "stal_hi": Color("#5c859c"),
		"kelp": Color("#16474d"), "kelp_tip": Color("#38a89d"),
		"moss": Color("#1f6e78"), "moss_glow": Color("#3cf2ff"),
		"coral": Color("#cf5f6e"), "fg": Color("#040b12")
	},
	2: { # 胃袋：暗绿酸雾 + 荧光孢子
		"back_wall": Color("#13261d"), "back_rib": Color("#1e3b2b"),
		"stal": Color("#3d5c46"), "stal_hi": Color("#648c6a"),
		"kelp": Color("#21472c"), "kelp_tip": Color("#6fd44e"),
		"moss": Color("#3b7336"), "moss_glow": Color("#b2ff59"),
		"coral": Color("#b86b42"), "fg": Color("#050d08")
	},
	3: { # 肺腔：幽青气道 + 气囊绒须
		"back_wall": Color("#102433"), "back_rib": Color("#1c3a4f"),
		"stal": Color("#415e73"), "stal_hi": Color("#6c93ab"),
		"kelp": Color("#1b465c"), "kelp_tip": Color("#5ec8f0"),
		"moss": Color("#2a6780"), "moss_glow": Color("#6ee8ff"),
		"coral": Color("#6c8cd6"), "fg": Color("#040a10")
	},
	4: { # 心脏：暗红血腔 + 紫蓝微光菌
		"back_wall": Color("#26101a"), "back_rib": Color("#3d1a29"),
		"stal": Color("#633343"), "stal_hi": Color("#945064"),
		"kelp": Color("#47172a"), "kelp_tip": Color("#c94f78"),
		"moss": Color("#5e2445"), "moss_glow": Color("#e07bff"),
		"coral": Color("#e8687a"), "fg": Color("#0d0408")
	},
	5: { # 鲸脑：深渊靛紫 + 神经星苔
		"back_wall": Color("#12122b"), "back_rib": Color("#201f47"),
		"stal": Color("#3f3c73"), "stal_hi": Color("#6b67ab"),
		"kelp": Color("#231f54"), "kelp_tip": Color("#8b78ff"),
		"moss": Color("#3a337a"), "moss_glow": Color("#9ce6ff"),
		"coral": Color("#b875ff"), "fg": Color("#05050f")
	},
	6: { # 逃亡与海面：暮暗古骨 + 破晓暖苔
		"back_wall": Color("#1c1c29"), "back_rib": Color("#2e2c3d"),
		"stal": Color("#524a52"), "stal_hi": Color("#85777a"),
		"kelp": Color("#263b42"), "kelp_tip": Color("#68bfa8"),
		"moss": Color("#4c6958"), "moss_glow": Color("#ffe27a"),
		"coral": Color("#e68a5c"), "fg": Color("#08080d")
	},
}

var _back_layer: BackWallLayer
var _edge_layer: EdgeDecorLayer
var _fg_layer: FgSilhouetteLayer
var _waterfall_count := 0

func setup(grid: Node, hero: Node2D, act: int, bounds: Vector2) -> void:
	name = "CavernDecor"
	var pal: Dictionary = ACT_PALETTES[clampi(act, 1, 6)]
	if grid == null or grid._terrain_w <= 0 or grid._terrain_raw.is_empty():
		return
	var w: int = grid._terrain_w
	var h: int = grid._terrain_h
	var raw: PackedInt32Array = grid._terrain_raw
	var offset: Vector2 = grid.terrain.position

	_back_layer = BackWallLayer.new()
	_back_layer.name = "BackWallDepth"
	_back_layer.z_index = -3
	_back_layer.configure(w, h, raw, offset, pal)
	add_child(_back_layer)

	_setup_waterfalls(w, h, raw, offset, grid.water_pools, act)

	_edge_layer = EdgeDecorLayer.new()
	_edge_layer.name = "EdgeFloraAndTrim"
	_edge_layer.z_index = 1
	_edge_layer.configure(w, h, raw, offset, pal, hero)
	add_child(_edge_layer)

	_fg_layer = FgSilhouetteLayer.new()
	_fg_layer.name = "ForegroundFrame"
	_fg_layer.z_index = 4
	_fg_layer.configure(bounds, pal)
	add_child(_fg_layer)

func on_shot(world_pos: Vector2) -> void:
	if _edge_layer != null:
		_edge_layer.disturb_kelp(world_pos, 42.0, 58.0)

func waterfall_count() -> int:
	return _waterfall_count

func _setup_waterfalls(w: int, h: int, raw: PackedInt32Array, offset: Vector2, pools: Array, act: int) -> void:
	_waterfall_count = 0
	if pools.is_empty() or act == 5:
		return # 第五幕大脑保留静谧镜面水，不加落水帘
	for p in pools:
		var kind: int = int(p.kind)
		if kind != 1 and kind != 2:
			continue
		var rect: Rect2 = p.rect
		var col0 := clampi(int(floorf((rect.position.x - offset.x) / 16.0)) + 1, 1, w - 2)
		var col1 := clampi(int(floorf((rect.end.x - offset.x) / 16.0)) - 1, col0, w - 2)
		var surf_row := clampi(int(floorf((rect.position.y - offset.y) / 16.0)), 2, h - 1)
		var candidates: Array[Dictionary] = []
		for cx in range(col0, col1 + 1):
			var top_row := surf_row - 1
			while top_row > 0 and raw[top_row * w + cx] == 0:
				top_row -= 1
			var span := surf_row - (top_row + 1)
			if span >= 4:
				candidates.append({"x": cx, "top": top_row + 1, "span": span})
		if candidates.is_empty():
			continue
		var picked: Dictionary = candidates[candidates.size() / 2]
		var wf := ColorRect.new()
		wf.name = "CavernWaterfall_%d" % _waterfall_count
		wf.z_index = -2
		wf.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var wf_w := 12.0 if kind == 1 else 10.0
		var wx := offset.x + float(picked.x) * 16.0 + (16.0 - wf_w) * 0.5
		var wy := offset.y + float(picked.top) * 16.0 - 2.0
		var wh := maxf(24.0, rect.position.y - wy + 4.0)
		wf.position = Vector2(wx, wy)
		wf.size = Vector2(wf_w, wh)
		var mat := ShaderMaterial.new()
		mat.shader = WATERFALL_SHADER
		if kind == 2:
			mat.set_shader_parameter("core_color", Color(0.28, 0.72, 0.24, 0.44))
			mat.set_shader_parameter("foam_color", Color(0.84, 1.0, 0.52, 0.80))
			mat.set_shader_parameter("flow_speed", 3.6)
		else:
			mat.set_shader_parameter("core_color", Color(0.16, 0.58, 0.78, 0.36))
			mat.set_shader_parameter("foam_color", Color(0.68, 0.96, 1.0, 0.74))
			mat.set_shader_parameter("flow_speed", 4.8)
		mat.set_shader_parameter("seed_phase", float(picked.x) * 1.73)
		wf.material = mat
		add_child(wf)
		_waterfall_count += 1
		if _waterfall_count >= 2:
			break

class BackWallLayer extends Node2D:
	var _pillars: Array[Rect2] = []
	var _arches: Array[Dictionary] = []
	var _pal: Dictionary

	func configure(w: int, h: int, raw: PackedInt32Array, offset: Vector2, pal: Dictionary) -> void:
		_pal = pal
		_pillars.clear()
		_arches.clear()
		# 在洞腔中后景布置间隔 7 格的暗色深海骨柱与拱肩，彻底打破空旷浮空感。
		for x in range(3, w - 3):
			if (x + 3) % 7 != 0:
				continue
			var run_start := -1
			for y in range(1, h - 1):
				var air := raw[y * w + x] == 0
				if air and run_start < 0:
					run_start = y
				elif not air and run_start >= 0:
					if y - run_start >= 4:
						var px := offset.x + float(x) * 16.0 + 3.0
						var py := offset.y + float(run_start) * 16.0
						var ph := float(y - run_start) * 16.0
						_pillars.append(Rect2(px, py, 10.0, ph))
						_arches.append({"x": px - 4.0, "y": py, "w": 18.0, "h": 12.0, "top": true})
						_arches.append({"x": px - 3.0, "y": py + ph - 10.0, "w": 16.0, "h": 10.0, "top": false})
					run_start = -1
		queue_redraw()

	func _draw() -> void:
		var wall_c: Color = _pal.back_wall
		wall_c.a = 0.62
		var rib_c: Color = _pal.back_rib
		rib_c.a = 0.72
		for r in _pillars:
			draw_rect(r, wall_c)
			draw_rect(Rect2(r.position.x + 2.0, r.position.y, 2.0, r.size.y), rib_c)
			draw_rect(Rect2(r.end.x - 2.0, r.position.y, 1.0, r.size.y), Color(0, 0, 0, 0.35))
		for a in _arches:
			draw_rect(Rect2(a.x, a.y, a.w, 4.0 if a.top else 3.0), rib_c)
			draw_rect(Rect2(a.x + 2.0, a.y + (4.0 if a.top else -3.0), a.w - 4.0, 4.0), wall_c)

class EdgeDecorLayer extends Node2D:
	var _pal: Dictionary
	var _hero: Node2D
	var _corners: Array[Dictionary] = []
	var _stalactites: Array[Dictionary] = []
	var _kelps: Array[Dictionary] = []
	var _tufts: Array[Dictionary] = []

	func _cell(w: int, h: int, raw: PackedInt32Array, x: int, y: int) -> int:
		if x < 0 or x >= w or y < 0 or y >= h:
			return 1
		return raw[y * w + x]

	func configure(w: int, h: int, raw: PackedInt32Array, offset: Vector2, pal: Dictionary, hero: Node2D) -> void:
		_pal = pal
		_hero = hero
		_corners.clear()
		_stalactites.clear()
		_kelps.clear()
		_tufts.clear()
		for y in range(1, h - 1):
			for x in range(1, w - 1):
				if raw[y * w + x] != 0:
					continue
				var hash_v := absi(x * 73856093 ^ y * 19349663 ^ (w * 83492791))
				var up := _cell(w, h, raw, x, y - 1)
				var down := _cell(w, h, raw, x, y + 1)
				var left := _cell(w, h, raw, x - 1, y)
				var right := _cell(w, h, raw, x + 1, y)
				var wx := offset.x + float(x) * 16.0
				var wy := offset.y + float(y) * 16.0

				# 1. 内转角弧形骨肋托（消除生硬 90° 像素台阶感，覆盖全部实体墙材）
				var s_up := up in [1, 3, 4, 7]
				var s_down := down in [1, 3, 4, 7]
				var s_left := left in [1, 3, 4, 7]
				var s_right := right in [1, 3, 4, 7]
				if s_up and s_left:
					_corners.append({"x": wx, "y": wy, "dx": 1, "dy": 1})
				if s_up and s_right:
					_corners.append({"x": wx + 16.0, "y": wy, "dx": -1, "dy": 1})
				if s_down and s_left:
					_corners.append({"x": wx, "y": wy + 16.0, "dx": 1, "dy": -1})
				if s_down and s_right:
					_corners.append({"x": wx + 16.0, "y": wy + 16.0, "dx": -1, "dy": -1})

				# 2. 洞顶垂挂骨齿/钟乳石 & 摇曳深海海草
				if up == 1 and down == 0:
					var m := hash_v % 10
					if m < 3:
						_stalactites.append({"x": wx + 2.0 + float(hash_v % 9), "y": wy, "len": 4.0 + float((hash_v >> 3) % 7), "w": 3.0 + float((hash_v >> 6) % 3)})
					elif m == 3 and _cell(w, h, raw, x, y + 2) == 0:
						_kelps.append({
							"x": wx + 4.0 + float(hash_v % 8), "y": wy,
							"len": 16.0 + float((hash_v >> 4) % 18),
							"phase": fmod(wx * 17.5 + wy * 105.6, TAU),
							"bend": 0.0, "bend_vel": 0.0, "glow": 0.0
						})

				# 3. 地面荧光苔藓/珊瑚丛（小河马踩过会触发蓝眼泪式微光余韵！）
				if down == 1 and up == 0:
					var mf := hash_v % 9
					if mf < 4:
						_tufts.append({
							"x": wx + 2.0 + float(hash_v % 10), "y": wy + 16.0,
							"kind": mf, "h": 3.0 + float((hash_v >> 4) % 4),
							"glow": 0.0, "phase": float(hash_v % 628) * 0.01
						})
		queue_redraw()

	func disturb_kelp(world_pos: Vector2, strength: float, radius_px: float) -> void:
		for k in _kelps:
			var mid := Vector2(float(k.x), float(k.y) + float(k.len) * 0.5)
			var dist := mid.distance_to(world_pos)
			if dist < radius_px:
				var sign_dir := 1.0 if mid.x >= world_pos.x else -1.0
				var falloff := 1.0 - dist / maxf(1.0, radius_px)
				k.bend_vel = clampf(float(k.bend_vel) + sign_dir * strength * falloff, -56.0, 56.0)
				k.glow = minf(1.0, float(k.glow) + 0.85 * falloff)

	func _process(dt: float) -> void:
		var hx := -9999.0
		var hy := -9999.0
		var hvx := 0.0
		if is_instance_valid(_hero):
			hx = _hero.position.x
			hy = _hero.position.y
			if _hero is CharacterBody2D:
				hvx = (_hero as CharacterBody2D).velocity.x
		for k in _kelps:
			var mid_x: float = float(k.x) + float(k.bend) * 0.5
			var mid_y: float = float(k.y) + float(k.len) * 0.5
			var dk := Vector2(mid_x - hx, mid_y - hy).length()
			if dk < 22.0 and absf(hvx) > 6.0:
				k.bend_vel = clampf(float(k.bend_vel) + hvx * 0.16 * dt * 20.0, -48.0, 48.0)
				k.glow = minf(1.0, float(k.glow) + dt * 5.0)
			# 阻尼弹簧回弹：海草被小河马拨动或虾炮冲击后自然甩动回摆
			var bend: float = float(k.bend)
			var bvel: float = float(k.bend_vel)
			bvel += (-22.0 * bend - 3.6 * bvel) * dt
			bend = clampf(bend + bvel * dt, -11.0, 11.0)
			k.bend = bend
			k.bend_vel = bvel
			k.glow = maxf(0.0, float(k.glow) - dt * 1.4)
		for tuft in _tufts:
			var d := Vector2(tuft.x - hx, tuft.y - hy).length()
			if d < 18.0:
				tuft.glow = 1.0
			elif tuft.glow > 0.0:
				tuft.glow = maxf(0.0, tuft.glow - dt * 1.1)
		queue_redraw()

	func _draw() -> void:
		var t := Time.get_ticks_msec() * 0.001
		# 1. 内转角弧形骨肋
		for c in _corners:
			var steps := [5, 4, 3, 2, 1]
			for row in steps.size():
				var w_px: float = steps[row]
				var rx: float = c.x if c.dx > 0 else c.x - w_px
				var ry: float = c.y + float(row) if c.dy > 0 else c.y - float(row + 1)
				draw_rect(Rect2(rx, ry, w_px, 1.0), _pal.stal)
			var hx: float = c.x + (1.0 if c.dx > 0 else -2.0)
			var hy: float = c.y + (1.0 if c.dy > 0 else -2.0)
			draw_rect(Rect2(hx, hy, 1.0, 1.0), _pal.stal_hi)

		# 2. 洞顶垂挂骨齿/钟乳石
		for s in _stalactites:
			var total := int(s.len)
			for i in total:
				var u := float(i) / maxf(1.0, float(total))
				var cw := maxf(1.0, roundf(s.w * (1.0 - u * 0.85)))
				draw_rect(Rect2(roundf(s.x - cw * 0.5), s.y + float(i), cw, 1.0), _pal.stal)
				if i < total - 1:
					draw_rect(Rect2(roundf(s.x - cw * 0.5), s.y + float(i), 1.0, 1.0), _pal.stal_hi)

		# 3. 物理交互深海海草丝带（哈希相位自然摆动 + 主角/虾炮拨动回弹 + 末梢微光）
		for k in _kelps:
			var segs := int(k.len / 2.0)
			var phys_bend: float = float(k.bend)
			var kglow: float = float(k.glow)
			for i in segs:
				var u := float(i) / maxf(1.0, float(segs))
				var ambient := sin(t * 1.55 + float(k.phase) - u * 2.2) * (1.2 + u * 2.8)
				var sway := roundf(ambient + phys_bend * u * u)
				var col: Color = _pal.kelp.lerp(_pal.kelp_tip, u * 0.75).lerp(_pal.moss_glow, kglow * u * 0.65)
				draw_rect(Rect2(float(k.x) + sway, float(k.y) + float(i) * 2.0, 2.0 if u < 0.55 else 1.0, 2.0), col)

		# 4. 地面微光苔藓 / 珊瑚枝 / 贝壳碎石
		for tuft in _tufts:
			var pulse := 0.25 + 0.15 * sin(t * 2.2 + tuft.phase)
			var g: float = maxf(pulse * 0.45, tuft.glow)
			var x: float = tuft.x
			var y: float = tuft.y
			match int(tuft.kind):
				0, 1: # 荧光苔藓草簇
					var base_c: Color = _pal.moss.lerp(_pal.moss_glow, g * 0.85)
					draw_rect(Rect2(x, y - tuft.h, 1.0, tuft.h), base_c)
					draw_rect(Rect2(x + 2.0, y - maxf(2.0, tuft.h - 1.0), 1.0, maxf(2.0, tuft.h - 1.0)), base_c)
					draw_rect(Rect2(x - 2.0, y - 2.0, 1.0, 2.0), _pal.moss)
					if g > 0.18:
						var tip_c: Color = _pal.moss_glow
						tip_c.a = clampf(0.35 + g * 0.65, 0.0, 1.0)
						draw_rect(Rect2(x, y - tuft.h - 1.0, 1.0, 1.0), tip_c)
				2: # 微型分叉珊瑚芽
					draw_rect(Rect2(x, y - 4.0, 1.0, 4.0), _pal.coral)
					draw_rect(Rect2(x - 1.0, y - 4.0, 1.0, 2.0), _pal.coral)
					draw_rect(Rect2(x + 1.0, y - 5.0, 1.0, 2.0), _pal.coral)
				_: # 岸边微光碎石/贝壳
					draw_rect(Rect2(x - 1.0, y - 2.0, 3.0, 2.0), _pal.stal)
					draw_rect(Rect2(x, y - 2.0, 1.0, 1.0), _pal.stal_hi)

class FgSilhouetteLayer extends Node2D:
	var _bounds := Vector2(512, 288)
	var _pal: Dictionary

	func configure(bounds: Vector2, pal: Dictionary) -> void:
		_bounds = bounds
		_pal = pal
		queue_redraw()

	func _draw() -> void:
		# 极克制的四角前景暗骨剪影（z=4，不遮挡玩法与 HUD，瞬间拉出前景/中景/远景三层纵深）
		var fg: Color = _pal.fg
		fg.a = 0.78
		var w := _bounds.x
		var h := _bounds.y
		for corner in [
			{"x": 0.0, "y": 0.0, "dx": 1.0, "dy": 1.0},
			{"x": w, "y": 0.0, "dx": -1.0, "dy": 1.0},
			{"x": 0.0, "y": h, "dx": 1.0, "dy": -1.0},
			{"x": w, "y": h, "dx": -1.0, "dy": -1.0},
		]:
			for i in 14:
				var span := float(26 - i * 2)
				if span <= 0.0:
					break
				var rx: float = corner.x if corner.dx > 0 else corner.x - span
				var ry: float = corner.y + float(i) * 2.0 if corner.dy > 0 else corner.y - float(i + 1) * 2.0
				draw_rect(Rect2(rx, ry, span, 2.0), fg)

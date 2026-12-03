extends Node2D
## 实时物理交互流体水（1D 浅水弹簧波浪 + 像素折射焦散 + 河马/河豚/虾炮/箱子入水扰动染雾与气泡）。

const COL_W := 4.0
const SPRING_K := 0.048
const DAMPING := 0.935
const SPREAD := 0.26
const MAX_WAVE := 6.5

const PALETTES := {
	1: { # 清水（深海冷青透亮，保留水下重锚/道具高辨识度）
		"top": Color(0.14, 0.54, 0.68, 0.36),
		"deep": Color(0.05, 0.22, 0.34, 0.56),
		"crest": Color(0.74, 0.97, 1.0, 0.92),
		"foam": Color(0.92, 1.0, 1.0, 0.96),
		"caustic": Color(0.48, 0.92, 0.96, 0.34),
		"bubble": Color(0.78, 0.98, 1.0, 0.75)
	},
	2: { # 胃酸（毒绿冒泡荧光）
		"top": Color(0.36, 0.76, 0.20, 0.62),
		"deep": Color(0.14, 0.34, 0.10, 0.84),
		"crest": Color(0.84, 1.0, 0.42, 0.96),
		"foam": Color(0.95, 1.0, 0.72, 0.98),
		"caustic": Color(0.68, 1.0, 0.34, 0.38),
		"bubble": Color(0.85, 1.0, 0.50, 0.85)
	},
	6: { # 镜面水（鲸脑幽紫微光）
		"top": Color(0.34, 0.32, 0.66, 0.52),
		"deep": Color(0.12, 0.11, 0.30, 0.76),
		"crest": Color(0.84, 0.78, 1.0, 0.94),
		"foam": Color(0.96, 0.92, 1.0, 0.98),
		"caustic": Color(0.66, 0.64, 1.0, 0.34),
		"bubble": Color(0.86, 0.82, 1.0, 0.78)
	}
}

var _pools: Array[Dictionary] = []
var _hero: Node2D
var _was_in_pool: Dictionary = {}
var _was_inflated := false
var _bubbles: Array[Dictionary] = []
var _acid_bubble_cd := 0.0

func setup(pool_defs: Array[Dictionary], hero: Node2D) -> void:
	name = "InteractiveWater"
	z_index = 1
	_hero = hero
	_pools.clear()
	_was_in_pool.clear()
	_bubbles.clear()
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_NORMAL
	material = mat
	for def in pool_defs:
		var rect: Rect2 = def.rect
		var kind: int = int(def.kind)
		var count := maxi(3, int(ceilf(rect.size.x / COL_W)) + 1)
		var h := PackedFloat32Array()
		var v := PackedFloat32Array()
		var d := PackedFloat32Array()
		h.resize(count)
		v.resize(count)
		d.resize(count)
		h.fill(0.0)
		v.fill(0.0)
		d.fill(0.0)
		_pools.append({
			"rect": rect,
			"kind": kind if PALETTES.has(kind) else 1,
			"count": count,
			"h": h,
			"v": v,
			"dye": d,
			"phase": fmod(rect.position.x * 0.07 + rect.position.y * 0.03, TAU)
		})

func pool_count() -> int:
	return _pools.size()

func max_wave_displacement() -> float:
	var best := 0.0
	for p in _pools:
		for val: float in p.h:
			best = maxf(best, absf(val))
	return best

func disturb_at(world_pos: Vector2, impulse: float, radius_px := 18.0, dye_boost := 0.75) -> void:
	for p in _pools:
		var rect: Rect2 = p.rect
		if world_pos.x < rect.position.x - radius_px or world_pos.x > rect.end.x + radius_px:
			continue
		if world_pos.y < rect.position.y - 26.0 or world_pos.y > rect.end.y + 12.0:
			continue
		_inject_pool(p, world_pos.x, impulse, radius_px, dye_boost)

func _inject_pool(p: Dictionary, world_x: float, impulse: float, radius_px: float, dye_boost: float) -> void:
	var rect: Rect2 = p.rect
	var count: int = p.count
	var v: PackedFloat32Array = p.v
	var dye: PackedFloat32Array = p.dye
	for i in count:
		var cx := rect.position.x + float(i) * COL_W
		var dist := absf(cx - world_x)
		if dist <= radius_px:
			var falloff := 1.0 - dist / maxf(1.0, radius_px)
			v[i] = clampf(v[i] + impulse * falloff, -5.5, 5.5)
			dye[i] = minf(1.0, dye[i] + dye_boost * falloff)
	p.v = v
	p.dye = dye
	if absf(impulse) >= 0.9 and _bubbles.size() < 48:
		for b in mini(4, int(ceilf(absf(impulse) * 1.4))):
			var bx := clampf(world_x + randf_range(-8.0, 8.0), rect.position.x + 2.0, rect.end.x - 2.0)
			var by := minf(rect.end.y - 2.0, rect.position.y + randf_range(4.0, maxf(6.0, rect.size.y * 0.7)))
			_bubbles.append({
				"x": bx, "y": by, "top": rect.position.y + 1.0,
				"vy": randf_range(-18.0, -32.0), "kind": p.kind, "size": 2.0 if b == 0 else 1.0
			})

func _physics_process(dt: float) -> void:
	if _pools.is_empty():
		return
	var t := Time.get_ticks_msec() * 0.001
	var hero_valid := is_instance_valid(_hero)
	var hero_rect := Rect2()
	var hero_vel := Vector2.ZERO
	var hero_inflated := false
	if hero_valid:
		hero_rect = _hero.body_rect() if _hero.has_method("body_rect") else Rect2(_hero.position - Vector2(7, 15), Vector2(14, 15))
		hero_vel = _hero.velocity if "velocity" in _hero else Vector2.ZERO
		hero_inflated = bool(_hero.inflated) if "inflated" in _hero else false

	for idx in _pools.size():
		var p: Dictionary = _pools[idx]
		var rect: Rect2 = p.rect
		if hero_valid:
			var inside := rect.intersects(hero_rect)
			var prev: bool = _was_in_pool.get(idx, false)
			var hx := hero_rect.get_center().x
			if inside and not prev:
				# 入水真实激浪！
				var splash := clampf(hero_vel.y * 0.018, 0.9, 3.8)
				_inject_pool(p, hx, splash, 18.0, 0.9)
			elif not inside and prev:
				# 出水拉扯水花
				_inject_pool(p, hx, -clampf(absf(hero_vel.y) * 0.012, 0.6, 2.4), 14.0, 0.65)
			elif inside:
				# 水中游动持续尾流 + 河豚膨胀浮力冲击波
				if absf(hero_vel.x) > 12.0:
					_inject_pool(p, hx, clampf(sin(t * 14.0) * absf(hero_vel.x) * 0.0055, -1.2, 1.2), 12.0, 0.22)
				if hero_inflated and not _was_inflated:
					_inject_pool(p, hx, -3.2, 26.0, 1.0)
			_was_in_pool[idx] = inside

		# 1D 弹簧波浪 + 邻居传播 + 染雾耗散
		var count: int = p.count
		var h: PackedFloat32Array = p.h
		var v: PackedFloat32Array = p.v
		var dye: PackedFloat32Array = p.dye
		for i in count:
			var ambient := sin(t * 2.0 + p.phase + float(i) * 0.42) * 0.014
			v[i] += -SPRING_K * h[i] + ambient
			v[i] *= DAMPING
			h[i] = clampf(h[i] + v[i], -MAX_WAVE, MAX_WAVE)
			dye[i] = maxf(0.0, dye[i] - dt * 0.55)
		for _pass in 3:
			for i in count:
				if i > 0:
					var dl := SPREAD * (h[i] - h[i - 1])
					v[i - 1] += dl
					h[i - 1] = clampf(h[i - 1] + dl * 0.22, -MAX_WAVE, MAX_WAVE)
				if i < count - 1:
					var dr := SPREAD * (h[i] - h[i + 1])
					v[i + 1] += dr
					h[i + 1] = clampf(h[i + 1] + dr * 0.22, -MAX_WAVE, MAX_WAVE)
		# 池壁微阻尼，保持真实反射感又不发散
		h[0] *= 0.82
		h[count - 1] *= 0.82
		p.h = h
		p.v = v
		p.dye = dye

	_was_inflated = hero_inflated
	# 胃酸池周期自发冒气泡
	_acid_bubble_cd -= dt
	if _acid_bubble_cd <= 0.0:
		_acid_bubble_cd = 0.28
		for p in _pools:
			if p.kind == 2 and _bubbles.size() < 48:
				var rect: Rect2 = p.rect
				_bubbles.append({
					"x": randf_range(rect.position.x + 3.0, rect.end.x - 3.0),
					"y": rect.end.y - 2.0,
					"top": rect.position.y + 1.0,
					"vy": randf_range(-14.0, -24.0),
					"kind": 2,
					"size": 1.0
				})
	for i in range(_bubbles.size() - 1, -1, -1):
		var b: Dictionary = _bubbles[i]
		b.y += b.vy * dt
		if b.y <= b.top:
			_bubbles.remove_at(i)
	queue_redraw()

func _draw() -> void:
	var t := Time.get_ticks_msec() * 0.001
	for p in _pools:
		var rect: Rect2 = p.rect
		var pal: Dictionary = PALETTES[p.kind]
		var count: int = p.count
		var h: PackedFloat32Array = p.h
		var dye: PackedFloat32Array = p.dye
		var bottom_y := rect.end.y
		for i in count - 1:
			var x := rect.position.x + float(i) * COL_W
			var col_w := minf(COL_W, rect.end.x - x)
			if col_w <= 0.0:
				continue
			var wave := (h[i] + h[i + 1]) * 0.5
			var surf_y := clampf(roundf(rect.position.y + wave), rect.position.y - 5.0, bottom_y - 3.0)
			var total_h := bottom_y - surf_y
			var top_band := minf(7.0, total_h * 0.45)
			var agitation := clampf(dye[i] + absf(wave) * 0.16, 0.0, 1.0)

			# 1. 上层透光水体 + 深层压暗水体（像素分阶，立体感十足）
			var top_col: Color = pal.top.lerp(pal.caustic, agitation * 0.42)
			draw_rect(Rect2(x, surf_y, col_w, top_band), top_col)
			if total_h > top_band:
				draw_rect(Rect2(x, surf_y + top_band, col_w, total_h - top_band), pal.deep)

			# 2. 水下动态焦散与扰动染雾条（像素级水平折射带）
			var shim := sin(t * 2.6 + float(i) * 0.65 + p.phase) * 0.5 + 0.5
			if total_h >= 8.0 and (shim > 0.52 or agitation > 0.25):
				var caust_y := surf_y + 3.0 + floorf(shim * minf(6.0, total_h - 6.0))
				var caust_col: Color = pal.caustic
				caust_col.a = clampf(caust_col.a * (0.55 + agitation * 1.1), 0.14, 0.72)
				draw_rect(Rect2(x, caust_y, col_w, 1.0), caust_col)

			# 3. 锐利 1-2px 亮泡沫波峰线（受激浪处自动变白发亮）
			var crest_col: Color = pal.crest.lerp(pal.foam, agitation)
			draw_rect(Rect2(x, surf_y, col_w, 1.0), crest_col)
			if agitation > 0.28:
				var under_foam := crest_col
				under_foam.a *= 0.55
				draw_rect(Rect2(x, surf_y + 1.0, col_w, 1.0), under_foam)

	for b in _bubbles:
		var bcol: Color = PALETTES[b.kind].bubble
		draw_rect(Rect2(roundf(b.x), roundf(b.y), b.size, b.size), bcol)

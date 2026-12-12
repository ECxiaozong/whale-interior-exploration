extends Node2D
## 实时物理交互流体水 + 蓝眼泪夜光藻（静止幽深暗海蓝，入水/游动/河豚/虾炮搅动瞬间爆发明亮海滩蓝荧光与局部水光）。

const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const REFRACT_SHADER := preload("res://scripts/water_refract.gdshader")
const COL_W := 4.0
const SPRING_K := 0.048
const DAMPING := 0.935
const SPREAD := 0.26
const MAX_WAVE := 6.5

const PALETTES := {
	1: { # 清水（静谧深渊镜面蓝 + 蓝眼泪夜光藻：静止幽暗映倒影，入水搅动才爆发海滩蓝荧光！）
		"top": Color(0.04, 0.16, 0.30, 0.20),
		"deep": Color(0.02, 0.06, 0.15, 0.38),
		"crest": Color(0.28, 0.50, 0.72, 0.68),
		"foam": Color(0.32, 0.92, 1.0, 0.94),
		"caustic": Color(0.18, 0.68, 0.88, 0.30),
		"tear_glow": Color(0.18, 0.88, 1.0, 0.82),
		"bubble": Color(0.45, 0.92, 1.0, 0.82)
	},
	2: { # 胃酸（毒绿冒泡荧光）
		"top": Color(0.36, 0.76, 0.20, 0.62),
		"deep": Color(0.14, 0.34, 0.10, 0.84),
		"crest": Color(0.84, 1.0, 0.42, 0.96),
		"foam": Color(0.95, 1.0, 0.72, 0.98),
		"caustic": Color(0.68, 1.0, 0.34, 0.38),
		"tear_glow": Color(0.76, 1.0, 0.36, 0.80),
		"bubble": Color(0.85, 1.0, 0.50, 0.85)
	},
	6: { # 镜面水（鲸脑幽紫微光）
		"top": Color(0.34, 0.32, 0.66, 0.52),
		"deep": Color(0.12, 0.11, 0.30, 0.76),
		"crest": Color(0.84, 0.78, 1.0, 0.94),
		"foam": Color(0.96, 0.92, 1.0, 0.98),
		"caustic": Color(0.66, 0.64, 1.0, 0.34),
		"tear_glow": Color(0.72, 0.70, 1.0, 0.84),
		"bubble": Color(0.86, 0.82, 1.0, 0.78)
	}
}

var _pools: Array[Dictionary] = []
var _hero: Node2D
var _was_in_pool: Dictionary = {}
var _splash_cd: Dictionary = {}
var _was_inflated := false
var _bubbles: Array[Dictionary] = []
var _acid_bubble_cd := 0.0
var _clock := 0.0
var _tear_light: PointLight2D = null
var _tear_energy := 0.0
var _clear_palette := {}

func _palette(kind: int) -> Dictionary:
	return _clear_palette if kind != 2 and not _clear_palette.is_empty() else PALETTES[kind]

# 物理按行合并，阶梯池底会分成上下两个矩形。绘制时按列连通，
# 让每段相连的水柱只有一个波峰，保留真实池底和水中的岛。
static func surface_runs(defs: Array[Dictionary]) -> Array[Dictionary]:
	var runs: Array[Dictionary] = []
	var edges: Array[float] = []
	for pool in defs:
		var r: Rect2 = pool.rect
		for x in [r.position.x, r.end.x]:
			if not edges.has(x):
				edges.append(x)
	edges.sort()
	for i in range(1, edges.size()):
		var left := edges[i-1]
		var right := edges[i]
		var spans: Array[Dictionary] = []
		for pool in defs:
			var r: Rect2 = pool.rect
			if r.position.x <= left and r.end.x >= right:
				spans.append({"kind":pool.kind, "rect":Rect2(left,r.position.y,right-left,r.size.y)})
		spans.sort_custom(func(a,b): return a.rect.position.y < b.rect.position.y)
		for j in range(spans.size()-1, 0, -1):
			var upper := spans[j-1]
			var lower := spans[j]
			if upper.kind == lower.kind and upper.rect.end.y >= lower.rect.position.y:
				upper.rect.end.y = maxf(upper.rect.end.y,lower.rect.end.y)
				spans.remove_at(j)
		for span in spans:
			var merged := false
			for run in runs:
				var r: Rect2 = run.rect
				if run.kind == span.kind and r.end.x == left and r.position.y == span.rect.position.y and r.end.y == span.rect.end.y:
					run.rect.end.x = right
					merged = true
					break
			if not merged:
				runs.append(span)
	# 绕过水下平台的相通水柱共享水位，平台底下不能再出现倒影和泡沫边。
	for run in runs:
		run.level = run.rect.position.y
	var changed := true
	while changed:
		changed = false
		for a in runs:
			for b in runs:
				if a.kind != b.kind or a.level <= b.level:
					continue
				var ra: Rect2 = a.rect
				var rb: Rect2 = b.rect
				if (ra.end.x == rb.position.x or rb.end.x == ra.position.x) and ra.position.y < rb.end.y and rb.position.y < ra.end.y:
					a.level = b.level
					changed = true
	return runs

func setup(pool_defs: Array[Dictionary], hero: Node2D, clear_palette := {}) -> void:
	_clear_palette = clear_palette
	name = "InteractiveWater"
	z_index = 1
	_hero = hero
	_pools.clear()
	_was_in_pool.clear()
	_splash_cd.clear()
	_bubbles.clear()
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = mat
	var bbc := BackBufferCopy.new()
	bbc.name = "WaterScreenCopy"
	bbc.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	bbc.z_index = -2
	add_child(bbc)
	var has_clear := false
	for def in surface_runs(pool_defs):
		var rect: Rect2 = def.rect
		var kind: int = int(def.kind)
		var depth: float = rect.position.y - def.level
		if kind == 1:
			has_clear = true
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
		var eff_kind := kind if PALETTES.has(kind) else 1
		var refract_mat: ShaderMaterial = null
		# 为清水池与胃酸池挂载屏幕空间正弦折射 + 深海衰减层（镜面水 kind=6 保持专属倒影着色器）
		var daylight := eff_kind != 2 and not _clear_palette.is_empty()
		if eff_kind == 1 or eff_kind == 2 or daylight:
			var rrect := ColorRect.new()
			rrect.name = "WaterRefract"
			rrect.z_index = -1
			rrect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rrect.position = rect.position
			rrect.size = rect.size
			refract_mat = ShaderMaterial.new()
			refract_mat.shader = REFRACT_SHADER
			refract_mat.set_shader_parameter("pool_height_px", rect.size.y)
			refract_mat.set_shader_parameter("depth_offset", depth)
			refract_mat.set_shader_parameter("biolum_energy", 0.0)
			refract_mat.set_shader_parameter("is_acid", 1.0 if eff_kind == 2 else 0.0)
			refract_mat.set_shader_parameter("aero_daylight", daylight)
			refract_mat.set_shader_parameter("aero_mirror", daylight and eff_kind == 6)
			var p_pal := _palette(eff_kind)
			refract_mat.set_shader_parameter("tint_top", p_pal.top)
			refract_mat.set_shader_parameter("tint_deep", p_pal.deep)
			refract_mat.set_shader_parameter("tear_color", p_pal.tear_glow)
			rrect.material = refract_mat
			add_child(rrect)
		_pools.append({
			"rect": rect,
			"kind": eff_kind,
			"submerged": depth > 0.0,
			"count": count,
			"h": h,
			"v": v,
			"dye": d,
			"refract_mat": refract_mat,
			"phase": fmod(rect.position.x * 0.07 + rect.position.y * 0.03, TAU)
		})
	# 蓝眼泪扰动动态点光源：清水受搅动时照亮水池与水底暗物，静止时回落幽暗微蓝。
	if has_clear:
		_tear_light = PointLight2D.new()
		_tear_light.name = "BlueTearsLight"
		_tear_light.texture = Atmosphere.light_texture()
		_tear_light.texture_scale = 1.45
		_tear_light.color = Color("#34e8ff")
		_tear_light.energy = 0.0
		_tear_light.blend_mode = Light2D.BLEND_MODE_ADD
		_tear_light.enabled = false
		add_child(_tear_light)

func pool_count() -> int:
	return _pools.size()

func max_wave_displacement() -> float:
	var best := 0.0
	for p in _pools:
		for val: float in p.h:
			best = maxf(best, absf(val))
	return best

func max_biolum_glow() -> float:
	var best := 0.0
	for p in _pools:
		for val: float in p.dye:
			best = maxf(best, val)
	return best

func disturb_at(world_pos: Vector2, impulse: float, radius_px := 18.0, dye_boost := 0.85) -> void:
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
	if p.kind == 1 and _tear_light != null and is_instance_valid(_tear_light):
		_tear_light.position = Vector2(clampf(world_x, rect.position.x + 4.0, rect.end.x - 4.0), rect.position.y + 6.0)
		_tear_energy = minf(0.95, maxf(_tear_energy, 0.42 + absf(impulse) * 0.22))
		_tear_light.enabled = true
	if absf(impulse) >= 0.8 and _bubbles.size() < 56:
		for b in mini(5, int(ceilf(absf(impulse) * 1.6))):
			var bx := clampf(world_x + randf_range(-10.0, 10.0), rect.position.x + 2.0, rect.end.x - 2.0)
			var by := minf(rect.end.y - 2.0, rect.position.y + randf_range(3.0, maxf(6.0, rect.size.y * 0.75)))
			_bubbles.append({
				"x": bx, "y": by, "top": rect.position.y - 1.0,
				"vy": randf_range(-16.0, -30.0), "kind": p.kind, "size": 2.0 if b == 0 else 1.0
			})

func _physics_process(dt: float) -> void:
	if _pools.is_empty():
		return
	_clock += dt
	var t := _clock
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
		var cd := maxf(0.0, float(_splash_cd.get(idx, 0.0)) - dt)
		_splash_cd[idx] = cd
		if hero_valid:
			var inside := rect.intersects(hero_rect)
			var prev: bool = _was_in_pool.get(idx, false)
			var hx := hero_rect.get_center().x
			if inside and not prev and cd <= 0.0 and absf(hero_vel.y) >= 42.0:
				var splash := clampf(hero_vel.y * 0.018, 0.95, 3.8)
				_inject_pool(p, hx, splash, 20.0, 1.0)
				_splash_cd[idx] = 0.28
			elif not inside and prev and cd <= 0.0 and absf(hero_vel.y) >= 42.0:
				_inject_pool(p, hx, -clampf(absf(hero_vel.y) * 0.012, 0.65, 2.4), 16.0, 0.78)
				_splash_cd[idx] = 0.28
			elif inside:
				if absf(hero_vel.x) > 10.0:
					_inject_pool(p, hx, clampf(sin(t * 14.0) * absf(hero_vel.x) * 0.0055, -1.2, 1.2), 14.0, 0.34)
				if hero_inflated and not _was_inflated and cd <= 0.0:
					_inject_pool(p, hx, -3.2, 28.0, 1.0)
					_splash_cd[idx] = 0.28
			_was_in_pool[idx] = inside

		var count: int = p.count
		var h: PackedFloat32Array = p.h
		var v: PackedFloat32Array = p.v
		var dye: PackedFloat32Array = p.dye
		var decay := 0.36 if p.kind == 1 else 0.55 # 蓝眼泪荧光余韵更悠长（~2.5s 温柔熄灭）
		for i in count:
			var wx := rect.position.x + float(i) * COL_W
			var ambient := sin(t * 2.1 + wx * 0.066) * 0.042 + sin(t * 3.1 - wx * 0.127) * 0.025
			v[i] += -SPRING_K * h[i] + ambient
			v[i] *= DAMPING
			h[i] = clampf(h[i] + v[i], -MAX_WAVE, MAX_WAVE)
			dye[i] = maxf(0.0, dye[i] - dt * decay)
		for _pass in 3:
			for i in count:
				if i > 0:
					var dl := SPREAD * (h[i] - h[i - 1])
					v[i - 1] += dl
					h[i - 1] = clampf(h[i - 1] + dl * 0.22, -MAX_WAVE, MAX_WAVE)
					# 蓝眼泪荧光随水波向邻格缓慢扩散
					if p.kind == 1 and dye[i] > dye[i - 1]:
						dye[i - 1] = lerpf(dye[i - 1], dye[i], 0.04)
				if i < count - 1:
					var dr := SPREAD * (h[i] - h[i + 1])
					v[i + 1] += dr
					h[i + 1] = clampf(h[i + 1] + dr * 0.22, -MAX_WAVE, MAX_WAVE)
					if p.kind == 1 and dye[i] > dye[i + 1]:
						dye[i + 1] = lerpf(dye[i + 1], dye[i], 0.04)
		h[0] *= 0.82
		h[count - 1] *= 0.82
		p.h = h
		p.v = v
		p.dye = dye
		var rmat: ShaderMaterial = p.get("refract_mat", null)
		if rmat != null:
			var peak_dye := 0.0
			for dv: float in dye:
				peak_dye = maxf(peak_dye, dv)
			rmat.set_shader_parameter("biolum_energy", peak_dye)

	_was_inflated = hero_inflated
	if _tear_light != null and is_instance_valid(_tear_light):
		_tear_energy = maxf(0.0, _tear_energy - dt * 0.48)
		_tear_light.energy = _tear_energy
		_tear_light.enabled = _tear_energy > 0.02

	_acid_bubble_cd -= dt
	if _acid_bubble_cd <= 0.0:
		_acid_bubble_cd = 0.34
		for p in _pools:
			if p.kind != 2:
				continue
			var rect: Rect2 = p.rect
			for j in ceili(rect.size.x / 84.0):
				if _bubbles.size() >= 56:
					break
				_bubbles.append({
					"x": randf_range(rect.position.x + 2.0,rect.end.x - 2.0),
					"y": rect.position.y + randf_range(4.0, maxf(5.0,rect.size.y - 2.0)),
					"top": rect.position.y + 1.0, "vy": randf_range(-14.0,-26.0),
					"kind": 2, "size": 1.0 if j % 2 == 0 else 2.0
				})
	for i in range(_bubbles.size() - 1, -1, -1):
		var b: Dictionary = _bubbles[i]
		b.y += b.vy * dt
		if b.y <= b.top:
			_bubbles.remove_at(i)
	queue_redraw()

func _draw() -> void:
	draw_water_at(_clock)

func draw_water_at(t: float) -> void:
	for p in _pools:
		var rect: Rect2 = p.rect
		var pal := _palette(p.kind)
		var count: int = p.count
		var h: PackedFloat32Array = p.h
		var dye: PackedFloat32Array = p.dye
		var bottom_y := rect.end.y
		for i in count - 1:
			var x := rect.position.x + float(i) * COL_W
			var col_w := minf(COL_W, rect.end.x - x)
			if col_w <= 0.0:
				continue
			if p.submerged:
				if p.refract_mat == null:
					draw_rect(Rect2(x, rect.position.y, col_w, rect.size.y), pal.deep)
				continue
			var wave := (h[i] + h[i + 1]) * 0.5
			var surf_y := clampf(roundf(rect.position.y + wave), rect.position.y - 5.0, bottom_y - 3.0)
			var total_h := bottom_y - surf_y
			var top_band := minf(7.0, total_h * 0.45)
			var agitation := clampf(dye[i] + absf(wave) * 0.16, 0.0, 1.0)

			# 1. 上层透光水体 + 深层压暗水体（已挂折射层的池体减淡平涂，让水下折射清晰透出）
			var has_refract: bool = p.get("refract_mat", null) != null
			var body_alpha_scale := 0.19 if has_refract else 1.0
			var top_col: Color = pal.top.lerp(pal.tear_glow, agitation * (0.68 if p.kind == 1 else 0.42))
			top_col.a *= body_alpha_scale
			draw_rect(Rect2(x, surf_y, col_w, top_band), top_col)
			if total_h > top_band:
				var deep_col: Color = pal.deep.lerp(pal.caustic, agitation * (0.28 if p.kind == 1 else 0.14))
				deep_col.a *= body_alpha_scale
				draw_rect(Rect2(x, surf_y + top_band, col_w, total_h - top_band), deep_col)

			# 2. 静谧焦散微光 + 扰动蓝眼泪星点（去除假霓虹横条，真倒影由 water_refract.gdshader 翻转水面之上实景完成）
			var shim := sin(t * 2.1 + float(i) * 0.65 + p.phase) * 0.5 + 0.5
			if p.kind != 2 and total_h >= 7.0 and agitation > 0.20:
				var caust_y := surf_y + 3.0 + floorf(shim * minf(6.0, total_h - 6.0))
				var caust_col: Color = pal.tear_glow if (p.kind == 1 and agitation > 0.25) else pal.caustic
				caust_col.a = clampf(caust_col.a * (0.42 + agitation * 1.15), 0.10, 0.78)
				draw_rect(Rect2(x, caust_y, col_w, 1.0), caust_col)
			if p.kind == 1 and (agitation > 0.18 or shim > 0.88):
				# 梦幻海滩蓝眼泪 1px 荧光细菌星点
				var speck_y := surf_y + 2.0 + floorf(fmod(float(i) * 3.7 + t * 1.4, maxf(2.0, total_h - 4.0)))
				draw_rect(Rect2(x + float(i % 3), speck_y, 1.0, 1.0), Color(0.55, 0.98, 1.0, clampf(0.45 + agitation * 0.55, 0.0, 1.0)))

			# 波尖上偶发的碎光沿水平方向移动，胃酸表面带一圈明亮的浮沫。
			var acid: bool = p.kind == 2
			var shine := maxf(0.0, sin(x * 0.11 - t * 1.9) * 0.58 + sin(x * 0.31 + t * 2.4) * 0.42)
			var crest: Color = pal.crest.lerp(pal.foam, maxf(agitation, shine))
			crest.a *= (0.50 if acid else 0.65) + shine * 0.45
			draw_rect(Rect2(x, surf_y, col_w, 1), crest)
			if agitation > 0.22 or shine > 0.48:
				var gleam: Color = pal.tear_glow
				gleam.a = 0.22 + maxf(shine, agitation) * 0.50
				draw_rect(Rect2(x, surf_y + 1, col_w, 1), gleam)
			if acid and shine > 0.71:
				draw_rect(Rect2(x, surf_y - 1, 2, 1), Color("f5ffbaca"))

	for b in _bubbles:
		var bcol: Color = _palette(b.kind).bubble
		var p := Vector2(roundf(b.x), roundf(b.y))
		if b.kind == 2 and b.size > 1:
			for d in [Vector2.UP,Vector2.LEFT,Vector2.RIGHT,Vector2.DOWN]:
				draw_rect(Rect2(p+d,Vector2.ONE), Color(bcol,0.67))
		else:
			draw_rect(Rect2(p, Vector2.ONE * b.size), bcol)

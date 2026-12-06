extends Node2D
## 《动物井》式黑底霓虹自发光描边与暗岩暖金萤火层（z=2，Additive + Unshaded）：
## 1. 沿真实洞腔暴露岩缘绘制断续 1px 霓虹发光线，叠 4 档时间噪声呼吸量化；
## 2. 在纯黑外围实心岩体深处散布 2~3px 暖黄十字萤火（#FFE08A），把纯黑变成构图与空间呼吸。

const PRESETS := {
	"mouth_sunlit": {
		"flora": Color("#38e4d8"),
		"ambient": Color(0.42, 0.50, 0.64, 1.0), "fog": Color("#061326"),
		"backdrop": Color(0.54, 0.62, 0.78, 1.0)
	},
	"baleen_violet": {
		"flora": Color("#32d8d0"),
		"ambient": Color(0.42, 0.38, 0.60, 1.0), "fog": Color("#0a061c"),
		"backdrop": Color(0.50, 0.44, 0.74, 1.0)
	},
	"coral_echo": {
		"flora": Color("#36dec8"),
		"ambient": Color(0.46, 0.37, 0.56, 1.0), "fog": Color("#0f0618"),
		"backdrop": Color(0.54, 0.42, 0.68, 1.0)
	},
	"throat_abyss": {
		"flora": Color("#36e6b4"),
		"ambient": Color(0.36, 0.48, 0.54, 1.0), "fog": Color("#041218"),
		"backdrop": Color(0.44, 0.60, 0.66, 1.0)
	},
	"act_2": {
		"flora": Color("#a7ef73"),
		"ambient": Color(0.40, 0.48, 0.42, 1.0), "fog": Color("#06140a"),
		"backdrop": Color(0.56, 0.68, 0.56, 1.0)
	},
	"act_3": {
		"flora": Color("#48d0f0"),
		"ambient": Color(0.40, 0.50, 0.62, 1.0), "fog": Color("#05101e"),
		"backdrop": Color(0.58, 0.70, 0.84, 1.0)
	},
	"act_4": {
		"flora": Color("#d45ca0"),
		"ambient": Color(0.46, 0.36, 0.44, 1.0), "fog": Color("#14050c"),
		"backdrop": Color(0.68, 0.48, 0.58, 1.0)
	},
	"act_5": {
		"flora": Color("#6ca8ff"),
		"ambient": Color(0.38, 0.42, 0.60, 1.0), "fog": Color("#06061a"),
		"backdrop": Color(0.56, 0.56, 0.84, 1.0)
	},
	"act_6": {
		"flora": Color("#d4c878"),
		"ambient": Color(0.46, 0.44, 0.48, 1.0), "fog": Color("#100c14"),
		"backdrop": Color(0.68, 0.62, 0.66, 1.0)
	}
}

var _fireflies: Array[Dictionary] = []
var _preset: Dictionary = PRESETS["baleen_violet"]
var _mat: CanvasItemMaterial

static func resolve_preset(act: int, preset_name: String) -> Dictionary:
	if not preset_name.is_empty() and PRESETS.has(preset_name):
		return PRESETS[preset_name]
	if act == 1:
		return PRESETS["mouth_sunlit"]
	var key := "act_%d" % clampi(act, 2, 6)
	return PRESETS.get(key, PRESETS["baleen_violet"])

func _cell(w: int, h: int, raw: PackedInt32Array, x: int, y: int) -> int:
	if x < 0 or x >= w or y < 0 or y >= h:
		return 1
	return raw[y * w + x]

func configure(w: int, h: int, raw: PackedInt32Array, offset: Vector2, act: int, preset_name: String, exclude_rects: Array[Rect2] = []) -> void:
	_preset = resolve_preset(act, preset_name)
	_fireflies.clear()
	if _mat == null:
		_mat = CanvasItemMaterial.new()
		_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = _mat

	# 回归《动物井》原汁原味：萤火漂浮在主厅开放空气中（避开未探索暗室，不泄露暗室轮廓）
	var candidates: Array[Vector2] = []
	for y in range(2, h - 2):
		for x in range(2, w - 2):
			if _cell(w, h, raw, x, y) != 0:
				continue
			if ((x * 43 + y * 79) % 13 != 0):
				continue
			var px := offset.x + float(x) * 16.0 + 4.0 + float((x * 19 + y * 7) % 9)
			var py := offset.y + float(y) * 16.0 + 4.0 + float((x * 11 + y * 23) % 9)
			var in_hidden := false
			for er in exclude_rects:
				if er.grow(8.0).has_point(Vector2(px, py)):
					in_hidden = true
					break
			if in_hidden:
				continue
			candidates.append(Vector2(px, py))
	var target_count := clampi((w * h) / 48, 8, 18)
	var step_idx := maxi(1, candidates.size() / maxi(1, target_count))
	for i in range(0, candidates.size(), step_idx):
		if _fireflies.size() >= target_count:
			break
		var pt := candidates[i]
		var too_near := false
		for f in _fireflies:
			if Vector2(f.home).distance_to(pt) < 34.0:
				too_near = true
				break
		if not too_near:
			_fireflies.append({
				"home": pt,
				"phase": fmod(pt.x * 0.17 + pt.y * 0.31, TAU),
				"warm": (i % 3 != 0)
			})
	queue_redraw()

func _process(_dt: float) -> void:
	queue_redraw()

func _draw() -> void:
	var t := Time.get_ticks_msec() * 0.001
	for f in _fireflies:
		var home: Vector2 = f.home
		var ph := float(f.phase)
		var pos := (home + Vector2(sin(t * 0.55 + ph) * 3.5, cos(t * 0.42 + ph * 1.3) * 2.5)).round()
		var pulse := 0.45 + 0.50 * (0.5 + 0.5 * sin(t * 1.45 + ph * 2.1))
		_draw_firefly_cross(pos, pulse, bool(f.warm))

func _draw_firefly_cross(p: Vector2, intensity: float, warm := true) -> void:
	var arm := Color(1.0, 0.90, 0.46, 0.65 * intensity) if warm else Color(0.42, 0.96, 0.92, 0.62 * intensity)
	var core := Color(1.0, 0.98, 0.82, 0.95 * intensity) if warm else Color(0.84, 1.0, 0.98, 0.92 * intensity)
	draw_rect(Rect2(p.x - 1.0, p.y, 3.0, 1.0), arm)
	draw_rect(Rect2(p.x, p.y - 1.0, 1.0, 3.0), arm)
	draw_rect(Rect2(p.x, p.y, 1.0, 1.0), core)

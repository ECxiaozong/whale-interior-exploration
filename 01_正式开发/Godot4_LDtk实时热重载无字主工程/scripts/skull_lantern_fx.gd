extends Node2D
## 幽蓝磷火水手颅灯（纯友善移动光源，无碰撞，专供暗室带路与深海诡谲氛围）。
## 通过 DecorProp(sprite="skull_lantern") 挂载，可选属性：patrol_axis("x"/"y"), patrol_px, patrol_speed。

var _origin := Vector2.ZERO
var _axis := Vector2.RIGHT
var _span := 48.0
var _speed := 0.85
var _phase := 0.0
var _clock := 0.0
var _halo: Sprite2D

func configure(origin: Vector2, axis_str: String, range_px: float, speed: float, glow_tex: Texture2D, add_mat: Material) -> void:
	_origin = origin
	_axis = Vector2.UP if axis_str.to_lower() == "y" else Vector2.RIGHT
	_span = maxf(0.0, absf(range_px) * 0.5)
	_speed = maxf(0.05, speed)
	_phase = fmod(origin.x * 0.04 + origin.y * 0.03, TAU)
	position = origin
	z_index = 2
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded
	if glow_tex != null:
		_halo = Sprite2D.new()
		_halo.texture = glow_tex
		_halo.scale = Vector2(0.55, 0.55)
		_halo.material = add_mat
		_halo.modulate = Color(0.28, 0.88, 1.0, 0.34)
		add_child(_halo)
	queue_redraw()

func step_lantern(dt: float) -> void:
	_clock += dt
	var bob := Vector2(0.0, sin(_clock * 2.4 + _phase) * 2.5)
	var drift := _axis * (sin(_clock * _speed + _phase) * _span)
	position = _origin + drift + bob
	if _halo != null:
		var pulse := 0.88 + 0.12 * sin(_clock * 4.2 + _phase)
		_halo.modulate.a = 0.32 * pulse
	queue_redraw()

func _draw() -> void:
	var flick := int(floor(_clock * 7.0 + _phase)) % 3
	var flame_dark := Color("#2cd4ff")
	var flame_mid := Color("#8af6ff")
	var flame_core := Color("#eefeff")
	var bone_dark := Color("#4c6c84")
	var bone_mid := Color("#8db8cc")
	var bone_lit := Color("#c8ebfa")
	var eye_glow := Color("#54f4ff")

	# 1. 颅顶摇曳的幽蓝磷火（纯 1px 整数像素火焰）
	var fx := -1.0 if flick == 1 else (1.0 if flick == 2 else 0.0)
	draw_rect(Rect2(-3, -10, 6, 4), flame_dark)
	draw_rect(Rect2(-2 + fx * 0.5, -13, 4, 5), flame_mid)
	draw_rect(Rect2(-1 + fx, -15, 2, 3), flame_mid)
	draw_rect(Rect2(-1, -11, 2, 4), flame_core)
	# 漂浮磷火微粒
	var spark_y := -16.0 - fmod(_clock * 9.0 + _phase, 6.0)
	draw_rect(Rect2(roundf(fx * 2.0), roundf(spark_y), 1, 1), flame_core)

	# 2. 像素水手颅骨轮廓（10x9px，自带幽蓝眼窝微光）
	draw_rect(Rect2(-4, -6, 8, 2), bone_lit)
	draw_rect(Rect2(-5, -4, 10, 4), bone_mid)
	draw_rect(Rect2(-4, 0, 8, 2), bone_dark)
	# 颌骨与齿缝
	draw_rect(Rect2(-3, 2, 6, 2), bone_mid)
	draw_rect(Rect2(-2, 3, 1, 1), Color("#101b28"))
	draw_rect(Rect2(0, 3, 1, 1), Color("#101b28"))
	draw_rect(Rect2(2, 3, 1, 1), Color("#101b28"))
	# 幽蓝发光双目与鼻腔
	draw_rect(Rect2(-3, -3, 2, 2), Color("#0b1824"))
	draw_rect(Rect2(1, -3, 2, 2), Color("#0b1824"))
	draw_rect(Rect2(-3, -3, 1, 1), eye_glow)
	draw_rect(Rect2(2, -3, 1, 1), eye_glow)
	draw_rect(Rect2(0, -1, 1, 1), Color("#0b1824"))

	# 3. 颅骨下方飘散的幽蓝魂尾（3 缕短像素磷丝）
	var tail := -1.0 if flick == 2 else 1.0
	draw_rect(Rect2(-2, 5, 1, 3), Color(0.24, 0.82, 0.98, 0.65))
	draw_rect(Rect2(0 + tail, 5, 1, 4), Color(0.50, 0.94, 1.0, 0.78))
	draw_rect(Rect2(2, 5, 1, 2), Color(0.24, 0.82, 0.98, 0.55))

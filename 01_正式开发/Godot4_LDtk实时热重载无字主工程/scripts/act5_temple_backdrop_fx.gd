extends Node2D
## 第五幕双界神庙像素背景：上界白石爱奥尼拱桥圣堂，下界暗红独眼触手神殿。

const BG_UPPER := preload("res://assets/environment/act5_temple/bg_upper_sanctuary.png")
const BG_LOWER := preload("res://assets/environment/act5_temple/bg_lower_cthulhu.png")
const BG_A5_23 := preload("res://assets/environment/act5_temple/bg_a5_23_dual_realm.png")
const TILE_W := 512
const TEX_H := 144
const A5_23_AXIS_Y := 288

var _size: Vector2i
var _axis: int
var _room_id := ""
var _realm := ""
var _time := 0.0

func setup(room_size: Vector2, mirror_y: float, room_id: String = "", realm: String = "") -> void:
	name = "Act5TempleBackdropFX"
	z_index = -12
	texture_filter = TEXTURE_FILTER_NEAREST
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unlit
	# 远景退到冷色暗部，镜面与机关的自发光不受影响。
	self_modulate = Color(0.78, 0.79, 0.86)
	_size = Vector2i(room_size)
	_realm = realm
	if _realm == "upper":
		_axis = _size.y
	elif _realm == "lower":
		_axis = 0
	else:
		_axis = clampi(ceili(mirror_y), 1, _size.y)
	_room_id = room_id
	queue_redraw()

func _process(delta: float) -> void:
	_time += delta
	queue_redraw()

func _draw() -> void:
	var lower_avail := maxi(0, _size.y - _axis)
	if _realm == "upper" or _realm == "lower":
		var src_y := 0 if _realm == "upper" else A5_23_AXIS_Y
		var bg_fill := Color("#241e2e") if _realm == "upper" else Color("#090306")
		draw_rect(Rect2(0, 0, _size.x, _size.y), bg_fill)
		var draw_h := mini(_size.y, A5_23_AXIS_Y)
		for x in range(0, _size.x, TILE_W):
			var seg_w := mini(TILE_W, _size.x - x)
			draw_texture_rect_region(
				BG_A5_23,
				Rect2(x, 0, seg_w, draw_h),
				Rect2(0, src_y, seg_w, draw_h)
			)
	elif _room_id == "A5_23":
		# A5_23 专属双屏（512x576）上下双界整图：上白圣堂 + 下红神殿，中线对齐镜轴 _axis
		var tex_size := BG_A5_23.get_size()
		var dst_y := _axis - A5_23_AXIS_Y
		if dst_y > 0:
			draw_rect(Rect2(0, 0, _size.x, dst_y), Color("#241e2e"))
		if dst_y + int(tex_size.y) < _size.y:
			draw_rect(Rect2(0, dst_y + int(tex_size.y), _size.x, _size.y - (dst_y + int(tex_size.y))), Color("#090306"))
		for x in range(0, _size.x, TILE_W):
			var seg_w := mini(TILE_W, _size.x - x)
			draw_texture_rect_region(
				BG_A5_23,
				Rect2(x, dst_y, seg_w, tex_size.y),
				Rect2(0, 0, seg_w, tex_size.y)
			)
	else:
		# 上界（[0, _axis)）：贴合镜轴 _axis 向上绘制白石拱桥圣堂
		var upper_span := mini(_axis, TEX_H)
		var upper_src_y := TEX_H - upper_span
		var upper_dst_y := _axis - upper_span
		if upper_dst_y > 0:
			draw_rect(Rect2(0, 0, _size.x, upper_dst_y), Color("#241e2e"))
		for x in range(0, _size.x, TILE_W):
			var seg_w := mini(TILE_W, _size.x - x)
			draw_texture_rect_region(
				BG_UPPER,
				Rect2(x, upper_dst_y, seg_w, upper_span),
				Rect2(0, upper_src_y, seg_w, upper_span)
			)

		# 下界（[_axis, _size.y)）：贴合镜轴 _axis 向下绘制暗红独眼触手神殿
		var lower_span := mini(lower_avail, TEX_H)
		if lower_span > 0:
			for x in range(0, _size.x, TILE_W):
				var seg_w := mini(TILE_W, _size.x - x)
				draw_texture_rect_region(
					BG_LOWER,
					Rect2(x, _axis, seg_w, lower_span),
					Rect2(0, 0, seg_w, lower_span)
				)
		if _axis + TEX_H < _size.y:
			draw_rect(Rect2(0, _axis + TEX_H, _size.x, _size.y - (_axis + TEX_H)), Color("#090306"))

	# 上界适度压暗分离前景大理石与背景；克制微呼吸氛围叠加
	draw_rect(Rect2(0, 0, _size.x, _axis), Color(0.045, 0.052, 0.125, 0.69))
	var gold_pulse := 0.007 + 0.004 * sin(_time * 1.1)
	draw_rect(Rect2(0, 0, _size.x, _axis), Color(0.86, 0.88, 1.0, gold_pulse))
	var crimson_pulse := 0.045 + 0.03 * sin(_time * 1.7 + 1.2)
	draw_rect(Rect2(0, _axis, _size.x, lower_avail), Color(0.28, 0.04, 0.12, crimson_pulse))

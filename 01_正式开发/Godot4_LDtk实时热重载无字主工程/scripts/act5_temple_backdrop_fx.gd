extends Node2D
## 第五幕双界神庙像素背景：上界暖象牙圣堂与樱花古树，下界克苏鲁血肉深渊与倒生彼岸血树。

const BG_UPPER := preload("res://assets/environment/act5_temple/bg_upper_sanctuary.png")
const BG_LOWER := preload("res://assets/environment/act5_temple/bg_lower_cthulhu.png")
const TILE_W := 512
const TEX_H := 144

var _size: Vector2i
var _axis: int
var _time := 0.0

func setup(room_size: Vector2, mirror_y: float) -> void:
	name = "Act5TempleBackdropFX"
	z_index = -12
	texture_filter = TEXTURE_FILTER_NEAREST
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unlit
	_size = Vector2i(room_size)
	_axis = clampi(ceili(mirror_y), 1, _size.y)
	queue_redraw()

func _process(delta: float) -> void:
	_time += delta
	queue_redraw()

func _draw() -> void:
	# 上界（[0, _axis)）：顶棚延伸暗暖圣堂石顶，贴合镜轴 _axis 向上绘制完整樱花古树圣堂
	var upper_span := mini(_axis, TEX_H)
	var upper_src_y := TEX_H - upper_span
	var upper_dst_y := _axis - upper_span
	if upper_dst_y > 0:
		draw_rect(Rect2(0, 0, _size.x, upper_dst_y), Color("#241e21"))
	for x in range(0, _size.x, TILE_W):
		var seg_w := mini(TILE_W, _size.x - x)
		draw_texture_rect_region(
			BG_UPPER,
			Rect2(x, upper_dst_y, seg_w, upper_span),
			Rect2(0, upper_src_y, seg_w, upper_span)
		)

	# 下界（[_axis, _size.y)）：贴合镜轴 _axis 向下绘制倒生血肉圣殿与彼岸树，更深处延展深渊暗红
	var lower_avail := maxi(0, _size.y - _axis)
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
	draw_rect(Rect2(0, 0, _size.x, _axis), Color(0.12, 0.09, 0.10, 0.30))
	var gold_pulse := 0.012 + 0.008 * sin(_time * 1.1)
	draw_rect(Rect2(0, 0, _size.x, _axis), Color(1.0, 0.90, 0.72, gold_pulse))
	var crimson_pulse := 0.045 + 0.03 * sin(_time * 1.7 + 1.2)
	draw_rect(Rect2(0, _axis, _size.x, lower_avail), Color(0.28, 0.04, 0.12, crimson_pulse))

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
	self_modulate = Color(0.44, 0.46, 0.56)
	_size = Vector2i(room_size)
	_realm = realm
	if _realm == "upper":
		_axis = _size.y
	elif _realm == "lower":
		_axis = 0
	else:
		_axis = clampi(ceili(mirror_y), 1, _size.y)
	_room_id = room_id
	if _axis > 0:
		_add_sanctuary()
	queue_redraw()

func _process(delta: float) -> void:
	_time += delta
	queue_redraw()

func _add_sanctuary() -> void:
	var tall := _realm == "upper" or _room_id == "A5_23"
	var arch := ColorRect.new()
	arch.name = "SanctuaryLight"
	arch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arch.size = Vector2(_size.x, _axis)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/act5_sanctuary.gdshader")
	mat.set_shader_parameter("plate", BG_A5_23 if tall else BG_UPPER)
	mat.set_shader_parameter("plate_height", float(A5_23_AXIS_Y if tall else TEX_H))
	mat.set_shader_parameter("axis", float(_axis))
	arch.material = mat
	add_child(arch)

func _draw() -> void:
	var lower_avail := maxi(0, _size.y - _axis)
	if lower_avail == 0:
		return
	var tall := _realm == "lower" or _room_id == "A5_23"
	var image := BG_A5_23 if tall else BG_LOWER
	var src_y := A5_23_AXIS_Y if tall else 0
	var span := mini(lower_avail, image.get_height() - src_y)
	for x in range(0, _size.x, TILE_W):
		var seg_w := mini(TILE_W, _size.x - x)
		draw_texture_rect_region(image, Rect2(x, _axis, seg_w, span), Rect2(0, src_y, seg_w, span))
	if span < lower_avail:
		draw_rect(Rect2(0, _axis + span, _size.x, lower_avail - span), Color("#090306"))
	var crimson_pulse := 0.045 + 0.03 * sin(_time * 1.7 + 1.2)
	draw_rect(Rect2(0, _axis, _size.x, lower_avail), Color(0.28, 0.04, 0.12, crimson_pulse))

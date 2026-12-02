extends Sprite2D
## Feed a native-resolution patch of the live room to a texelFetch shader.
## Layer 2 contains the output. The source viewport sees only layer 1.
@export var source_rect: Rect2i
@export var follow_camera := false
var source: SubViewport

func _ready() -> void:
	source = SubViewport.new()
	source.size = source_rect.size
	source.disable_3d = true
	source.world_2d = get_viewport().find_world_2d()
	source.canvas_cull_mask = 1
	source.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(source)
	source.canvas_transform = Transform2D(0.0, -Vector2(source_rect.position))
	texture = source.get_texture()
	set_process(follow_camera)

func _process(_dt: float) -> void:
	if not is_instance_valid(source) or not source.is_inside_tree():
		return
	var origin := get_viewport().canvas_transform.affine_inverse().origin.round()
	position = origin
	source.canvas_transform = Transform2D(0.0, -origin)

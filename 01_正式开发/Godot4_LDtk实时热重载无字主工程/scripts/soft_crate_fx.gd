extends Node2D
## 保留骨箱箱面。柔肉两侧有吸盘纹，黏液外壳只有连续的湿亮边。
var bounds: Rect2
var slick: bool

func bind_box(box: CharacterBody2D, size: Vector2, surface: String) -> void:
	bounds = Rect2(-size * 0.5, size)
	slick = surface == "soft_smooth"
	var art := box.get_node("Art") as Sprite2D
	art.self_modulate = Color("#91dce8") if slick else Color("#ffc0d3")
	box.add_child(self)

func _draw() -> void:
	var rim := Color("#497689") if slick else Color("#8b526f")
	var pearl := Color("#83ced7") if slick else Color("#ffc7ac")
	var corner := bounds.position
	draw_rect(Rect2(corner + Vector2(2,0), Vector2(bounds.size.x-4,1)), pearl)
	for side in [-1,1]:
		var x := int(bounds.size.x * 0.5 - 2) * int(side)
		draw_rect(Rect2(x-1,corner.y+2,2,bounds.size.y-4),rim)
		if slick:
			for y in range(int(corner.y)+4,int(bounds.end.y)-5,14):
				draw_rect(Rect2(x,y,1,5),pearl)
		else:
			for y in [-5,0,5]:
				draw_rect(Rect2(x-2,y-1,4,3),pearl)
				draw_rect(Rect2(x-1,y,2,1),rim)

static func slide(box: CharacterBody2D, dx: float, hero: RID) -> void:
	# 受压的软箱上下同时贴合，普通碰撞恢复会卡在地面。只在水平扫掠时
	# 留上下各 0.04 px 间隙，左右仍保留完整箱宽，重力照常使用原碰撞体。
	var hull := RectangleShape2D.new()
	hull.size = (box.shape_owner_get_shape(box.get_shape_owners()[0], 0) as RectangleShape2D).size - Vector2(0, 0.08)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = hull
	query.transform = box.global_transform
	query.exclude = [box.get_rid(), hero]
	query.collision_mask = box.collision_mask
	query.motion = Vector2(dx, 0)
	var space := box.get_world_2d().direct_space_state
	var travel := query.motion * space.cast_motion(query)[0]
	query.transform = query.transform.translated(travel)
	query.motion = Vector2.ZERO
	if space.intersect_shape(query, 1).is_empty():
		box.global_position += travel

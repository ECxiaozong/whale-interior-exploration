extends "res://scripts/whale_ghost.gd"
## 有回落闸时约束鲸魂头部，沿用原追逐和受击逻辑。

var gates: Array[StaticBody2D] = []
var head_bounds: Rect2

func _ready() -> void:
	super._ready()
	# 合并张口、闭口各帧的头部边界，动画换帧时也不会探过门缝。
	var half := head.sprite_frames.get_frame_texture(head.animation, 0).get_size() * 0.5
	for animation in frames.values():
		for frame in animation.frames:
			var r: Array = frame.hurtbox_rect
			var box := Rect2(half.x - r[0] - r[2], r[1] - half.y, r[2], r[3])
			head_bounds = head_bounds.merge(box) if head_bounds.has_area() else box

func _chase(feet: Vector2, dt: float) -> void:
	var previous_x := global_position.x
	super._chase(feet, dt)
	for gate in gates:
		if gate.collision_layer == 0:
			continue
		var size: Vector2 = gate.get_meta("size")
		var barrier := Rect2(gate.global_position - size * 0.5, size)
		var head_box := global_transform * head_bounds
		if not barrier.intersects(head_box):
			continue
		if previous_x <= barrier.position.x:
			global_position.x -= head_box.end.x - barrier.position.x
		elif previous_x >= barrier.end.x:
			global_position.x += barrier.end.x - head_box.position.x

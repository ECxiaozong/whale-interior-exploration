extends Area2D
## Keep the animated tiles, damage volume and floating platforms on one waterline.
var full_size: Vector2
var full_center: Vector2
var rise := 0.0
var released := false
var floats: Array[Node2D] = []
var salt: CharacterBody2D
@onready var room := get_parent().get_parent()

func _ready() -> void:
	$Shape.shape = $Shape.shape.duplicate()
	full_size = $Shape.shape.size
	full_center = position
	salt = room.get_node_or_null("Mechanisms/Salt")
	for prop in room.get_node("Mechanisms").get_children():
		if prop.name.begins_with("Raft"):
			floats.append(prop)
	restore()

func restore() -> void:
	released = false
	rise = 0
	if salt:
		salt.show()
		salt.collision_layer = 1
	_apply_level()

func _physics_process(dt: float) -> void:
	if salt and not released:
		var bounds := Rect2(position - $Shape.shape.size/2, $Shape.shape.size)
		if bounds.has_point(salt.position + Vector2.DOWN*9):
			room.get_node("Player").sound("salt_dissolve")
			salt.hide()
			salt.collision_layer = 0
			released = true
	if released and rise < 1.0:
		rise = move_toward(rise, 1.0, dt)
		_apply_level()

func _apply_level() -> void:
	var depth := lerpf(full_size.y-32, full_size.y, rise)
	var bottom := full_center.y + full_size.y/2
	position.y = bottom - depth/2
	$Shape.shape.size = Vector2(full_size.x, depth)
	set_meta("surface_y", -depth/2)
	var tiles: TileMapLayer = room.get_node("Liquid")
	tiles.scale.y = depth/full_size.y
	tiles.position.y = bottom*(1.0-tiles.scale.y)
	for raft in floats:
		raft.position.y = bottom-depth+2

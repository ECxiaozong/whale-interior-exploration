extends Area2D
## The crate and player are separate physics bodies. Either can depress this review pad.
@export var caption := ""
var contacts := {}

func _ready() -> void:
	body_entered.connect(_touch.bind(true))
	body_exited.connect(_touch.bind(false))

func _touch(body: Node2D, entered: bool) -> void:
	if not (body.is_in_group("player") or body.is_in_group("bone_box")):
		return
	if entered:
		if contacts.is_empty():
			get_node("/root/AudioManager").effect("plate_press")
		contacts[body.get_instance_id()] = true
	else:
		contacts.erase(body.get_instance_id())
	queue_redraw()

func _draw() -> void:
	var ink := Color("#9ce7c0") if not contacts.is_empty() else Color("#ddb283")
	draw_rect(Rect2(-7,-1,14,2), ink)
	draw_string(ThemeDB.fallback_font,Vector2(-4,-4),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,9,ink)

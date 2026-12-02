extends Node2D
## Assign the player in the inspector or at runtime. Both nodes share a viewport.
@export var target: Node2D
@onready var pupil: Sprite2D = $Pupil

func _process(_delta: float) -> void:
    if not is_instance_valid(target):
        pupil.position = Vector2.ZERO
        return
    var on_screen := target.get_global_transform_with_canvas().origin
    var toward := get_global_transform_with_canvas().affine_inverse() * on_screen
    pupil.position = (toward.limit_length(64.0) / 64.0 * Vector2(8.0, 2.0)).round()

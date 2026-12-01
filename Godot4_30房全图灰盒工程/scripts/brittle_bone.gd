extends StaticBody2D

var remaining := 0.0
var broken := false

func step_on() -> void:
	if remaining > 0 or broken:
		return
	$Art.set_frame_index(1)
	remaining = 0.4

func _physics_process(dt: float) -> void:
	if remaining <= 0:
		return
	remaining -= dt
	if remaining > 0:
		return
	if broken:
		restore()
	else:
		broken = true
		collision_layer = 0
		$Art.set_frame_index(2)
		remaining = 2.0

func restore() -> void:
	broken = false
	remaining = 0.0
	collision_layer = 1
	$Art.set_frame_index(0)

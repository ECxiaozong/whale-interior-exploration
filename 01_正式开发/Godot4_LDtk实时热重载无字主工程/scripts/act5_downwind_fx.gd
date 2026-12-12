extends Area2D
## 向下风（第五幕专用）。矩形范围由 Tiled 对象大小决定。
const Trails := preload("res://scripts/wind_trails.gd")

func configure(size: Vector2) -> void:
	monitoring = false
	collision_mask = 0
	add_to_group("wind")
	set_meta("wind_velocity", Vector2.DOWN * 8.0)
	z_index = -1
	Trails.attach(self, Vector2.ZERO, size, get_meta("wind_velocity"))

extends Area2D
## 向下风（第五幕专用）。矩形范围由 Tiled 对象大小决定。
const FX := preload("res://scripts/pixel_fx.gd")

func configure(size: Vector2) -> void:
	monitoring = false
	collision_mask = 0
	add_to_group("wind")
	set_meta("wind_velocity", Vector2.DOWN * 8.0)
	z_index = -1
	var cols := ceili(size.x / 16.0)
	var rows := ceili(size.y / 16.0)
	for col in cols:
		for row in rows:
			var uv := Vector2((col + 0.5) / cols, (row + 0.5) / rows)
			var streak := FX.play(self, &"wind_streak", (uv - Vector2(0.5, 0.5)) * size)
			streak.rotation = PI / 2
			streak.scale = Vector2(0.5, 0.5)
			streak.modulate.a = 0.55

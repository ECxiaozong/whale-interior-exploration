extends Node2D

func _draw() -> void:
	var size: Vector2i = get_parent().room_size
	for col in range(size.x+1):
		var bold := col % 4 == 0
		var ink := Color(0.8, 0.96, 1, 0.4 if bold else 0.14)
		draw_line(Vector2(col*16,0), Vector2(col*16,size.y*16), ink)
		if bold:
			for y in range(3, size.y, 8):
				draw_string(preload("res://assets/fonts/LXGWWenKaiLite-Medium.ttf"), Vector2(col*16+2,y*16-2), str(col),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#d4f5ff"))
	for row in range(size.y+1):
		draw_line(Vector2(0,row*16), Vector2(size.x*16,row*16), Color(0.8,0.96,1,0.22))
		if row % 4 == 0:
			draw_string(preload("res://assets/fonts/LXGWWenKaiLite-Medium.ttf"),Vector2(3,row*16-1),str(row),
				HORIZONTAL_ALIGNMENT_LEFT,-1,8,Color("#d4f5ff"))

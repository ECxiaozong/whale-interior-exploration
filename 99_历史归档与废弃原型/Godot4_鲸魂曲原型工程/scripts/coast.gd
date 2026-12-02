extends Sprite2D

func _ready() -> void:
	name = "Coast"
	centered = false
	var canvas := SubViewport.new()
	canvas.size = Vector2i(320, 180)
	canvas.world_2d = World2D.new()
	canvas.disable_3d = true
	canvas.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(canvas)
	canvas.add_child(Shore.new())
	texture = canvas.get_texture()
	var mat: ShaderMaterial = get_node("/root/AccessibilityManager").bind_effect(self,
		preload("res://assets/shaders/08_coast_sunrise_bloom_palette.gdshader"), {"dawn":0.80})
	mat.set_shader_parameter("sun_x", 238.0 / 320.0)

class Shore extends Node2D:
	const HIPPO := preload("res://assets/sprites/hippo_base_sheet.tres")
	var tide := 0.0

	func _process(dt: float) -> void:
		tide += dt
		queue_redraw()

	func _draw() -> void:
		var sky := [Color("#686695"),Color("#987ba3"),Color("#cc939d"),Color("#efac93"),Color("#ffd5a0")]
		for y in 80:
			var blend: float = y / 20.0
			draw_rect(Rect2(0,y,320,1), sky[mini(int(blend),3)].lerp(sky[mini(int(blend)+1,4)], fmod(blend,1.0)))
		for y in range(-18,19):
			var radius := floorf(sqrt(maxf(0, 324 - y*y)))
			draw_rect(Rect2(238-radius,58+y,2*radius+1,1),Color("#fff2ba"))
		for i in 4:
			var x: int = 17 + i * 71
			draw_rect(Rect2(x,18 + i % 3 * 11,34,2),Color("#efb5a8"))
			draw_rect(Rect2(x+7,17 + i % 3 * 11,15,1),Color("#efb5a8"))
		draw_rect(Rect2(0,76,320,104),Color("#809ba2"))
		for i in 24:
			var y: int = 78 + i*2
			var dx := roundf(sin(i*1.7+tide)*6.0)
			draw_rect(Rect2(235-i+dx,y,5+i,1),Color("#efcc9e"))
		for y in range(84,180):
			var shore := clampf((y-84)*5.0 + sin(y*0.17+tide)*3.0, 0,320)
			draw_rect(Rect2(0,y,shore,1),Color("#e9b88b"))
			draw_rect(Rect2(shore,y,4,1),Color("#fff0ce"))
		draw_texture_rect(HIPPO.get_frame_texture(&"idle", int(tide*4)%4), Rect2(33,73,28,28), false)
		for i in 3:
			var x: int = 164 + i*13
			var y: int = 28 + i%2*6
			draw_line(Vector2(x-3,y-1), Vector2(x,y+1),Color("#645979"))
			draw_line(Vector2(x,y+1), Vector2(x+3,y-1),Color("#645979"))

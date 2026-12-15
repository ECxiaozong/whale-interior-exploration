extends RefCounted
## 只共享像素画法。踩踏水晶和实体拉杆保留各自的输入判定。
static func draw_dock(canvas: CanvasItem, tint: Color, progress: float, horizontal: bool, pulse_time: float) -> void:
	var arm := Vector2(0,2)
	var tip := Vector2(lerpf(-5,5,progress),-5).round()
	if pulse_time >= 0:
		# 暗水下保留粉色握把和基座的像素光边，不盖住虚实图标和交互键。
		var pulse := (sin(pulse_time * 0.63) + 1.0) * 0.5
		var glint := tint.lightened(0.35 + pulse * 0.42)
		for i in 4:
			var span := Vector2(6+i*2, 8-i)
			canvas.draw_rect(Rect2(tip-span,span*2+Vector2.ONE),Color(tint,0.045 + 0.035*pulse))
		canvas.draw_rect(Rect2(-8,0,16,1),tint)
		for side in [-1,1]:
			canvas.draw_rect(Rect2(8 if side > 0 else -9,1,1,7),glint)
			canvas.draw_rect(Rect2(8 if side > 0 else -9,6,1,2),tint)
		var twinkle := tip + Vector2(-5 if tip.x < 0 else 5,-2)
		canvas.draw_rect(Rect2(twinkle-Vector2(1,0),Vector2(3,1)),glint)
		canvas.draw_rect(Rect2(twinkle-Vector2(0,1),Vector2(1,3)),glint)
		canvas.draw_rect(Rect2(twinkle,Vector2.ONE),Color.WHITE)
	canvas.draw_rect(Rect2(-8,1,16,7),Color("#102039"))
	for j in 10:
		var p := arm.lerp(tip,j/9.0).round()
		canvas.draw_rect(Rect2(p-Vector2.ONE,Vector2(3,3)),Color("#36526b"))
		canvas.draw_rect(Rect2(p,Vector2.ONE),tint.lightened(.32))
	canvas.draw_rect(Rect2(tip-Vector2(2,2),Vector2(5,4)),tint)
	canvas.draw_rect(Rect2(tip-Vector2(1,2),Vector2(3,1)),Color.WHITE)
	for i in 2:
		var cell := Rect2(-6 + i*7,3,5,3) if horizontal else Rect2(-4,2+i*3,8,2)
		if progress == float(i):
			canvas.draw_rect(cell,tint)
		else:
			for x in range(0,int(cell.size.x),2):
				for y in [0,cell.size.y-1]:
					canvas.draw_rect(Rect2(cell.position+Vector2(x,y),Vector2.ONE),tint.lightened(.3))

static func draw_fan(canvas: CanvasItem, mode: String, flash: float) -> void:
	var gold := Color("#ffd158")
	var top := Color("#a7c5dd") if mode == "OFF" else gold
	var ink := Color("#101b31")
	var steel := Color("#52718c")
	var hub := Vector2(-3,2)
	canvas.draw_rect(Rect2(-8,-3,11,10),ink)
	canvas.draw_rect(Rect2(-7,-2,9,8),Color("#24374c"))
	canvas.draw_rect(Rect2(-8,6,11,2),steel)
	canvas.draw_rect(Rect2(-6,-4,7,2),top)
	for s in [-1,1]:
		for x in 3:
			canvas.draw_rect(Rect2(-3+s*(4+x),-3-x,1,2),top)
		canvas.draw_rect(Rect2(-3+s*4,6,1,1),Color.WHITE)
		for t in [-1,1]:
			canvas.draw_rect(Rect2(hub + Vector2(s*2,t*2)-Vector2.ONE,Vector2(3,2)),top)
			canvas.draw_rect(Rect2(hub + Vector2(s,t),Vector2.ONE),top)
	canvas.draw_rect(Rect2(hub,Vector2.ONE),Color.WHITE)
	if mode == "TOGGLE":
		for s in [-1,1]:
			canvas.draw_rect(Rect2(4,s*3,6,1),gold)
			for i in 3:
				canvas.draw_rect(Rect2(6-s*(3-i),s*(3-i),1,1),gold)
	else:
		for i in 3:
			canvas.draw_rect(Rect2(4,i*2-2,5-i%2,1),Color("#78faff"))
			canvas.draw_rect(Rect2(9-i%2,i*2-3,1,1),Color("#78faff"))
		if mode == "OFF":
			for i in 7:
				canvas.draw_rect(Rect2(4+i,-i+3,1,2),Color("#ff4956"))
	if flash > 0:
		for x in [-6,-3,0]:
			canvas.draw_rect(Rect2(x,-8,1,2),Color.WHITE)

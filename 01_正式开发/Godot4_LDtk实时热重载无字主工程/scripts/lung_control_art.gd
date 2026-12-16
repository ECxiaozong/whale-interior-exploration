extends RefCounted
## 只共享像素画法。踩踏水晶和实体拉杆保留各自的输入判定。
const Art := preload("res://scripts/mechanism_art.gd")

# 鲸骨握柄和嵌铜转轴。风阵五杆、双缸横移与竖移杆共用同一组材质。
static func draw_handle(canvas: CanvasItem, origin: Vector2, tip: Vector2, tint: Color) -> void:
	var p := origin.round()
	var light := tint.lightened(0.55)
	var shadow := tint.darkened(0.48)
	canvas.draw_rect(Rect2(p+Vector2(-7,1),Vector2(14,6)),Art.INK)
	canvas.draw_rect(Rect2(p+Vector2(-8,4),Vector2(16,4)),Art.INK)
	canvas.draw_rect(Rect2(p+Vector2(-7,5),Vector2(14,2)),Art.BRONZE)
	canvas.draw_rect(Rect2(p+Vector2(-6,2),Vector2(12,4)),Art.SHADE)
	canvas.draw_rect(Rect2(p+Vector2(-5,2),Vector2(10,1)),Art.EDGE)
	for x in [-7,5]:
		canvas.draw_rect(Rect2(p+Vector2(x,4),Vector2(2,3)),Art.BRONZE)
		canvas.draw_rect(Rect2(p+Vector2(x,4),Vector2(2,1)),Art.GLINT)
	for i in 9:
		var q := p + Vector2(0,2).lerp(tip,float(i)/8.0).round()
		canvas.draw_rect(Rect2(q-Vector2(2,0),Vector2(5,1)),Art.INK)
		canvas.draw_rect(Rect2(q-Vector2(1,0),Vector2(3,1)),shadow)
		canvas.draw_rect(Rect2(q-Vector2(1,0),Vector2(2,1)),tint)
		canvas.draw_rect(Rect2(q-Vector2(1,0),Vector2.ONE),light)
	var knob := p+tip
	canvas.draw_rect(Rect2(knob-Vector2(4,2),Vector2(9,5)),Art.INK)
	canvas.draw_rect(Rect2(knob-Vector2(3,3),Vector2(7,6)),Art.INK)
	canvas.draw_rect(Rect2(knob-Vector2(3,1),Vector2(7,3)),shadow)
	canvas.draw_rect(Rect2(knob-Vector2(2,2),Vector2(5,3)),tint)
	canvas.draw_rect(Rect2(knob-Vector2(2,2),Vector2(4,1)),light)
	canvas.draw_rect(Rect2(knob-Vector2(2,1),Vector2.ONE),Color.WHITE)
	for dx in [-3,3]:
		canvas.draw_rect(Rect2(knob+Vector2(dx,-1),Vector2(1,2)),Art.EDGE)

static func draw_dock(canvas: CanvasItem, tint: Color, progress: float, horizontal: bool, pulse_time: float) -> void:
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
	draw_handle(canvas, Vector2.ZERO, tip, tint)
	canvas.draw_rect(Rect2(-5,2,10,5),Art.INK)
	for i in 2:
		var cell := Rect2(-5 + i*6,3,4,3) if horizontal else Rect2(-4,2+i*3,8,2)
		if progress == float(i):
			canvas.draw_rect(cell,tint)
			canvas.draw_rect(Rect2(cell.position,Vector2(cell.size.x,1)),tint.lightened(.5))
		else:
			for x in range(0,int(cell.size.x),2):
				for y in [0,cell.size.y-1]:
					canvas.draw_rect(Rect2(cell.position+Vector2(x,y),Vector2.ONE),tint.lightened(.3))

static func draw_fan(canvas: CanvasItem, mode: String, flash: float) -> void:
	var gold := Color("#ffd158")
	var top := Color("#a7c5dd") if mode == "OFF" else gold
	# 铜箍和旋叶刻在开关面盘，右侧保留送风纹与停机斜杠。
	var hub := Vector2(-3,0)
	canvas.draw_rect(Rect2(-9,5,13,3), Art.INK)
	canvas.draw_rect(Rect2(-8,6,11,1),Art.BRONZE)
	for y in range(-6,7):
		var r := roundi(sqrt(42-y*y))
		canvas.draw_rect(Rect2(-3-r,y,r*2+1,1),Art.INK)
		canvas.draw_rect(Rect2(-2-r,y,r*2-1,1),top if y < 0 else Art.BRONZE)
		if r >= 3:
			canvas.draw_rect(Rect2(-1-r,y,r*2-3,1),Art.WELL)
	for i in 4:
		var v := Vector2.RIGHT.rotated(i*PI/2.0).round()
		var w := v.orthogonal()
		for j in range(1,5):
			var q := hub + v*j + w*(1 if j>=3 else 0)
			canvas.draw_rect(Rect2(q,Vector2.ONE),top)
			canvas.draw_rect(Rect2(q+w,Vector2.ONE),top.darkened(.4))
		canvas.draw_rect(Rect2(hub+v*3,Vector2.ONE),top.lightened(.7))
		canvas.draw_rect(Rect2(hub+v*5,Vector2.ONE),Art.GLINT)
	canvas.draw_rect(Rect2(hub-Vector2.ONE,Vector2(3,3)),Art.INK)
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

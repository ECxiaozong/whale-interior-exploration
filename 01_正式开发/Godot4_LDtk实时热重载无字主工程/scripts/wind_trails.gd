extends Node2D
## 一束种絮对应一个实际风区。亮穗朝下游，细丝拖在后面，离开风区前消散。
var extent: Vector2
var velocity: Vector2
var clock := 0.0

static func attach(parent: Node2D, center: Vector2, size: Vector2, flow: Vector2) -> void:
	var trails = new()
	trails.extent = size
	trails.velocity = flow
	trails.position = center
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	trails.material = ink
	parent.add_child(trails)

func _process(delta: float) -> void:
	clock += delta
	queue_redraw()

func _draw() -> void:
	paint(self, extent, velocity, clock)

static func paint(canvas: Node2D, size: Vector2, flow: Vector2, t: float, spray := false) -> void:
	if flow.is_zero_approx():
		return
	var along := flow.normalized()
	var across := Vector2(-along.y, along.x)
	var length := size.dot(along.abs())
	var width := size.dot(across.abs())
	var lanes := maxi(1, roundi(width / 15.0))
	var groups := maxi(1, ceili(length / 49.0))
	var tint := Color("8aeff5") if spray else Color("97dbe9")
	var speed := clampf(flow.length() * 6.2, 24.0, 98.0)
	var bounds := Rect2(-size * 0.5, size)
	for lane in lanes:
		var offset := ((lane + 0.5) / lanes - 0.5) * width
		for n in groups:
			var seed := lane * 2.4 + n * 1.71
			var phase := fposmod(t * speed * (1.0 + 0.1 * sin(seed)) + (n + fmod(lane * 0.618 + 0.42, 1.0)) * length / groups, length)
			var fade := smoothstep(0.0, 5.0, minf(phase, length - phase))
			var head := along * (phase - length * 0.5) + across * (offset + 2.0 * sin(seed + t * 2.1))
			var tuft := (lane + n) % 3 == 0 or groups == 1
			var tail := (12 if tuft else 6) if length > 20 else 5
			for j in mini(tail, int(phase)+1):
				var bend := sin(seed + t*2.6) * j * j * 0.014
				var p := (head - along * j + across * bend).round()
				if not bounds.has_point(p):
					continue
				var strength := 0.64 if tuft else 0.34
				canvas.draw_rect(Rect2(p, Vector2.ONE), Color(tint, fade * strength * (1.0 - float(j) / tail)))
			if tuft and phase > 6:
				# 飘絮的冠毛迎风张开，籽粒留在尾端。避免画成界面方向箭头。
				for k in range(-3,4):
					var p := (head + across*k - along*maxi(0,absi(k)-1)).round()
					if bounds.has_point(p):
						canvas.draw_rect(Rect2(p,Vector2.ONE), Color(Color("ecfff8"), fade * (0.95 - absf(k)*0.15)))
					if absi(k) == 1:
						canvas.draw_rect(Rect2((head + across*k - along).round(),Vector2.ONE),Color(tint,fade * 0.75))
				canvas.draw_rect(Rect2((head - along*5).round(), Vector2.ONE), Color(Color("ffdf9c"),fade))

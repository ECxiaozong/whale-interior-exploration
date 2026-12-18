extends RefCounted
## 一枚机关只发一个音。压板按真实接触回弹，侧灯保留门的延时状态。
const Keys := preload("res://scripts/act4_instruments.gd")
const DARK := Color("#30223a")
const GOLD := Color("#efab54")
const IVORY := Color("#ffefcc")
const LIVE := Color("#68eed7")
static func mount(room: Node) -> void:
	for kind in ["Plate","ToggleSwitch"]:
		var nodes: Array = room.by_kind.get(kind,[]).duplicate()
		nodes.sort_custom(func(a,b): return a.position.x<b.position.x)
		for i in nodes.size():
			var source = nodes[i]
			var key := Keybed.new()
			key.name = "Keybed"
			key.arteries = room.get_node_or_null("Act4ArteryFX")
			key.floor_key = kind=="Plate"
			key.target = not key.floor_key and source.shot_only
			source.add_child(key)
			if key.floor_key:
				key.position = source.get_node("Art").position
				source.get_node("Art").hide()
			else:
				source.toggled.connect(key._strike)
			key.hammer.stream = Keys.note("call" if key.floor_key or key.target else "echo", i%2)

class Keybed extends Node2D:
	var floor_key := false
	var target := false
	var lit := false
	var pressed := false
	var depth := 0.0
	var ring := 0.0
	var arteries: Node2D
	var hammer := AudioStreamPlayer.new()

	func _ready() -> void:
		z_index = 3
		var ink := CanvasItemMaterial.new()
		ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = ink
		hammer.bus = &"HeartChamber"
		hammer.volume_db = -6 if floor_key else -8
		add_child(hammer)

	func contact(down: bool, audible: bool) -> void:
		if down and not pressed and audible:
			_strike()
		pressed = down

	func _strike(_channel := "", _at := Vector2.ZERO) -> void:
		ring = 1
		hammer.play()
		if is_instance_valid(arteries):
			arteries.trigger_resonance(global_position, global_position, false)
		queue_redraw()

	func _physics_process(dt: float) -> void:
		var prev := depth
		depth = move_toward(depth,3.0 if pressed else 0.0,dt*(85 if pressed else 38))
		if prev!=depth or ring>0 or (floor_key and bool(get_parent().get_meta("down",false))!=lit):
			lit = bool(get_parent().get_meta("down",false))
			ring = maxf(0,ring-dt*3.5)
			queue_redraw()

	func _draw() -> void:
		if floor_key:
			var y := -5+roundi(depth)
			var lamp := LIVE if lit else GOLD
			draw_rect(Rect2(-8,0,16,4),DARK)
			draw_rect(Rect2(-7,y,14,2-y),Color("#bd8072"))
			draw_rect(Rect2(-7,y,14,3),IVORY.lerp(Color.WHITE,ring))
			draw_rect(Rect2(-6,y+3,12,1),Color("#ffd795"))
			for x in [-7,4]:
				draw_rect(Rect2(x,y,3,2),DARK)
				draw_rect(Rect2(x,2,3,1),lamp)
			draw_rect(Rect2(-3,2,6,1),lamp.darkened(0.4))
		if target:
			for x in [-12,12]:
				draw_rect(Rect2(x,-7,1,14),GOLD.darkened(0.35))
				for y in [-8,7]:
					draw_rect(Rect2(x-1,y,3,2),GOLD)
				var mallet: int = x+signi(x)*roundi(3*(1-ring))
				draw_rect(Rect2(mallet-1,-2,3,5),IVORY)
		if ring>0:
			for i in [-1,1]:
				var d := roundi(7*(1-ring))
				draw_rect(Rect2(i*(5+d),-7-d,1,3),Color(LIVE,ring))

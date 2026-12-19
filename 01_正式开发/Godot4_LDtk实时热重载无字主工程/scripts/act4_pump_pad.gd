extends "res://scripts/act4_beat_device.gd"
## 吸附与贴面都能发力。只在按下沿判定，长按不会自动等拍。
var previous := 0.0
var last_launch := -1.0

func _ready() -> void:
	super()
	previous = delta_sec()
	hero.jump_pressed.connect(_jump)

func touching() -> bool:
	return not room.exiting and Rect2(global_position - size * 0.5, size).grow(7.0).intersects(hero.body_rect())

func _jump() -> void:
	if touching():
		strike()

func strike() -> void:
	var delta := delta_sec()
	if not hero.octopus_unlocked or absf(delta) > 0.165:
		miss()
		return
	if room.elapsed - last_launch < 0.22:
		return
	last_launch = room.elapsed
	hero.launch_impulse(Vector2(fields.launch_dx, fields.launch_dy), fields.launch_tiles, 0.46)
	accent("trio", 2, delta)

func _physics_process(dt: float) -> void:
	super(dt)
	var delta := delta_sec()
	if previous < 0.0 and delta >= 0.0 and not room.exiting and not music._listening and room.elapsed - last_launch > 0.18:
		var distance := global_position.distance_to(hero.body_rect().get_center())
		if distance < 240.0:
			var gain := 1.0 - smoothstep(24.0, 240.0, distance)
			if gain > 0.0:
				play_note(Instruments.percussion(Instruments.Drum.KICK), -10.0 + linear_to_db(gain))
	previous = delta

# 沿瓣膜长轴镜像两枚骨扣，金边包住红髓，尖端朝向鼓心。
func _clasp(vertical: bool, length: int, side: int, pulse: float) -> void:
	var bone := Color("#cf9969").lerp(PEAK, pulse)
	var gold := Color("#a96135").lerp(Color("#ffc16b"), pulse)
	var center := length - 3
	for i in 6:
		var span := 7 - i
		var y := side * (center + 1 - i)
		var rim := Color("#44182c") if i == 0 else gold
		draw_rect(Rect2(-span,y,2*span+1,1) if vertical else Rect2(y,-span,1,2*span+1), rim)
		if i > 0:
			for wing: int in [-1, 1]:
				var x := wing * (span - 1)
				draw_rect(Rect2(x,y,1,1) if vertical else Rect2(y,x,1,1), bone)
	var jewel := Vector2i(0, side*center) if vertical else Vector2i(side*center, 0)
	draw_rect(Rect2(jewel - Vector2i(2,2), Vector2i(5,5)), Color("#66203a"))
	draw_rect(Rect2(jewel - Vector2i.ONE, Vector2i(3,3)), Color("#c53344").lerp(GOLD,pulse))
	draw_rect(Rect2(jewel - Vector2i.ONE, Vector2i.ONE), bone)

func _draw() -> void:
	var delta := delta_sec()
	var swell := (1.0 - smoothstep(0.0,0.16,delta)) if delta >= 0.0 else 0.0
	var charge := smoothstep(-0.24,0.0,delta) if delta < 0.0 else 0.0
	var pulse := maxf(charge, swell)
	var tint := Color("#6e1d3f").lerp(Color("#df6946"), pulse)
	var half := (size * 0.5).round()
	var vertical := size.y >= size.x
	var length := int(half.y if vertical else half.x)
	var radius := int(half.x if vertical else half.y) + roundi(3*swell - 2*charge)
	# 预拍收拢，正拍金环贴住鼓面，余震向外散开。
	if pulse > 0.0:
		var r := int(minf(half.x, half.y)) + 4 + roundi(9 * (1.0 - pulse))
		Instruments.ring(self, Vector2.ZERO, r + 4, 2, Color("#e83752", 0.56*pulse))
		Instruments.ring(self, Vector2.ZERO, r, 1, Color("#ffbf69", 0.96*pulse))
	for row in range(-length, length):
		var bend := roundi(radius * 0.58 * pow(absf(float(row)/length), 3))
		var w := maxi(2, radius - bend)
		var flesh := tint.lerp(Color("#341432"), 0.32 if posmod(row,5) == 0 else 0.06)
		draw_rect(Rect2(-w,row,w*2,1) if vertical else Rect2(row,-w,1,w*2), flesh)
		var vein := roundi(sin(row * 0.45) * 2)
		var core := PEAK if swell > 0.4 else Color("#ed655b").lerp(Color("#ff9954"),charge)
		var rib := vein + (3 if posmod(row,8) < 4 else -3)
		if absi(rib) < w-1:
			draw_rect(Rect2(Vector2(rib,row) if vertical else Vector2(row,rib),Vector2.ONE),Color("#bc4355"))
		draw_rect(Rect2(vein-1,row,3,1) if vertical else Rect2(row,vein-1,1,3), core)
		for edge in [-w,w-1]:
			draw_rect(Rect2(Vector2(edge,row) if vertical else Vector2(row,edge),Vector2.ONE),tint.lightened(0.27))
	for side: int in [-1, 1]:
		_clasp(vertical, length, side, pulse)
	var dir := Vector2(fields.launch_dx,fields.launch_dy).normalized()
	for outline in [true,false]:
		for i in 4:
			for side in [-1,1]:
				var p: Vector2 = (dir*(5-i) + dir.orthogonal()*side*i).round()
				if outline:
					draw_rect(Rect2(p-Vector2.ONE,Vector2(4,4)),Color("#6e1d3f"))
				else:
					draw_rect(Rect2(p,Vector2(2,2)),PEAK)
	sparks()

extends Node2D
## 《白雪终演》：碑刻与琴弦共用同一组珠色和弦序。
const Symphony := preload("res://scripts/act4_symphony_audio.gd")
const SECRET_CODE := [1, 4, 3, 6]
const PEARLS := {
	1: Color("#ff9380"), 4: Color("#ffe27a"),
	3: Color("#7cffde"), 6: Color("#ffffff"),
}
const ICE := Color("#d8f4ff")
const AMBER := Color("#ffe5b8")
const SLATE := Color("#172644")
const BRASS := Color("#b18856")
# 上层东龛：浮雕占 x=343..385、y=65..94，避开左侧果实和右侧垂灯。
const VAULT := Vector2i(364, 80)
const BODY_WIDTHS := [9, 9, 10, 10, 9, 8, 7, 8, 9, 10, 11, 11, 11, 10, 9, 8, 6]
@onready var room = get_parent()
@onready var audio = get_node("/root/AudioManager")
@onready var room_id := str(room.level.get("identifier", ""))
@onready var dome := room_id == "A4_02"
@onready var stage := dome or bool(room.settings.get("oasis", false))
@onready var extent := Vector2i(room.level.pxWid, room.level.pxHei)
var relief: Node2D
var clock := 0.0
var pulse := 0.0
var reveal := 0.0

func _ready() -> void:
	name = "Act4SnowEncoreFX"
	z_index = 5
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	if room_id == "A4_19":
		relief = Node2D.new()
		relief.name = "BoneRelief"
		relief.position = VAULT
		relief.z_as_relative = false
		relief.z_index = -2
		relief.use_parent_material = true
		relief.draw.connect(_mural)
		add_child(relief)
	set_physics_process(stage or room_id == "A4_19")

func _physics_process(dt: float) -> void:
	if not room.channels.has("perm_stem_solo") and room_id != "A4_19":
		return
	clock += dt
	if room_id == "A4_19" and is_instance_valid(room.player):
		# 地面仅见微光。吸附到东拱附近，珠光才依次扫过四弦。
		var center: Vector2 = room.player.body_rect().get_center()
		var close: bool = room.player._surface_dir != Vector2.ZERO and center.distance_to(Vector2(VAULT)) < 92.0
		reveal = move_toward(reveal, 1.0 if close else 0.0, dt * 3.0)
	var seconds: float = audio.beat_clock()
	var beat := (seconds if seconds >= 0.0 else clock) / Symphony.BEAT
	pulse = 0.5 + 0.5 * cos(TAU * beat)
	if relief:
		relief.queue_redraw()
	queue_redraw()

func _draw() -> void:
	if stage and room.channels.has("perm_stem_solo"):
		_snow_stage()
		if dome:
			_relic(256, 74 + roundi(2 * sin(clock * 1.7)))

func _mural() -> void:
	var awake: bool = room.channels.has("perm_symphony_complete")
	var stone := Color("#16253f")
	var bevel := Color("#304360")
	var bone := bevel.lerp(AMBER, 0.14 + 0.16*reveal if awake else 0.04)
	var ink := Color("#0a1020")
	var edge := bevel.lerp(ICE, 0.15+0.15*reveal)
	# 保持原龛的四十三列、三十行，磨损只切断反光，不切断拱梁。
	for x in range(-21,22):
		var k := absi(x)
		var top := -15+roundi(k*0.35)+maxi(0,k-16)
		var bottom := 14-k/7-maxi(0,k-17)
		relief.draw_rect(Rect2(x, top, 1, bottom-top+1), ink)
		relief.draw_rect(Rect2(x, top+1, 1, bottom-top-1), bevel)
		relief.draw_rect(Rect2(x, top+2, 1, bottom-top-4), stone)
		if x not in [-17, -14, 6, 10, 11]:
			relief.draw_rect(Rect2(x, top+1, 1, 1), edge)
			relief.draw_rect(Rect2(x, top+3, 1, 1), bone)
		if k%5 != 3:
			relief.draw_rect(Rect2(x, bottom-2, 1, 1), bone)
	for side: int in [-1,1]:
		for j in 14:
			var x := side*(19-roundi(3*pow(j/13.0, 3)))
			relief.draw_rect(Rect2(x-2, -5+j, 5, 1), ink)
			relief.draw_rect(Rect2(x-1, -5+j, 3, 1), bevel)
			relief.draw_rect(Rect2(x-side, -5+j, 1, 1), bone)
			if j in [0,1,10]:
				relief.draw_rect(Rect2(x-2, -5+j, 5, 1), edge if j == 0 else bevel)
		for j in 6:
			relief.draw_rect(Rect2(side*(j+1), -11+j/2, 1, 2), bone)
			relief.draw_rect(Rect2(side*(j+1), 11-j/3, 1, 1), edge)
	for j in range(-2,3):
		var w := 2-absi(j)
		relief.draw_rect(Rect2(-w, -12+j, w*2+1, 1), ink)
		relief.draw_rect(Rect2(0, -12+j, w+1, 1), edge)
	# 弦序从上往下，与绿洲琴弦的零起始编号一致。
	for i in SECRET_CODE.size():
		var idx: int = SECRET_CODE[i]
		var u := -12 + i*8
		var v := -7 + idx*2
		var pearl: Color = PEARLS[idx]
		var head := -9+absi(u)/4
		relief.draw_rect(Rect2(u-2, head, 5, 10-head), bevel)
		relief.draw_rect(Rect2(u-2, head, 4, 9-head), ink)
		relief.draw_rect(Rect2(u-1, head-1, 3, 11-head), stone)
		relief.draw_rect(Rect2(u, head, 1, 10-head), bone)
		relief.draw_rect(Rect2(u-1, head, 1, 10-head), ink)
		relief.draw_rect(Rect2(u-2, 9, 5, 1), bone)
		var glow := 0.16
		if awake:
			var sweep := pow(maxf(0.0, cos(TAU*(clock/2.5-i*0.25))), 4)
			glow = 0.65 + 0.1*pulse + 0.25*reveal*sweep
			relief.draw_rect(Rect2(u-3, v-3, 7, 7), Color(pearl, 0.12*glow))
			relief.draw_rect(Rect2(u-2, v-2, 5, 5), Color(pearl, 0.22*glow))
		var gem := stone.lerp(pearl, glow)
		for j in range(-3,4):
			var w := 3-absi(j)
			relief.draw_rect(Rect2(u-w,v+j,2*w+1,1), ink)
			if w > 0:
				relief.draw_rect(Rect2(u-w+1,v+j,2*w-1,1), gem.darkened(0.32))
				relief.draw_rect(Rect2(u-w+1,v+j,w,1), gem)
		relief.draw_rect(Rect2(u,v-1,1,2), pearl if awake else bevel)
		relief.draw_rect(Rect2(u-1,v-1,1,1), ICE if awake else bone)

func _relic(x: int, y: int) -> void:
	# 断开的冰晶光环，金色四芒标记主拍。
	for i in range(-20, 21):
		var half := roundi(sqrt(420 - i*i))
		draw_rect(Rect2(x-half, y+i, half*2+1, 1), Color(ICE, 0.07 + pulse*0.05))
		if absi(i) > 2 and absi(i) < 19:
			for side: int in [-1, 1]:
				draw_rect(Rect2(x+side*half-1, y+i, 2, 1), Color(AMBER, 0.40+0.34*pulse))
	for side: int in [-1, 1]:
		var reach := 3 + roundi(2*pulse)
		draw_rect(Rect2(x+side*20, y-reach, 1, reach*2+1), AMBER)
		draw_rect(Rect2(x+side*20-2, y, 5, 1), Color.WHITE)
	# 双缺角琴身、冰蓝切面、象牙护板、六根弦及三对弦钮。
	for row in BODY_WIDTHS.size():
		var w: int = BODY_WIDTHS[row]
		var v := y + row
		draw_rect(Rect2(x-w, v, 2*w+1, 1), ICE)
		draw_rect(Rect2(x-w+1, v, w, 1), Color("#78bbd8"))
		if row < 4:
			draw_rect(Rect2(x-8+row, v, 15-2*row, 1), SLATE)
		if row >= 5 and row <= 14:
			draw_rect(Rect2(x+1, v, w-3, 1), Color.WHITE)
	draw_rect(Rect2(x-4, y-17, 9, 6), AMBER)
	draw_rect(Rect2(x-3, y-19, 7, 2), Color.WHITE)
	draw_rect(Rect2(x-4, y-11, 9, 16), BRASS)
	draw_rect(Rect2(x-6, y+4, 13, 9), SLATE)
	for i in 3:
		draw_rect(Rect2(x-6, y-17+i*2, 13, 1), AMBER)
		draw_rect(Rect2(x-3, y-8+i*4, 7, 1), SLATE)
	for i in 6:
		var u := x-5+i*2
		draw_rect(Rect2(u, y+5, 1, 7), ICE)
		draw_rect(Rect2(x-3+i, y-14, 1, 18), ICE if i%2 == 0 else Color("#5998b6"))
	draw_rect(Rect2(x-6, y+12, 13, 2), BRASS)
	draw_rect(Rect2(x-5, y+12, 11, 1), AMBER)

func _snow_stage() -> void:
	for i in 3:
		var tint := Color(AMBER, 0.04 + 0.05*pulse)
		var origin := roundi(extent.x * (0.16 + i*0.34) + 5*sin(clock*0.36+i))
		for y in range(0, extent.y, 4):
			var w := 5 + floori(y*0.061)
			var x := origin + roundi(y*(0.93-i)*0.29)
			draw_rect(Rect2(x-w, y, w*2, 4), tint)
			draw_rect(Rect2(x+w+3, y, 3, 4), tint)
	for i in 36:
		var sway := 9*sin(clock*0.52 + i*2.4) + 4*sin(clock*1.12 + i)
		var x := posmod(i*137 + roundi(sway), extent.x)
		var y := posmod(i*83 + floori(clock*(8 + i%9)), extent.y)
		var size := 2 if i%3 == 0 else 1
		var tint := Color(ICE if i%2 else Color.WHITE, 0.675 + 0.225*sin(clock*1.5+i))
		draw_rect(Rect2(x, y, size, size), tint)

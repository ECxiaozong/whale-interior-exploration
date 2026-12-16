extends Node2D
## 声音来自升降台的骨管和交替瓣。只读实际运动和碰撞变化，不再跑一套节拍器。
const Choir := preload("res://scripts/act4_choir.gd")
const TONES := [Color("#84ecff"), Color("#cfabff"), Color("#ffc77a")]
var source: Node2D
var lift := false
var last_y := 0.0
var direction := 0
var closed := false
var note := 0
var ring := 0.0
var voice := AudioStreamPlayer.new()
@onready var room = get_parent()
@onready var music = get_node("/root/AudioManager")

func _ready() -> void:
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	z_index = 1
	voice.bus = &"Feedback"
	add_child(voice)
	last_y = source.position.y
	if not lift:
		closed = source.is_solid

func _physics_process(dt: float) -> void:
	if not is_instance_valid(source) or not is_instance_valid(room.player) or room.exiting:
		return
	var sound := false
	position = source.position
	var rect: Vector2 = source.get_meta("size")
	if lift:
		var motion := signi(roundi((position.y-last_y)*1000))
		if motion != 0:
			sound = direction != 0 and motion != direction
			direction = motion
			note = 2 if motion > 0 else 0
		last_y = position.y
		position.y += rect.y*0.5
	elif source.is_solid != closed:
		closed = source.is_solid
		sound = true
		note = 0 if closed else 1
	var distance := position.distance_to(room.player.position)
	if sound and distance < 146 and room.elapsed > 0.16 and not music._listening:
		voice.stream = Choir.vowel([48,55,63][note],true)
		voice.volume_db = -10.0 - distance*0.12
		voice.play()
		ring = 0.24
	if music._listening and voice.playing:
		voice.stop()
	if ring > 0.0:
		ring = maxf(0,ring-dt)
		queue_redraw()

func _draw() -> void:
	if lift:
		for i in 3:
			var h := 5-2*i
			draw_rect(Rect2(4*i-5,0,3,h),Color("#84506a"))
			draw_rect(Rect2(4*i-5,h,3,1),TONES[i])
	if ring <= 0:
		return
	var radius := 3 + roundi(11*(1.0-ring/0.24))
	for side in [-1,1]:
		for j in range(-4,5):
			draw_rect(Rect2(side*(radius-absi(j)/2.0), j+2, 1, 1), TONES[note])

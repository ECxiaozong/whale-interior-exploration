extends Node2D
## 镜中果串、承露贝壳和七管探测仪共用一个 9×10 格装饰框。先命中果串，再成功翻面。
enum Phase { HANGING, FALLING, IN_SHELL, REWIND, DISPLAY, DONE }
const FRUIT := [
	"  oo", "  oso", "   owo", "   oshoo", "   owwhhoo        oo",
	"   oshwwhhooo   ohho", "    oshwwwhhhooowho", "    oshhwwwwwwwwho",
	"     oshhhhhhhhso", "      osshhhhhso", "       oossssoo", "         oooo"
]
const GOLD := {"o": Color("622f3c"), "s": Color("e38029"), "h": Color("ffcf3d"), "w": Color("fff5ac")}
const GEL := {"o": Color("115948"), "s": Color("20c879"), "h": Color("78ff93"), "w": Color("deffc7")}
const READING := "1048596"
# 管内钨丝，首管右下角另接小数点。
const FILAMENTS := {
	"1": [4,12,4,4,4,4,14], "0": [14,17,17,17,17,17,14],
	"4": [2,6,10,18,31,2,2], "8": [14,17,17,14,17,17,14],
	"5": [31,16,16,30,1,17,14], "9": [14,17,17,15,1,1,14],
	"6": [14,16,16,30,17,17,14]
}
const STEM := Vector2(123, 6)
const SHELL := Vector2(63, 136)
const STEP := 0.085
const FADE_AT := 3.0
const RING := preload("res://assets/audio/sfx/worldline_chime.mp3")
static var reverse_chime: AudioStreamWAV
@onready var audio = get_node("/root/AudioManager")
var voice := AudioStreamPlayer.new()
var phase := Phase.HANGING
var elapsed := 0.0
var returning := false
var lit := 0

func _ready() -> void:
	z_index = -1
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	if reverse_chime == null:
		reverse_chime = _make_reverse_chime()
	voice.bus = &"Feedback"
	voice.volume_db = -9.0
	add_child(voice)
	set_process(false)
	set_physics_process(false)

# 灯管熄灭后仍可听完。按音频读头跟随尾奏恢复配乐，静音时不压低配乐。
func _process(_dt: float) -> void:
	if not voice.playing:
		audio.set_listening(false)
		set_process(false)
		return
	var tail := smoothstep(RING.get_length() - 0.56, RING.get_length(), voice.get_playback_position())
	var amount := (1.0 - tail) * clampf(audio.sfx_volume * 2.0, 0.0, 1.0)
	audio.set_listening(amount > 0.0, 1.0 - 0.92 * amount)

func _exit_tree() -> void:
	if is_processing() and is_instance_valid(audio):
		audio.set_listening(false)

func on_shot(_target: Object, point: Vector2, hero: CharacterBody2D) -> void:
	if phase != Phase.HANGING or not is_inside_tree():
		return
	# 仅检查实弹从角色中心到首个碰撞点或射程末端的线段，果串本身不挡弹。
	var center := STEM + Vector2(0, 7) - Vector2(72, 80)
	var origin: Vector2 = to_local(hero.body_rect().get_center())
	var nearest := Geometry2D.get_closest_point_to_segment(center, origin, to_local(point))
	if nearest.distance_to(center) <= 10.5:
		_begin(Phase.FALLING)

func on_flip() -> void:
	if phase == Phase.FALLING:
		returning = true
	elif phase == Phase.IN_SHELL:
		_begin(Phase.REWIND)

func _begin(next: Phase) -> void:
	phase = next
	if phase == Phase.REWIND:
		voice.stream = reverse_chime
		voice.play()
	elif phase == Phase.DISPLAY:
		voice.stream = RING
		voice.volume_db = -1.5
	elapsed = 0.0
	set_physics_process(phase not in [Phase.IN_SHELL, Phase.DONE])

func _physics_process(dt: float) -> void:
	elapsed += dt
	match phase:
		Phase.FALLING:
			if elapsed >= 0.82:
				_begin(Phase.REWIND if returning else Phase.IN_SHELL)
		Phase.REWIND:
			if elapsed >= 0.85:
				_begin(Phase.DISPLAY)
		Phase.DISPLAY:
			if elapsed < FADE_AT:
				var count := mini(7, int(elapsed / STEP))
				if lit < 7 and count == 7:
					voice.play()
					set_process(true)
				lit = count
			else:
				lit = maxi(0, 6 - int((elapsed - FADE_AT) / 0.14))
				if lit == 0:
					_begin(Phase.DONE)
	queue_redraw()

func _draw() -> void:
	draw_set_transform(Vector2(-72, -80))
	# 右侧岩檐下的短藤。果串和命中判定共用蒂的位置，落点仍在原贝壳。
	for i in 21:
		var x := STEM.x + i
		var y := STEM.y - 4 + roundi(0.024 * (i - 12) * (i - 12))
		draw_rect(Rect2(x, y, 1, 4), Color("285358"))
		draw_rect(Rect2(x, y, 1, 1), Color("76ae7e"))
	for i in 3:
		draw_rect(Rect2(STEM.x+3-3*i, STEM.y-2-2*i, 6, 2), Color("589876"))
	_banana(STEM, 1.53, false)
	_banana(STEM, 0.94, false)
	# 珍珠母色的贝唇与向内收束的肋纹。
	for i in range(-16, 17):
		var h := roundi(sqrt(1.0 - i*i / 289.0) * 9.0)
		draw_rect(Rect2(56+i, 148, 1, h), Color("79365f"))
		draw_rect(Rect2(56+i, 148, 1, h-2), Color("d08b94"))
	for y in 8:
		for rib in range(-3, 4):
			draw_rect(Rect2(56 + roundi(rib * (4.5 - 0.39*y)), 148+y, 1, 1), Color("955074"))
	for i in 7:
		draw_rect(Rect2(39 + 5*i, 146, 4, 1), Color("ffc3ac"))
	draw_rect(Rect2(39, 147, 35, 2), Color("ffe4af"))
	draw_rect(Rect2(49, 157, 15, 3), Color("96546c"))
	draw_rect(Rect2(48, 157, 17, 1), Color("dc8990"))
	if phase == Phase.DISPLAY:
		_detector()
	var drop := 0.0
	if phase == Phase.FALLING:
		drop = pow(minf(1.0, elapsed / 0.7), 2)
	elif phase == Phase.IN_SHELL:
		drop = 1.0
	elif phase == Phase.REWIND:
		drop = 1.0 - pow(elapsed / 0.85, 2)
	var at := Vector2(lerpf(STEM.x, SHELL.x, sqrt(drop)), lerpf(STEM.y, SHELL.y, drop))
	_banana(at.round(), 0.25 * (1.0 - drop), phase >= Phase.REWIND)
	if phase in [Phase.REWIND, Phase.DISPLAY]:
		for i in 8:
			var angle := 2.4 * i
			var r := 10.0 + fmod(5 * i + elapsed * 19, 12.0)
			var spark := at + Vector2(-7, 7) + Vector2.from_angle(angle) * r
			draw_rect(Rect2(spark.round(), Vector2(1, 2)), Color("9afbb7", 1.0 if phase == Phase.REWIND else maxf(0, 1.0 - elapsed)))

func _banana(at: Vector2, angle: float, gel: bool) -> void:
	# 绕果蒂水平镜像已旋转的果实。贝壳与数字保持原方向。
	var pose := Transform2D(angle, Vector2.ZERO).scaled(Vector2(-1, 1))
	pose.origin = Vector2(-72, -80) + at
	draw_set_transform_matrix(pose)
	var palette := GEL if gel else GOLD
	for y in FRUIT.size():
		for x in FRUIT[y].length():
			var key: String = FRUIT[y][x]
			if key != " ":
				draw_rect(Rect2(x-3, y-1, 1, 1), palette[key])
	if gel:
		for x in [5, 10, 13]:
			draw_rect(Rect2(x, 8, 1, 7 if x == 10 else 4), GEL.h)
	draw_set_transform(Vector2(-72, -80))

func _detector() -> void:
	draw_rect(Rect2(59, 61, 85, 5), Color("291c2c"))
	draw_rect(Rect2(60, 61, 84, 1), Color("936347"))
	for i in 7:
		var x := 65 + 11*i + (3 if i > 0 else 0)
		var active := i < lit
		draw_rect(Rect2(x-4, 47, 9, 14), Color("201729"))
		draw_rect(Rect2(x-3, 46, 7, 1), Color("896465"))
		draw_rect(Rect2(x-2, 45, 5, 1), Color("9c7161"))
		draw_rect(Rect2(x-1, 44, 2, 1), Color("87514b"))
		draw_rect(Rect2(x-2, 47, 2, 1), Color("bb9c8e"))
		draw_rect(Rect2(x+4, 48, 1, 10), Color("563449"))
		draw_rect(Rect2(x-3, 48, 1, 10), Color("705261"))
		draw_rect(Rect2(x-3, 59, 7, 2), Color("98664a"))
		if not active:
			continue
		draw_rect(Rect2(x-7, 43, 15, 21), Color("ff781813"))
		draw_rect(Rect2(x-5, 45, 11, 17), Color("ff781828"))
		draw_rect(Rect2(x-2, 59, 5, 1), Color("db8249"))
		var rows: Array = FILAMENTS[READING[i]]
		for y in 7:
			for col in 5:
				if rows[y] & (16 >> col):
					draw_rect(Rect2(x+col-3, 49+y, 3, 3), Color("ff6f162a"))
					draw_rect(Rect2(x+col-2, 50+y, 1, 1), Color("ffdb81"))
		if i == 0:
			draw_rect(Rect2(x+6, 56, 2, 2), Color("ffb74d"))

# 向上扫频的水滴尾音，归位前收住，留出灯管逐个点亮的间隙。
static func _make_reverse_chime() -> AudioStreamWAV:
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = 22050
	var pcm := PackedByteArray()
	var count := roundi(clip.mix_rate * 0.85)
	pcm.resize(count * 2)
	for i in count:
		var t := float(i) / clip.mix_rate
		var a := TAU * (160 * t + 245 * t * t)
		var env := t * t * (1.0 - smoothstep(0.76, 0.85, t))
		pcm.encode_s16(i * 2, roundi(14500 * env * (sin(a) + 0.3 * sin(a * 2))))
	clip.data = pcm
	return clip

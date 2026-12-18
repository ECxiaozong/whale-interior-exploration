extends Node2D
## 低音室的一次即兴表演。沿用心瓣歌者和听答区，不改节拍、评分或开门状态。
const Choir := preload("res://scripts/act4_choir.gd")
const INK := Color("#340e30")
const HOT := Color("#ff3450")
const GOLD := Color("#ffbd5e")
const IVORY := Color("#fff4c5")
const SLAM := 0.09
const POINT := 0.19
const END := 0.76
const RATE := 22050
static var clip: AudioStreamWAV
var voice := AudioStreamPlayer.new()
var streak := 0
var counted := false
var performed := false
var elapsed := 0.0

static func accepts(fields: Dictionary) -> bool:
	return fields.score == "echo" and fields.channel == "perm_echo"

func _ready() -> void:
	hide()
	set_physics_process(false)
	use_parent_material = true
	if clip == null:
		clip = make_clip()
	voice.stream = clip
	voice.volume_db = -3.0
	voice.bus = &"Feedback"
	add_child(voice)

func next_round() -> void:
	# 答句结束才判定整轮旁听，避免首拍超时吞掉随后按下的虾炮。
	if not counted:
		streak = 0
	counted = false
	hide()
	set_physics_process(false)

func miss(to_left: bool) -> bool:
	if counted or performed:
		return false
	counted = true
	streak += 1
	if streak < 3:
		return false
	performed = true
	elapsed = 0.0
	scale.x = -1 if to_left else 1
	show()
	set_physics_process(true)
	voice.play()
	return true

func _physics_process(dt: float) -> void:
	elapsed += dt
	if elapsed >= END:
		hide()
		set_physics_process(false)
	queue_redraw()

func _bar(x: int, y: int, w: int, h: int, color: Color) -> void:
	draw_rect(Rect2(x,y,w,h),color)

func _draw() -> void:
	var pointing := elapsed >= POINT
	var impact := elapsed >= SLAM and not pointing
	# 小节标记和下方八颗骨珠始终留在演出框外。
	if elapsed >= SLAM:
		var reach := 1.0 - smoothstep(0.45, END, elapsed)
		# 每根射线往外收尖，相邻射线露出暗部，给手势让出轮廓。
		for side in [-1, 1]:
			for i in 8:
				var span := roundi([30,48,39,58,44,54,34,24][i]*reach)
				var rise := float([-17,-15,-9,-5,2,8,11,15][i])
				for j in range(4,span,2):
					var x: int = side*j
					var v := float(j)/span
					var width := 1+roundi(4*(1.0-v))
					var color := (IVORY if impact else GOLD) if j >= span-6 else HOT
					_bar(x-1,roundi(rise*v)-width/2,2,width,color)
	# 歌者俯身拍案，另一只鳍朝玩家伸出。
	var lift := roundi(3 * (1.0 - minf(1.0,elapsed/SLAM)))
	var y := 3 if impact else -1-lift
	draw_set_transform(Vector2(-5,y),0,Vector2(2,2))
	Choir.singer(self,Vector2.ZERO,GOLD,pointing,1.0)
	draw_set_transform(Vector2.ZERO)
	for side in [-1,1]:
		for i in 3:
			_bar(-5+side*(3+i*2),y-5-i,3,2,INK)
	var desk := 12 if impact else 10
	_bar(-27,desk,49,6,INK)
	_bar(-26,desk+1,47,1,IVORY)
	_bar(-25,desk+2,45,2,Color("#c56445"))
	for i in [-22,-17,11,16]:
		_bar(i,desk+4,3,2,GOLD)
	for x in [-20,8]:
		if x == 8 and pointing:
			continue
		var hand := desk-4-lift*2
		_bar(x-1,hand,10,5,INK)
		_bar(x,hand+1,8,3,GOLD)
		_bar(x+1,hand+1,6,1,IVORY)
		if impact:
			_bar(x-5,hand-2,3,2,IVORY)
			_bar(x+10,hand-3,3,2,IVORY)
	if pointing:
		var extension := roundi(6*smoothstep(POINT,POINT+.055,elapsed))
		_bar(3,-1,15+extension,8,INK)
		_bar(4,0,14+extension,6,Color("#752149"))
		_bar(5,0,12+extension,2,HOT)
		_bar(14+extension,-1,4,8,IVORY)
		var hand := 18+extension
		_bar(hand,-4,13,13,INK)
		_bar(hand+1,-3,11,11,GOLD)
		_bar(hand+1,-3,9,3,IVORY)
		_bar(hand+8,-2,5,6,IVORY)
		for i in 3:
			_bar(hand+3,1+i*3,5,1,INK)
			_bar(hand+3,2+i*3,4,1,IVORY)
		# 指尖斜向下，指向回奏区。
		for i in 6:
			_bar(hand+11+i,i-1,4,5,INK)
		for i in 6:
			_bar(hand+11+i,i,3,3,IVORY)

# 预留举手的时间，让木桌拍击声与落掌同帧。
static func make_clip() -> AudioStreamWAV:
	var data := PackedByteArray()
	var start := roundi(RATE * SLAM)
	var samples := roundi(RATE * 0.23)
	data.resize((start + samples) * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 417
	for i in samples:
		var t := float(i)/RATE
		var thud := sin(TAU*(143*t+0.86*(1-exp(-70*t)))) + 0.43*sin(TAU*363*t)
		var tap := thud*exp(-26*t) + rng.randf_range(-1,1)*exp(-95*t)
		data.encode_s16((start + i) * 2, roundi(tap * 12500))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav

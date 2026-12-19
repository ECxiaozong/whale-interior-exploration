extends Node2D
## 碑座中心为原点，乐器随原曲读头呼吸。试听只响一次，不会写入频道。
const Symphony := preload("res://scripts/act4_symphony_audio.gd")
const Instruments := preload("res://scripts/act4_multi_instrument_fx.gd")
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const PALETTE := {
	"bass":[Color("#f4b565"), Color("#ffe7a8")],
	"perc":[Color("#ff8b78"), Color("#7cf6e4")],
	"harp":[Color("#7cf6e4"), Color("#c8fff6")],
	"lead":[Color("#ffe28a"), Color("#fff8d4")],
}
const PREVIEWS := {"bass":["organ",48], "perc":["drum",60], "harp":["harp",75], "lead":["organ",72]}
const INK := Color("#0a1020")
const STONE := Color("#394b72")
const OXIDE := Color("#7d6a52")
@onready var room = get_parent()
@onready var audio = get_node("/root/AudioManager")
@onready var fields: Dictionary = get_meta("fields")
@onready var stem_id: String = fields.stem_id
@onready var channel: String = fields.get("channel", "")
@onready var voices := Instruments.Voices.new()
var light: PointLight2D
var awake := false
var near := false
var cooldown := 0.0
var swell := 0.0
var beat := 0.0
var pulse := 0.0
var body := STONE
var trim := OXIDE

func _ready() -> void:
	z_index = -1
	position = position.round()
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	if channel.is_empty():
		channel = Symphony.STEM_CHANNELS[stem_id]
	add_child(voices)

	# 在环境层统计全房灯数前预留名额，点亮时不增加灯数。
	light = PointLight2D.new()
	light.enabled = false
	light.position = Vector2(0, -33)
	light.texture = Atmosphere.light_texture()
	light.texture_scale = 1.25
	light.color = Color("#ffe4ab")
	add_child(light)

func _awaken() -> void:
	awake = true
	body = PALETTE[stem_id][0]
	trim = PALETTE[stem_id][1]
	light.enabled = true

func _physics_process(dt: float) -> void:
	if room.exiting or not is_instance_valid(room.player):
		return
	var seconds: float = audio.beat_clock()
	beat = (seconds if seconds >= 0 else float(room.elapsed)) / Symphony.BEAT
	if not awake and (room.channels.has(channel) or Symphony.unlocked_stems(room.channels).has(stem_id)):
		_awaken()
	if awake:
		pulse = exp(-5.5*fposmod(beat, 1.0))
		light.energy = 0.36 + pulse*0.29
	else:
		cooldown = maxf(0.0, cooldown - dt)
		swell = maxf(0.0, swell - dt*1.5)
		var center: Vector2 = room.player.body_rect().get_center()
		var close := center.distance_to(position) <= 28.0
		if close and not near and cooldown <= 0.0:
			var preview: Array = PREVIEWS[stem_id]
			voices.sound(preview[0], [preview[1]], -16.0)
			cooldown = 4.0
			swell = 1.0
		near = close
		pulse = swell
		body = STONE.lerp(PALETTE[stem_id][0], 0.54 + 0.32*swell)
		trim = OXIDE.lerp(PALETTE[stem_id][1], 0.72 + 0.28*swell)
	queue_redraw()

func _r(x: int, y: int, w: int, h: int, tint: Color) -> void:
	draw_rect(Rect2(x, y, w, h), tint)

func _diamond(x: int, y: int, radius: int, tint: Color) -> void:
	for row in range(-radius, radius+1):
		var w := radius - absi(row)
		_r(x-w, y+row, w*2+1, 1, tint)

const RECESS := Color("#070d1c")
const BEVEL := Color("#13203b")
const RIM := Color("#273e66")
const MOON := Color("#5878a3")
const BRONZE := Instruments.BRONZE
const METAL := Instruments.METAL
const GILT := Instruments.GILT
const IVORY := Instruments.IVORY

func _alcove() -> void:
	# 双层尖拱。拱石断缝沿肩部下切，凹面留暗衬出乐器。
	for x in range(-23, 24):
		var k := absi(x)
		var top := -72 + roundi(k*0.56 + 9*pow(k/23.0, 4))
		_r(x, top, 1, -top, INK)
		_r(x, top+1, 1, -top-2, BEVEL)
		_r(x, top+1, 1, 4, RIM)
		_r(x, top+1, 1, 1, MOON if k%6 != 4 else BEVEL)
		_r(x, top+5, 1, 1, INK)
		_r(x, top+6, 1, 1, RIM)
		if k < 19:
			_r(x, top+9, 1, -top-10, RECESS)
	for side: int in [-1,1]:
		var x := side*21
		_r(x-3, -49, 7, 48, INK)
		_r(x-2, -48, 5, 46, BEVEL)
		_r(x-2, -46, 2, 42, RIM)
		_r(x+1, -46, 1, 42, RIM)
		_r(x-2, -44, 1, 12, MOON)
		for y in [-51, -9]:
			_r(x-4, y, 9, 6, INK)
			_r(x-3, y+1, 7, 4, RIM)
			_r(x-3, y+1, 6, 1, MOON)
			_r(x-2, y+3, 5, 1, BEVEL)
		# 雕出细长的矛尖凹槽，柱心由暗缝分开。
		for tip: int in [-1,1]:
			for j in 4:
				_r(x-1, -28+tip*(4+j), 3, 1, RIM if j < 2 else BEVEL)
				_r(x, -28+tip*(4+j), 1, 1, MOON if j == 0 else INK)
		_diamond(x, -28, 3, INK)
		_diamond(x, -28, 2, RIM)
		_r(x-1, -29, 1, 2, MOON)
	_diamond(0, -69, 5, INK)
	_diamond(0, -69, 4, MOON)
	_diamond(0, -69, 3, BEVEL)
	_diamond(0, -69, 2, trim)
	_r(-1, -70, 1, 1, IVORY)

func _altar() -> void:
	_r(-24, -4, 49, 4, INK)
	_r(-23, -3, 47, 2, RIM)
	_r(-19, -8, 39, 6, INK)
	_r(-18, -8, 37, 5, BEVEL)
	_r(-18, -8, 37, 1, MOON)
	_r(-16, -7, 33, 1, RIM)
	_r(-17, -2, 35, 1, MOON)
	for side: int in [-1,1]:
		for i in 3:
			var x := side*(5+i*3)
			_r(x-2, -5-i, 5, 3, INK)
			_r(x-2, -5-i, 5, 1, trim if awake else METAL)
			_r(x-1, -4-i, 3, 1, BRONZE)
			_r(x, -4-i, 1, 1, body)
			_r(x+side, -5-i, 1, 1, GILT)
		_r(side*13, -8, 1, 2, trim)
		_r(side*16-1, -6, 3, 3, RIM)
		_r(side*16-1, -6, 2, 1, MOON)
	var hue: Color = PALETTE[stem_id][0]
	var gleam: Color = PALETTE[stem_id][1]
	_diamond(0, -5, 5, INK)
	_diamond(0, -5, 4, METAL)
	_diamond(0, -5, 3, INK)
	_diamond(0, -5, 2, hue)
	_r(0, -6, 2, 2, gleam)
	_r(-1, -6, 1, 1, IVORY)
	_r(0, -4, 2, 1, hue.darkened(0.32))
	if awake:
		_diamond(0, -5, 1, Color(IVORY, 0.46+0.52*pulse))
	else:
		_diamond(0, -5, 1, Color("#ffe7a8", 0.48+0.18*sin(beat*PI)+0.32*swell))
		if swell > 0:
			_diamond(0, -5, roundi(8-4*swell), Color(trim, 0.23*swell))

func _collar(x: int, y: int, half: int) -> void:
	_r(x-half, y, 2*half+1, 4, INK)
	_r(x-half+1, y+1, 2*half-1, 2, METAL)
	_r(x-half+1, y+1, 2*half-2, 1, GILT)
	for side: int in [-1,1]:
		_r(x+side*(half-2), y+2, 1, 1, IVORY)

func _bass() -> void:
	# 两圈回管先铺暗边，再沿弯折处转动骨面高光。
	_r(-6, -16, 13, 8, BRONZE)
	_collar(0, -12, 14)
	for radius: int in [12, 6]:
		var base := -26 if radius == 12 else -27
		var metal := METAL if radius == 12 else Instruments.BONE
		for side: int in [-1,1]:
			var x := side*radius
			_r(x-3, -37, 7, 38+base, INK)
			_r(x-2, -36, 5, 37+base, BRONZE)
			_r(x-2, -36, 3, 37+base, metal)
			_r(x-1, -36, 1, 37+base, IVORY)
		for j in range(radius+4):
			var outer := roundi(sqrt((radius+3)*(radius+3)-j*j))
			var inner := roundi(sqrt(maxi(0,(radius-3)*(radius-3)-j*j)))
			var width := outer-inner+1
			for side: int in [-1,1]:
				var x := inner if side > 0 else -outer
				_r(x, base+j, width, 1, INK)
				if j < radius+3:
					_r(x+1, base+j, width-2, 1, BRONZE)
					_r(x+1, base+j, maxi(1,width-4), 1, metal)
					_r(x+2, base+j, 1, 1, IVORY)
			if j > radius-3 and j < radius+3:
				_r(-2, base+j, 5, 1, metal if j < radius+1 else BRONZE)
		_r(-4, base+radius-1, 9, 1, GILT)
	_collar(-12, -39, 4)
	_collar(-12, -30, 4)
	_r(-8, -30, 17, 4, BRONZE)
	for x in [-5,0,5]:
		_r(x-2, -36, 5, 14, INK)
		_r(x-1, -36, 3, 13, METAL)
		_r(x-1, -35, 1, 11, IVORY)
		_r(x-1, -34, 3, 1, BRONZE)
		_r(x-1, -26, 3, 1, GILT)
		_r(x-2, -37, 4, 2, GILT)
		_r(x-2, -37, 2, 1, IVORY)
	# 斜口号筒，喉部内陷，近侧卷唇吞掉内圈的下沿。
	for j in 19:
		var w := 3 + roundi(8*pow(j/18.0, 1.45))
		var x := 12-roundi(9*smoothstep(0, 18, j))
		var y := -31-j
		_r(x-w, y, 2*w+1, 1, INK)
		_r(x-w+1, y, 2*w-1, 1, BRONZE)
		_r(x-w+1, y, w+1, 1, METAL)
		_r(x-w+2, y, maxi(1,w/2), 1, GILT)
		_r(x-w+2, y, 1, 1, IVORY)
		_r(x+w-1, y, 1, 1, GILT)
	_collar(11, -36, 5)
	for i in range(-12, 13):
		var x := 4+i
		var y := -51+roundi(i*0.39)
		var h := roundi(4*sqrt(1.0-pow(i/12.0, 2)))
		_r(x, y-h-2, 1, 2*h+6, INK)
		_r(x, y-h-1, 1, 2*h+4, METAL)
		_r(x, y-h-1, 1, 1, IVORY if i < 0 else GILT)
		_r(x, y-h, 1, h*2+1, Color("#6d3725"))
		if h >= 3:
			_r(x, y-h+2, 1, h+1, INK)
		_r(x, y+h+1, 1, 2, GILT)
		if i < 3:
			_r(x, y+h+1, 1, 1, IVORY)
	for i in 3:
		var reach := 10+i*2+roundi(2*pulse)
		for side: int in [-1,1]:
			_r(side*reach-1, -17+i*2, 3, 1, Color(body, 0.46+0.48*pulse))

func _kettle(x: int, top: int, ruby: bool) -> void:
	var dark := Color("#4c1633") if ruby else Color("#14284e")
	var glaze := Color("#aa3049") if ruby else Color("#225d9b")
	var sheen := Color("#fb6670") if ruby else Color("#3fbccc")
	var skin := body if ruby else trim
	for s: int in [-1,1]:
		_r(x+s*4-1, top+11, 3, -top-19, BRONZE)
		_r(x+s*4-1, top+11, 1, -top-19, GILT)
		_r(x+s*4-2, -10, 5, 2, METAL)
	for j in 15:
		var w := 8-roundi(5*pow(j/14.0, 4))
		_r(x-w, top+j, 2*w+1, 1, INK)
		_r(x-w+1, top+j, 2*w-1, 1, dark)
		if w > 3:
			_r(x-w+2, top+j, w, 1, glaze)
			_r(x-w+3, top+j, 2, 1, sheen)
			_r(x+w-2, top+j, 1, 1, glaze)
	for dx in [-5,0,5]:
		_r(x+dx-1, top+3, 3, 6, BRONZE)
		_r(x+dx, top+3, 1, 7, GILT)
		_r(x+dx-1, top+8, 2, 1, IVORY)
	_r(x-8, top-1, 17, 5, INK)
	_r(x-7, top-2, 15, 5, METAL)
	_r(x-4, top-3, 9, 1, skin)
	_r(x-7, top+1, 15, 1, GILT)
	_r(x-6, top-2, 13, 2, skin)
	_r(x-4, top, 9, 1, skin)
	_r(x-4, top-2, 9, 1, IVORY)
	_r(x-6, top+1, 4, 1, IVORY)

func _perc() -> void:
	_r(-1, -56, 3, 48, BRONZE)
	_r(-1, -55, 1, 46, METAL)
	for i in range(-15,16):
		var y := -56+roundi(5*sqrt(absf(i/15.0)))
		_r(i, y, 1, -47-y, INK)
		_r(i, y+1, 1, -49-y, METAL)
		_r(i, y+1, 1, 1, GILT if i > 0 else IVORY)
		_r(i, -49, 1, 1, BRONZE if i%5 else GILT)
	_r(-14, -50, 29, 1, GILT)
	_r(-6, -52, 12, 1, BRONZE)
	_r(-4, -53, 6, 1, GILT)
	_r(-11, -50, 7, 1, IVORY)
	_diamond(0, -56, 3, INK)
	_diamond(0, -56, 2, METAL)
	_diamond(0, -57, 1, IVORY)
	for side: int in [-1,1]:
		var tip := -43-roundi(2*pulse)
		for layer in 2:
			for j in 19:
				var x := side*(j-9)
				var y := -28+roundi((tip+28)*j/18.0)
				if layer == 0:
					_r(x-2, y-2, 5, 5, INK)
				else:
					_r(x-1, y-1, 3, 3, METAL)
					_r(x-1, y-1, 2, 1, GILT)
					_r(x-side, y, 1, 1, IVORY if j%7 == 0 else GILT)
		_diamond(side*10, tip, 4, INK)
		_diamond(side*10, tip, 3, METAL)
		_diamond(side*10-1, tip-1, 2, trim if side > 0 else GILT)
		_r(side*10-1, tip-2, 1, 1, IVORY)
	for side: int in [-1,1]:
		_kettle(side*9, -31+roundi(pulse*(2 if side < 0 else 1)), side < 0)

func _harp() -> void:
	Instruments._tide_harp(self, Vector2(0,-8), 50, awake, beat, 0.0, true)

func _pipe(x: int, top: int, w: int, foot: int) -> void:
	_r(x, top, w, foot-top, INK)
	_r(x+1, top+1, w-2, foot-top-1, BRONZE)
	_r(x+1, top+1, w-3, foot-top-2, METAL)
	_r(x+1, top+2, 2, foot-top-3, body)
	_r(x+1, top+3, 1, foot-top-6, IVORY)
	_r(x+w-2, top+3, 1, foot-top-6, trim)
	_r(x, top+1, w, 1, GILT)
	_r(x+1, top+1, 2, 1, IVORY)
	# 尖唇下方的暗窗与下唇反光。
	for j in 3:
		_r(x+3-j, top+5+j, j*2+1, 2, INK)
	_r(x+2, top+8, 3, 1, BRONZE)
	_r(x+1, top+9, 5, 1, trim)
	_r(x+1, top+10, 5, 1, BRONZE)
	_r(x+3, top+11, 1, foot-top-14, METAL)
	_r(x+2, top+12, 1, 3, trim)
	_r(x+2, foot-6, 1, 1, GILT)
	_r(x+1, foot-3, 5, 1, GILT)

func _lead() -> void:
	for i in range(-2,3):
		var x := i*7
		var top := -46+absi(i)*7
		_pipe(x-3, top, 7, -14)
		_diamond(x, top-2, 3, INK)
		_diamond(x, top-2, 2, METAL)
		_diamond(x, top-3, 1, IVORY)
	_r(-16, -17, 33, 9, INK)
	_r(-15, -16, 31, 7, BRONZE)
	_r(-14, -15, 29, 5, METAL)
	for x in range(-12,13,4):
		_r(x-1, -14, 3, 4, BRONZE)
		_r(x, -13, 1, 3, body)
	_collar(0, -19, 17)
	_collar(0, -12, 16)
	for side: int in [-1,1]:
		for i in 10:
			var y := -46-roundi(6*pow(i/9.0, 2))
			_r(side*(i+1), y, 1, 4, BRONZE)
			_r(side*(i+1), y, 1, 2, GILT)
		_diamond(side*10, -53, 2, METAL)
		_diamond(side*10, -54, 1, IVORY)
	for i in 3:
		var y := -49-i*5
		_diamond(0, y, 5-i, INK)
		_diamond(0, y, 4-i, METAL)
		_diamond(0, y, 3-i, trim)
		_diamond(0, y-1, 2-i, IVORY)
	_r(0, -63, 1, 4, Color(IVORY, 0.55+0.45*pulse))

func _draw() -> void:
	if awake:
		for y in range(-int(position.y), -8, 4):
			var drift := roundi(sin(y*0.11+beat*PI)*2)
			var shine := fposmod(y+beat*40, 40) < 6
			_r(drift-5, y, 11, 4, Color(Instruments.MINT, 0.12+0.12*pulse))
			_r(drift-1, y, 3, 4, Color(Instruments.GOLD, 0.24+0.26*pulse))
			if shine:
				_r(drift, y, 1, 3, Color.WHITE)
	_alcove()
	match stem_id:
		"bass": _bass()
		"perc": _perc()
		"harp": _harp()
		"lead": _lead()
	_altar()

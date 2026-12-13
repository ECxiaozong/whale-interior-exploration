extends Node2D
## 同一枚奇异橘子的回访提示。只听取已有授能和收藏状态，不写存档或触发机关。
const SHELL := [
	"     .......    ",
	"   ..ttttttt.   ",
	"  .ttwwwwwwtt.  ",
	" .ttwwttttwwt.  ",
	" .twtt....twwt. ",
	".twt..gggg.ttt. ",
	".twt.g....g.tw. ",
	".tt.g..gg.g.tw. ",
	".tt.g..gg...wt. ",
	" .tt.g....gwt.  ",
	" .twt.ggggtt.   ",
	"  .twwttttt..   ",
	" ..ttwwwwtttt.. ",
	".tttttttttttttt.",
	" .............. "
]
@onready var music = get_node("/root/AudioManager")
static var chime: AudioStreamWAV
var variant_id: int
var halo := Sprite2D.new()
var voice := AudioStreamPlayer.new()
var awake := false
var collected := false
var called := false
var _seen_locked := false
var _delay := 0.0
var _flare := 0.0
var _breath := 0.0

func configure(key: int, light: Texture2D, blend: Material) -> void:
	variant_id = key
	z_index = 1
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	halo.texture = light
	halo.material = blend
	halo.position = Vector2.ZERO
	halo.scale = Vector2.ONE * 0.24
	halo.show_behind_parent = true
	halo.visible = false
	add_child(halo)
	if chime == null:
		chime = make_chime()
	voice.stream = chime
	voice.bus = &"Feedback"
	voice.volume_db = -12.0
	add_child(voice)

static func make_chime() -> AudioStreamWAV:
	# 连奏的双泛音，慢起音以区别于乐师的短促敲击。
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	var pcm := PackedByteArray()
	var count := roundi(0.8 * stream.mix_rate)
	pcm.resize(count * 2)
	for i in count:
		var t := float(i) / stream.mix_rate
		var u := maxf(0.0, t - 0.14)
		var tone := sin(TAU * 392.0 * t) * t * exp(-13.0 * t)
		tone += sin(TAU * 523.25 * u) * u * exp(-11.0 * u)
		pcm.encode_s16(2 * i, roundi(460000 * tone * (1.0 - smoothstep(0.65, 0.8, t))))
	stream.data = pcm
	return stream

func step(dt: float, center: Vector2, unlocked: bool, specials: Dictionary, time: float) -> void:
	collected = variant_id > 0 and specials.has(str(variant_id))
	awake = unlocked and not collected
	if not unlocked:
		_seen_locked = true
	if collected and voice.playing:
		voice.stop()
	# 首次授能时让祭坛音先落下。带着能力回房只在靠近时回应一次。
	if awake and not called:
		_delay += dt
		var offset := center - position
		var nearby := offset.length() <= 60.0 and absf(offset.y) < 40.0
		var grant := _seen_locked and offset.length() < 192.0
		if (_delay >= 0.8 if grant else nearby):
			called = true
			_flare = 1.0
			voice.play()
	_flare = maxf(0.0, _flare - dt * 1.4) if awake else 0.0
	var clock: float = music.beat_clock() if DisplayServer.get_name() != "headless" else -1.0
	_breath = 0.5 + 0.5 * sin(TAU * (clock if clock >= 0.0 else time) / 2.5)
	halo.visible = not collected
	halo.modulate = Color(0.3, 1.0, 0.93, 0.16 + 0.19 * _breath + 0.4 * _flare if awake else 0.10)
	queue_redraw()

func _draw() -> void:
	draw_set_transform(Vector2(-8, -8))
	var rim := Color("75aaa9") if not awake else Color("5ce9d8").lerp(Color.WHITE, _flare)
	var pearl := Color("d7e4c4") if not awake else Color("eeffdd")
	var core := Color("efad65") if not awake else Color("ffcc54").lerp(Color.WHITE, _breath)
	var palette := {".": Color("142036"), "t": rim.darkened(0.36), "w": pearl, "g": core}
	for y in SHELL.size():
		for x in SHELL[y].length():
			var mark: String = SHELL[y][x]
			if mark != " ":
				var color: Color = palette[mark]
				draw_rect(Rect2(x, y + 1, 1, 1), color.darkened(0.64) if collected else color)
	if awake:
		for side in [-1, 1]:
			var lift := roundi(2.0 * _breath + 3.0 * _flare)
			for j in 5 + lift:
				var dx := 6 + roundi(1.5 * sin(float(j) * 0.6 + _breath))
				draw_rect(Rect2(8 + side * dx, 6 - j, 1, 1), rim)
			draw_rect(Rect2(8 + side * 5, 1 - lift, 2, 2), core)

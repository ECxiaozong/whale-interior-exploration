extends Node2D
const GameKeys := preload("res://scripts/gameplay_keys.gd")
## 《双生脉搏》每小节四拍。四小节依次示范、预备、回奏和休息。
## 表中的数字按八分音符计。只在完整的句子中判定，不处罚进房截到的半句。
const Keycaps := preload("res://scripts/pixel_keycap_fx.gd")
const Instruments := preload("res://scripts/act4_instruments.gd")
const Recital := preload("res://scripts/act4_recital.gd")
const Applause := preload("res://scripts/act4_applause.gd")
const Objection := preload("res://scripts/act4_objection.gd")
const Choir := preload("res://scripts/act4_choir.gd")
const STEP := 60.0 / 96.0 / 2.0
const BAR := 8 * STEP
const LOOP := 32 * BAR
const ANSWER := 2 * BAR
const REST := 3 * BAR
const CYCLE := 4 * BAR
const PRE_ROLL := 0.25
const MIX_RATE := 22050
const HAT_GAIN := [0.09, 0.20, 0.08, 0.17, 0.11, 0.23, 0.08, 0.16]
const STICK_GAIN := [0.30, 0.25, 0.33, 0.42]
const MISS_SECONDS := 0.55
const THREE_HEARTS := [0, 2, 6]
const TRIO_SCATTER_SECONDS := 0.32
# 谱面按原带的八分音符编号。低音室和每层骨冠先给骨架，再把新声部填进空拍。
const SCORES := {
	"call": [[4], [0, 4]],
	"echo": [[0, 4], [0, 3, 6], [0, 1, 3, 6]],
	"rest": [[0, 4], [0, 3, 6]],
	"trio": [THREE_HEARTS, [1, 4, 7], [0, 1, 3, 4, 6]],
	"boss": [[0, 3, 6], [0, 2, 3, 6, 7], [1, 4, 7], [1, 2, 4, 5, 7],
		[0, 2, 5], [0, 2, 5, 7], [0, 1, 2, 4, 5, 7], [6]]
}
# B 面保留原有的移动路线和角色音色。弱起、短连击、尾拍留空，答奏没有伴奏托底。
const REMIX := {
	"call": [[1,3,6], [1,2,3,5,6]],
	"echo": [[1,3,4,6], [1,2,3,4,6], [0,1,2,3,4,6,7]],
	"rest": [[1,4,7], [0,2,5,7]],
	"trio": [[0,1,4,6], [1,2,3,5,7], [0,1,2,4,5,6,7]],
	"boss": [[1,2,5,7], [0,1,2,4,5,7], [0,3,4,6], [0,2,3,4,6,7],
		[1,2,4,7], [0,1,2,4,6,7], [0,1,2,3,4,6,7], [5]]
}
const REMIX_SIDES := [[-1,1,-1],[1,-1,1,-1]]
const FACES := [0, 0, 1, 1, 2, 2, 2, 2]
const SIDES := [[-1, 1], [1, -1, 1]]
const TEMPO := {"call":96.0, "echo":96.0, "rest":96.0, "trio":96.0, "boss":120.0}
const GOLD := Color("#ffd679")
const COOL := Color("#7bffe5")
const HOT := Color("#ff536b")
const INK := Color("#39132c")
const RECOIL := 0.18
const RIPPLE := 0.34
const IVORY := Color("#fff6da")
const CORE := ["0110110","1231321","1233321","1223221","0122210","0012100","0001000"]
const FRAME_INK := Color("#0b1020")
const BRONZE := Color("#4f3524")
const BRASS := Color("#a87c43")
const BOSS_INK := Color("#140412")
const GILT := {
	"#": BOSS_INK, "-": Color("#54381e"), "+": Color("#b37d3a"),
	"*": Color("#f5cb75"), "@": Color("#fff4cf")
}
const RUBY := {
	"-": Color("#6e1432"), ":": Color("#b8254c"), "+": Color("#ff5a78"),
	"%": Color("#ff9090"), "*": Color("#ffe49a"), "@": Color.WHITE
}
const CRACK := {"#": BOSS_INK, "-": Color("#1c0c18"), ":": Color("#4a2538")}
# 拱与翼从中轴向外刻一侧，镜像配对。心室的分叉血管保持不对称。
const ARCH := [
	"#...................",
	"@#..................",
	"*#..................",
	"@*#.................",
	"*+#.................",
	"+-##................",
	"***+#...............",
	"++-+*##.............",
	"---+@**##....#......",
	"---+-+*@*##..*#.....",
	"---#--++*@*##@#.....",
	"+++#..#-+**@**+#....",
	"**+#...##-++*+-#....",
	"-+**+#...#--++-##...",
	"..#+**+#..#----+*#..",
	"...#-+**+#-+***+@#..",
	".....#-+*+-++-+*+#..",
	".......#-+*+--++-#..",
	".........#+**++-#...",
	"..........#-+*-#....",
	"...........#-+#.....",
	"............##......"
]
const ORGAN_WING := [
	".....................##.",
	"....................#@#.",
	"..................##*@#.",
	"...............###**@+#.",
	"............###**@@*+-#.",
	"..........##**@@*++-#-#.",
	".......###*@@*++-#*-#-#.",
	".....##**@*++-#*-#*-#-#.",
	"...##**@*+-#*-#*-#@-##..",
	".##**@*+-#-#*-#@-#*+#...",
	"#**@*+-#*#-#@-#*-#*+#...",
	"**+--#-#@#-#*-#*+#-#....",
	"+-#*-#-#*#-#*+#-###.....",
	"-#-*-#-#*+#-###+*#......",
	"#-#@-#-#-###+**+#.......",
	"+-#*-###**@@*+-#........",
	"*-#-#**@@*++-##.........",
	"@***@**++--##...........",
	"**++---####.............",
	"---####................."
]
const VENTRICLES := [
	".........###..###..........",
	"........#%+=#.#+=#..##.....",
	".....##.#%+=##%+=#.#%=#....",
	"....#%+##%+::%+:=##%+=#....",
	"....#=+%%+:%%+:::%++=#.....",
	".....#=++:%+:::::++=#####..",
	"...###=::%+:---::=#:++%%=#.",
	"..#=+++=#+:-%%%+-::=#++:=#.",
	".#=+%%++#=-%+::%+-::=#:=#..",
	".#+%@@%+:--+::::+-:%++##...",
	"#+%@%++:---:=##=:-:++%%+#..",
	"#%%++::--::=#--#=:--:+%%+#.",
	"#%+::-::++=#-**-#=++-:+%+#.",
	"#+::-:+%%+#-*@*-#=%++-:++#.",
	"#+:-:+%%+=#-*@**-#=++-:++#.",
	"#=:-:+%+=#-**@**-#=++-:+=#.",
	".#=-:++:=#-*@***-#=+:+-:=#.",
	".#=:-::+#--****-#=:+:++-#..",
	"..#=:-++#-***--#=+%++:+=#..",
	"...#=--=#-**-##=+%%+::=#...",
	"....#=:--#--#=:+%%+::=#....",
	".....#=:=###=+%%++::=#.....",
	"......#=::::+%++:::=#......",
	".......##=:+%+:::=##.......",
	".........#=:++::=#.........",
	"..........##=:=##..........",
	"............###............"
]
const BEZEL := [
	"....###....",
	"...#@*+#...",
	"..#*++--#..",
	".#*-----+#.",
	"#*+-----+*#",
	"#@+-----+*#",
	"#*+-----+-#",
	".#+-----+#.",
	"..#-+++-#..",
	"...#-**#...",
	"....###...."
]
const VALVE := [".***.","*@%++","%+++:","-++:-",".-:-."]
const SOCKET := [".-:#:",":-#--","-:#:-","--:#-",":#:-."]

@onready var room = get_parent()
@onready var music = get_node("/root/AudioManager")
@onready var fields: Dictionary = get_meta("fields")
@onready var boss: bool = fields.score == "boss"
@onready var size: Vector2 = get_meta("size")
@onready var rate: float = TEMPO[fields.score] / 96.0
var stage := 0
var line := 0
var retries := 0
var objection: Objection
var applause: Applause
var hits := 0
var broken := false
var started := false
var invited := false
var resting := false
var tap_left := 0.0
var time := 0.0
var last_slot := -1
var bar_offset := 0.0
var flash := 0.0
var accent := -1
var missing_heart := 0.0
var trio_feedback := ""
var trio_feedback_left := 0.0
var trio_early_beat := 0.0
var feedback_voice: AudioStreamPlayer
var trio_miss_voice: AudioStreamPlayer:
	get:
		return feedback_voice
var miss_kind := ""
var miss_offset_ms := 0.0
var clear_left := 0.0
var wave := -1.0
var wave_y := 0.0
var warning := 0.0
var failures := 0
var engaged := false
var cleared := false
var voices: Array[AudioStreamPlayer] = []
var guide: AudioStreamPlayer
var next_guide: AudioStreamWAV
var guide_queued := false
var sounded_at := -1.0
var farewell := -1.0
var remix := false
var replaying := false
var records := [0,0]
var stars := 0
var tight_hits := 0
var tight_streak := 0
var tight_voice: AudioStreamPlayer
var hit_arcs: Array[Dictionary] = []
var floor_y := 0
var drum_ui_y := 0
var singer_layer: Node2D
var drum_bounce := [0.0, 0.0, 0.0]
var drum_ripples: Array[Dictionary] = []
var replay_prompt := false
var prefer_side_b := false
var e_down := false
var last_side_b := false
var played := 0
var timing_left := 0.0
var offset_ms := 0.0
var wake := 0.0

func restore_scores(unlocked: Dictionary, room_id: String) -> void:
	for i in 2:
		records[i] = Recital.best(unlocked, room_id, fields.score, i == 1)

# 重演只复位乐师，不重载房间、改闸门或重新发奖。
func replay(side_b: bool) -> void:
	if not room.channels.has(fields.channel):
		return
	if objection:
		objection.next_round()
		objection.streak = 0
	if applause:
		applause.stop()
	replay_prompt = false
	hit_arcs.clear()
	drum_bounce.fill(0.0)
	drum_ripples.clear()
	tight_streak = 0
	tight_voice.stop()
	last_side_b = side_b
	remix = side_b
	replaying = true
	invited = false
	resting = false
	cleared = false
	started = false
	broken = false
	engaged = false
	line = 0
	stage = 0
	hits = 0
	retries = 0
	failures = 0
	played = 0
	tight_hits = 0
	stars = 0
	wake = 0.0
	_reset_feedback()
	farewell = -1.0
	wave = -1.0
	last_slot = -1
	flash = 0.0
	sounded_at = -1.0
	missing_heart = 0.0
	_clear_trio_feedback()
	guide.stop()
	guide_queued = false
	next_guide = _make_guide()
	set_physics_process(true)
	queue_redraw()

func stop_replay() -> void:
	if not replaying:
		return
	replaying = false
	cleared = true
	started = false
	remix = false
	tight_streak = 0
	tight_voice.stop()
	hit_arcs.clear()
	drum_bounce.fill(0.0)
	drum_ripples.clear()
	wave = -1
	_reset_feedback()
	guide.stop()
	music.set_listening(false)
	queue_redraw()

func chart() -> Array:
	return (REMIX if remix else SCORES)[fields.score]

func sides() -> Array:
	return (REMIX_SIDES if remix else SIDES)[line]

func _finish_grade() -> void:
	stars = 1 if failures > 0 else (3 if tight_hits*5 >= played*4 else 2)
	var index := int(remix)
	if stars > records[index]:
		records[index] = stars
		room._unlock_channel(Recital.grade_key(fields.score, remix, stars))


func _ready() -> void:
	if not boss:
		# 乐师下缘到地板有三格或五格，四像素台脚落在最近的实地上。
		floor_y = roundi(size.y * 0.5 + 44)
		var ground := INF
		for wall: Rect2 in room.grid.solids:
			if wall.position.x <= position.x and position.x < wall.end.x and wall.position.y >= position.y + floor_y:
				ground = minf(ground, wall.position.y)
		if is_finite(ground):
			floor_y = roundi(ground - position.y) - 4
		drum_ui_y = floor_y - 36
		singer_layer = Node2D.new()
		singer_layer.use_parent_material = true
		singer_layer.draw.connect(_draw_singers)
		add_child(singer_layer)
	if Objection.accepts(fields):
		objection = Objection.new()
		objection.position.y = 21 - size.y*0.5
		add_child(objection)
	elif Applause.accepts(fields):
		applause = Applause.new(STEP / rate)
		applause.position.y = 21 - size.y*0.5
		add_child(applause)
	z_index = 4
	var luminous := CanvasItemMaterial.new()
	luminous.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = luminous
	# 三种短促打击声。低频收尾和尖锐的双侧弹响留出不同频段。
	for i in 4:
		var voice := AudioStreamPlayer.new()
		voice.bus = &"HeartChamber"
		voice.stream = Instruments.note(fields.score,i,rate) if i<3 else make_hit(i,rate)
		voice.volume_db = -5.0 if i < 3 else -17.0
		add_child(voice)
		voices.append(voice)
		voice.pitch_scale = rate
		if i < 3:
			Instruments.overtone_ping(fields.score, i, rate)
	guide = AudioStreamPlayer.new()
	guide.pitch_scale = rate
	guide.bus = &"HeartChamber"
	tight_voice = AudioStreamPlayer.new()
	tight_voice.bus = &"HeartChamber"
	tight_voice.pitch_scale = rate
	tight_voice.volume_db = -11.0
	add_child(tight_voice)
	guide.volume_db = -5.0
	add_child(guide)
	next_guide = _make_guide()
	feedback_voice = AudioStreamPlayer.new()
	feedback_voice.bus = &"Feedback"
	add_child(feedback_voice)
	for kind in ["early", "late", "wrong_side", "clear", "shimmer", "breath"]:
		Instruments.feedback(kind)

func _reset_feedback() -> void:
	feedback_voice.stop()
	miss_kind = ""
	miss_offset_ms = 0.0
	timing_left = 0.0
	clear_left = 0.0

func _feedback(kind: String, db := -6.0) -> void:
	feedback_voice.volume_db = db
	feedback_voice.stream = make_trio_miss() if kind == "missed" else Instruments.feedback(kind)
	feedback_voice.play()

static func make_trio_miss() -> AudioStreamWAV:
	# 单次下滑的闷音。短起音和渐弱尾音避免听成两次击打。
	var clip := AudioStreamWAV.new()
	clip.mix_rate = MIX_RATE
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	var samples := roundi(clip.mix_rate * 0.18)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var phase := 0.0
	for i in samples:
		var t := float(i) / clip.mix_rate
		phase += TAU * (146.0 + 205.0 * exp(-t * 21.0)) / clip.mix_rate
		var envelope := minf(t * 200.0, 1.0) * exp(-t * 17.0) * (1.0 - smoothstep(0.13, 0.18, t))
		var tone := sin(phase) + 0.31 * sin(phase * 2.19)
		data.encode_s16(i * 2, roundi(22400.0 * envelope * tone))
	clip.data = data
	return clip

static func make_hit(index: int, playback_rate := 1.0) -> AudioStreamWAV:
	var clip := AudioStreamWAV.new()
	clip.mix_rate = MIX_RATE
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	var data := PackedByteArray()
	data.resize(8820)
	var frequency: float = [523.25, 784.0, 98.0, 1760.0][index] / playback_rate
	var phase := 0.0
	for i in 4410:
		var t := float(i) / clip.mix_rate
		phase += TAU * frequency * (1.0 + 1.7 * exp(-t * 130)) / clip.mix_rate
		var tick := sin(phase * 3.13) * exp(-t * 150.0)
		var tone := sin(phase) * exp(-t * (24 if index == 2 else 46))
		data.encode_s16(2 * i, roundi(21800 * (tone + 0.38 * tick) * minf(1, t * 1000)))
	clip.data = data
	return clip

# 延迟只用于伴奏，换算到原带采样后再相加，判拍与示范共用原始格点。
func _mix(data: PackedFloat32Array, slot: float, samples: PackedByteArray, gain: float, delay := 0.0) -> void:
	var start := roundi((PRE_ROLL + slot*STEP)*MIX_RATE) + roundi(delay*rate*MIX_RATE)
	for j in mini(samples.size() >> 1, data.size()-start):
		data[start+j] += samples.decode_s16(2*j)*(gain/32768.0)

static func _pcm(mix: PackedFloat32Array, gain := 0.68) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(mix.size()*2)
	for i in mix.size():
		var v := mix[i]*gain
		if absf(v) > 0.80:
			v = signf(v)*(0.80 + 0.10*tanh((absf(v)-0.80)/0.10))
		data.encode_s16(2*i,roundi(32767*v))
	return data

# 同一位置的旧音保留音色。新声部从空拍进入，下一轮必须把两层合起来打。
func _voice(index: int) -> int:
	if fields.score == "rest":
		return 0 if sides()[index] < 0 else 1
	if fields.score == "trio":
		return 2 if index == phrase().size() - 1 else index % 2
	if _coda():
		return 2
	if boss:
		var slot: int = phrase()[index]
		var first := FACES.find(stage)
		if slot in chart()[first]:
			return 0 if slot == chart()[first][0] else 2
		return 1 if slot in chart()[first + 1] else 0
	if remix:
		return 2 if index == phrase().size() - 1 else index % 2
	if fields.score == "echo" and line == 2:
		return [0, 1, 1, 2][index]
	return mini(index, 2)

func _silent(slot: int) -> bool:
	return fields.score == "trio" and slot == phrase().back()

func _coda() -> bool:
	return boss and line == FACES.size() - 1

func count_in_silence() -> bool:
	return _coda() and not cleared and started and time >= ANSWER - window() and retries < 2 and not broken

# 正反面都有示范与预备。反面与司祭静拍仍在答奏起点撤掉全部伴奏。
func _backbeat(slot: int) -> bool:
	return slot < 16 or (slot < 24 and not remix and (not _coda() or retries >= 2))

func _make_guide() -> AudioStreamWAV:
	var clip := AudioStreamWAV.new()
	clip.mix_rate = MIX_RATE
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	var mix := PackedFloat32Array()
	mix.resize(roundi((PRE_ROLL + REST) * MIX_RATE))
	var hat := Instruments.percussion(Instruments.Drum.HAT, rate)
	var open_hat := Instruments.percussion(Instruments.Drum.OPEN_HAT, rate) if fields.score == "rest" else null
	var locked: bool = fields.score == "trio" or boss
	var kick := Instruments.percussion(Instruments.Drum.KICK, rate)
	var snare := Instruments.percussion(Instruments.Drum.SNARE, rate)
	for slot in 24:
		var note := phrase().find(slot)
		var sound := note >= 0 and not (remix and _silent(slot))
		if sound:
			var voice := _voice(note)
			var source: AudioStreamWAV = voices[voice].stream
			# 木腔音头与底鼓同相时也要在输出增益之前留出峰值余量。
			var gain := 0.90 if Instruments.COLORS[fields.score][voice] == "wood" else 0.94
			_mix(mix, slot, source.data, 0.82 if _silent(slot) else gain)
		if not _backbeat(slot):
			continue
		var eighth := slot % 8
		# 示范与答奏都给目标音让位。预备小节保留完整鼓组和四次击棒。
		var target := (slot < 8 or slot >= 16) and phrase().has(eighth)
		var duck := 0.38 if target else 1.0
		if open_hat and eighth == 7:
			_mix(mix, slot, open_hat.data, 0.26 * duck, 0.006)
		else:
			_mix(mix, slot, hat.data, HAT_GAIN[eighth] * duck, 0.006 if eighth % 2 else 0.0)
		if eighth % 2:
			if eighth == 5 and (fields.score == "echo" or locked):
				_mix(mix, slot, kick.data, (0.20 if locked else 0.22) * duck)
			if eighth == 7 and (fields.score == "echo" or (locked and slot == 7)):
				_mix(mix, slot, snare.data, (0.18 if locked else 0.14) * duck, 0.009)
			continue
		if eighth % 4 == 0:
			_mix(mix, slot, kick.data, (0.50 if eighth == 0 else 0.38) * duck)
		else:
			_mix(mix, slot, snare.data, (0.40 if eighth == 2 else 0.42) * duck, 0.009)
		if slot >= 8 and slot < 16:
			var count := eighth >> 1
			var stick := Instruments.percussion(Instruments.Drum.STICK, rate, count)
			if count == 3:
				_mix(mix, slot, Instruments.percussion(Instruments.Drum.STICK, rate, 2).data, 0.21, -0.011)
			_mix(mix, slot, stick.data, STICK_GAIN[count])
	clip.data = _pcm(mix)
	return clip

func _correct_side() -> bool:
	if fields.score != "rest" or hits >= phrase().size():
		return true
	return (room.player.global_position.x - global_position.x) * sides()[hits] >= 8

func _on_note(at: float) -> bool:
	if hits >= phrase().size():
		return false
	return _correct_side() and absf(at - ANSWER - int(phrase()[hits]) * STEP) <= window()

func capture_press(ready_now: bool) -> float:
	var now: float = music.beat_clock() if DisplayServer.get_name() != "headless" else -1.0
	var at := time if now < 0.0 else fposmod(now - bar_offset, CYCLE)
	# 可立即发射时直接送出音头。命中、位移与开门仍由实际射击结算。
	sounded_at = -1.0
	if ready_now and started and not broken and _on_note(at) and (_in_position() if boss else _near_stage()):
		voices[_voice(hits)].play()
		sounded_at = at
	return at

func _play_guide(offset: float) -> void:
	# 提交新句时保留上一句剩余的底拍，直到下一句真正排入混音器。
	if guide.stream != next_guide:
		guide.stream = next_guide
	guide.play(offset)

func _queue_guide() -> void:
	if guide_queued or not engaged:
		return
	# 在下一个混音块对齐伴奏读头。此处不能使用扬声器端已扣延迟的判定时钟。
	var period := CYCLE if started or resting else BAR
	var remaining := period - fposmod(time, period)
	if remaining > PRE_ROLL * 0.75:
		return
	var cursor: float = music.music.get_playback_position()
	var lead := wrapf(bar_offset - cursor, -period * 0.5, period * 0.5)
	_play_guide(PRE_ROLL - lead)
	guide_queued = true

func phrase() -> Array:
	return chart()[line]

func window() -> float:
	# 以原曲时间判拍。密集八分音符相邻两窗之间仍有空隙。
	if remix:
		return rate * 0.082
	if fields.score == "call" and line == 0:
		return 0.19
	return 0.125 if boss else 0.145

# 场地取自乐师矩形，三个发亮的应答面与判定使用同一条线段。
func _perch() -> Rect2:
	var edge := size * 0.5
	match stage:
		1:
			return Rect2(-edge.x, -edge.y + 20, 0, size.y - 68)
		2:
			return Rect2(0, -edge.y, edge.x, 0)
	return Rect2(-edge.x, edge.y, size.x, 0)

func _in_position() -> bool:
	var player = room.player
	var center: Vector2 = player.body_rect().get_center() - global_position
	if not _perch().grow(10).has_point(center):
		return false
	match stage:
		1: return player.last_cling == Vector2.LEFT
		2: return player.last_cling == Vector2.UP
	return player.is_on_floor()

# 以乐师下缘为界，上层借道和远端的位移射击不参与听答。
func _near_stage() -> bool:
	var offset: Vector2 = room.player.body_rect().get_center() - global_position
	return absf(offset.x) <= 128 and offset.y >= size.y * 0.5 and offset.y <= size.y * 0.5 + 112

func _clear_trio_feedback() -> void:
	trio_feedback = ""
	trio_feedback_left = 0.0
	trio_early_beat = 0.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		e_down = GameKeys.held(KEY_E)

func _reserve_interaction(_source = null, _at = null) -> void:
	# 吃果、存档和一次性拉杆会在同一帧改变可交互目标。
	e_down = GameKeys.held(KEY_E)

func _check_replay(pressed: bool) -> void:
	var player = room.player
	var near := _near_stage()
	if boss:
		near = absf(player.global_position.x-global_position.x) <= 96 and player.is_on_floor()
	var available: bool = near and not get_tree().paused and not player.camera_pan_locked and player.interaction_target() == null
	# 必须在按下前已有提示，防止同帧吃掉橘子后又启动重演。
	var launch := available and replay_prompt and pressed
	if available != replay_prompt:
		replay_prompt = available
		queue_redraw()
		if available:
			var game := get_tree().current_scene
			prefer_side_b = false
			if game and "saved_unlocked_channels" in game and "temp_unlocked_channels" in game:
				var unlocked := Recital.unlocked(game.saved_unlocked_channels, "perm_maestro") \
					or Recital.unlocked(game.temp_unlocked_channels, "perm_maestro")
				prefer_side_b = unlocked and (records[1] < 3 or not last_side_b)
	if launch:
		replay(prefer_side_b)

func _physics_process(dt: float) -> void:
	if not is_instance_valid(room.player) or room.exiting:
		if engaged or started:
			music.set_listening(false)
		return
	tap_left = maxf(0.0, tap_left - dt)
	if clear_left > 0.0:
		clear_left = maxf(0.0, clear_left-dt)
		queue_redraw()
	var down := GameKeys.held(KEY_E)
	var pressed := down and not e_down
	e_down = down
	if not drum_ripples.is_empty():
		for i in drum_bounce.size():
			drum_bounce[i] = maxf(0.0, drum_bounce[i] - dt)
		for ripple in drum_ripples:
			ripple.age += dt
		while not drum_ripples.is_empty() and drum_ripples[0].age >= RIPPLE:
			drum_ripples.pop_front()
		queue_redraw()
	if not hit_arcs.is_empty():
		for arc in hit_arcs:
			arc.age += dt
		while not hit_arcs.is_empty() and hit_arcs[0].age >= 0.22:
			hit_arcs.pop_front()
		queue_redraw()
	if not replaying and room.channels.has(fields.channel):
		if farewell >= 0.0 and farewell < 2.3:
			farewell += dt
			queue_redraw()
			return
		if not cleared or started:
			if not room.player.orange_taken.is_connected(_reserve_interaction):
				room.player.orange_taken.connect(_reserve_interaction)
				room.player.altar_touched.connect(_reserve_interaction)
				for lever in room.by_kind.get("ToggleSwitch", []):
					if lever.has_method("can_interact"):
						lever.toggled.connect(_reserve_interaction)
			music.set_listening(false)
			guide.stop()
			started = false
			cleared = true
			queue_redraw()
		_check_replay(pressed)
		return
	if boss:
		_advance_wave(dt)
		engaged = _in_position()
		if engaged or wake > 0.0:
			wake = minf(1.0, wake + dt*2.8)
	else:
		var near := _near_stage()
		var available: bool = near and room.player.is_on_floor() and room.player.interaction_target() == null and not room.player.camera_pan_locked
		if not near:
			engaged = false
		elif replaying or (invited and pressed and available):
			engaged = true
		invited = available and not engaged
		if not engaged:
			resting = false
			if objection:
				objection.streak = 0
			started = false
			broken = false
			hits = 0
			if miss_kind != "" or clear_left > 0.0 or feedback_voice.playing:
				_reset_feedback()
			_clear_trio_feedback()
			missing_heart = 0.0
			tight_streak = 0
	if engaged or (boss and started):
		var backing_gain := 0.0
		if not remix and not (boss and stage > 0):
			backing_gain = lerpf(0.14,0.20,float(line)/maxf(1.0,chart().size()-1))
		music.set_listening(true,backing_gain)
	else:
		music.set_listening(false)
	timing_left = maxf(0.0, timing_left-dt)
	if not engaged and not started:
		if guide.playing:
			guide.stop()
		guide_queued = false
	flash = maxf(0, flash - dt)
	missing_heart = maxf(0, missing_heart - dt)
	trio_feedback_left = maxf(0, trio_feedback_left - dt)
	var now: float = music.beat_clock() if DisplayServer.get_name() != "headless" else -1.0
	var live := now >= 0.0
	if not live:
		now = fposmod(room.elapsed * rate, LOOP)
	time = fposmod(now - bar_offset, CYCLE)
	# 首次登台贴到下一条小节线。句间保留完整休息小节，换面后重新起拍。
	var bar := floori(time / BAR)
	if not started and not resting and engaged and bar > 0 and last_slot == bar * 8 - 1 and time < bar * BAR + STEP:
		bar_offset = fposmod(bar_offset + bar * BAR, CYCLE)
		time -= bar * BAR
	if live:
		_queue_guide()
	var slot := floori(time / STEP)
	# 错过最后一击就给反馈，不等下一次示范把漏拍盖掉。
	# 按键可能在本物理帧前已经到达，先让虾炮处理完缓冲再结算漏拍。
	if started and not broken and hits < phrase().size() and time > ANSWER + phrase()[hits] * STEP + window() and not room.player.has_pending_beat():
		_miss()
	if slot != last_slot:
		if slot == 0 and (last_slot != -1 or time < 0.06):
			if started and not broken and hits < phrase().size():
				_miss()
			if objection:
				objection.next_round()
			hits = 0
			sounded_at = -1.0
			broken = false
			started = engaged
			resting = false
			if started and not guide_queued:
				_play_guide(PRE_ROLL + time)
			guide_queued = false
			miss_kind = ""
			timing_left = 0.0
			# 只让体心红影跨句，上一句的时机提示到此为止。
			_clear_trio_feedback()
		last_slot = slot
		if slot == 24 and resting and not boss:
			clear_left = BAR
			if not feedback_voice.playing:
				_feedback("shimmer", -10.0)
		if slot == 30 and (resting or broken) and engaged:
			_feedback("breath", -8.0)
		if started and slot < 8 and slot in phrase():
			# 体心在 A 面只让低鼓回应光流，不触发歌者的强音表情。
			if not _silent(slot):
				_strike(phrase().find(slot), false)
			elif not remix:
				_drum_strike(2)
	queue_redraw()

func _strike(index: int, play_sound := true) -> void:
	accent = _voice(index)
	flash = 0.17
	if not boss:
		_drum_strike(accent)
	if play_sound:
		voices[accent].play()

# 站稳或吸附时让射击键直接敲响乐师，避免水平反冲把玩家推离舞台。
# 起跳后的位移炮和未入场时的探索射击走原物理路径。
func play_tap() -> bool:
	if not engaged or cleared or not (_in_position() if boss else room.player.is_on_floor() and _near_stage()):
		return false
	tap_left = 0.12
	if started and room.player.shot_clock >= ANSWER - window() and room.player.shot_clock < REST:
		reply()
	elif started and time >= BAR and time < ANSWER and not broken:
		var voice := 0
		if fields.score == "rest":
			voice = int(room.player.global_position.x >= global_position.x)
		elif fields.score == "trio":
			var dx: float = room.player.global_position.x - global_position.x
			voice = 2 if absf(dx) < 22 else int(dx > 0)
		voices[voice].play()
		if not boss:
			_drum_strike(voice)
		var target := _strike_target(voice)
		hit_arcs.append({"start":to_local(room.player.body_rect().get_center()), "end":target, "age":0.0, "tight":false})
	return true

func reply() -> void:
	if not started or cleared or (not replaying and room.channels.has(fields.channel)):
		return
	var at: float = room.player.shot_clock
	if at < 0.0:
		at = time
	if broken:
		# 超时后首个迟答只补充诊断，不重复计罚或延长后续连按的反馈。
		if at >= ANSWER and at < REST and not room.exiting and (_in_position() if boss else _near_stage()):
			if miss_kind == "missed":
				_diagnose("late", at)
				if trio_feedback == "missing":
					_trio_late()
			if objection:
				objection.miss(room.player.global_position.x < global_position.x)
		return
	if at < ANSWER - window() or at >= REST:
		return
	if not (_in_position() if boss else _near_stage()):
		return
	if not _on_note(at):
		_miss(true, at)
		return
	offset_ms = (at - ANSWER - int(phrase()[hits])*STEP) * 1000.0 / rate
	timing_left = 0.22
	played += 1
	var is_tight := absf(offset_ms) <= Recital.TIGHT*1000.0
	tight_streak = tight_streak + 1 if is_tight else 0
	if is_tight:
		tight_hits += 1
	_strike(hits, at != sounded_at)
	_hit_feedback(is_tight)
	sounded_at = -1.0
	hits += 1
	if hits < phrase().size():
		return
	if objection:
		objection.streak = 0
	if not boss:
		_feedback("clear")
		clear_left = BAR
	room.pixel_burst(room, position, COOL, -45.0)
	if line + 1 < chart().size():
		line += 1
		retries = 0
		hits = 0
		started = false
		resting = true
		guide_queued = false
		if boss and FACES[line] != stage:
			stage = FACES[line]
			resting = false
			guide.stop()
			engaged = false
			music.effect("jelly_fracture")
			_start_wave(true)
		next_guide = _make_guide()
		return
	cleared = true
	music.set_listening(false)
	wave = -1
	if not replaying:
		room._signal_gates(position, fields.channel, COOL)
		room._unlock_channel(fields.channel)
	replaying = false
	_finish_grade()
	if boss:
		# 破冠后不锁操作。隔一拍，两侧依次回声，最后从中央传回三心祭室缺失的低声。
		farewell = 0.0
		var response := AudioStreamWAV.new()
		response.mix_rate = MIX_RATE
		response.format = AudioStreamWAV.FORMAT_16_BITS
		var data := PackedFloat32Array()
		data.resize(roundi(BAR*MIX_RATE))
		for i in 3:
			_mix(data, 2 + i - PRE_ROLL/STEP, Choir.vowel([63,67,55][i], false, rate).data, 0.42)
		response.data = _pcm(data, 1.0)
		guide.stream = response
		guide.play()
	elif applause and stars == 3:
		applause.celebrate()

func _singer_offset(i: int, count: int) -> Vector2:
	var index: int = [0,2,1][i] if count == 3 else i
	var dx := (float(index) - (count-1)*0.5) * (36 if boss else (80 if fields.score == "rest" else 22))
	return Vector2(dx, -size.y*0.5 + (62 if boss else 21) + (5 if i == 2 else 0))

func _strike_target(voice: int) -> Vector2:
	if not boss:
		return _drum_head(_drum_index(voice))
	var count := mini(3, phrase().size())
	if voice >= count or _coda():
		return Vector2(0, 47-size.y*0.5)
	return _singer_offset(voice, count)

func _hit_feedback(tight: bool) -> void:
	if tight:
		tight_voice.stream = Instruments.overtone_ping(fields.score, accent, rate)
		tight_voice.play()
	var origin: Vector2 = room.player.body_rect().get_center()
	var game := get_tree().current_scene
	if game and game.has_method("shake_camera") and not room.player.camera_pan_locked:
		game.shake_camera(1.4 if tight else 0.6, 0.06 if tight else 0.04)
	var target := _strike_target(accent)
	hit_arcs.append({"start":to_local(origin), "end":target, "age":0.0, "tight":tight})
	var at := to_global(target)
	room.pixel_burst(room, room.to_local(at), GOLD if tight else COOL, -28.0 if tight else -18.0)
	var arteries := room.get_node_or_null("Act4ArteryFX")
	if arteries:
		arteries.trigger_resonance(origin, at, tight)
	queue_redraw()

func _draw_hits() -> void:
	for arc in hit_arcs:
		var u: float = arc.age / 0.22
		var head := minf(1.0, u*3.5)
		var tint := Color(GOLD if arc.tight else COOL, 1.0-u)
		var start: Vector2 = arc.start
		var finish: Vector2 = arc.end
		var steps := ceili(start.distance_to(finish)*0.5)+10
		for j in range(floori(u*steps), roundi(head*steps)+1):
			var t := float(j)/steps
			var p := start.lerp(finish,t) + Vector2.UP*roundf(48*t*(1.0-t))
			draw_rect(Rect2(p.round(),Vector2(2,2)),tint)
		var center := finish.round()
		var tip := start.lerp(finish,head) + Vector2.UP*roundf(48*head*(1.0-head))
		tip -= Vector2(0, roundf(maxf(0.0,u-0.3)*10))
		draw_rect(Rect2(tip.round()-Vector2(3,2),Vector2(7,5)),tint)
		draw_rect(Rect2(tip.round()-Vector2(2,1),Vector2(5,3)),Color(IVORY,1.0-u))
		if head >= 1.0:
			_dust(center,(u-0.28)/0.72,GOLD if arc.tight else COOL)
		if arc.tight:
			var arm := 2+roundi(8*(1.0-u))
			draw_rect(Rect2(center-Vector2(arm,0),Vector2(2*arm+1,1)),Color(COOL,1.0-u))
			draw_rect(Rect2(center-Vector2(0,arm),Vector2(1,2*arm+1)),Color(Color.WHITE,1.0-u))

func _trio_late() -> void:
	trio_feedback = "late"
	trio_feedback_left = TRIO_SCATTER_SECONDS

func _diagnose(kind: String, at: float) -> void:
	miss_kind = kind
	miss_offset_ms = 0.0 if kind == "missed" else (at - ANSWER - int(phrase()[hits])*STEP)*1000.0/rate
	timing_left = MISS_SECONDS
	_feedback(kind)

func _miss(from_shot := false, at := 0.0) -> void:
	tight_streak = 0
	broken = true
	var kind := "missed"
	if from_shot:
		kind = "early" if at < ANSWER + int(phrase()[hits])*STEP else "late"
		if not _correct_side():
			kind = "wrong_side"
	_diagnose(kind, at)
	failures += 1
	retries += 1
	if _coda() and retries == 2:
		next_guide = _make_guide()
	flash = 0.20
	accent = -1
	if fields.score == "trio":
		if hits == phrase().size() - 1:
			missing_heart = BAR / rate + 1.05
			var until_heart: float = ANSWER + phrase().back() * STEP - at
			if not from_shot:
				trio_feedback = "missing"
			elif until_heart > 0.0:
				trio_feedback = "early"
				trio_early_beat = maxf(0.0, at - ANSWER) / STEP
				trio_feedback_left = until_heart / rate + 0.18
			else:
				_trio_late()
	elif objection and (from_shot or hits > 0):
		objection.miss(room.player.global_position.x < global_position.x)
	if boss:
		_start_wave(false)

func _start_wave(transition: bool) -> void:
	wave = 0.0
	warning = 1.12 if transition else 0.78
	# 失拍时锁定当下高度，蓄亮后不追踪。可跳、攀爬或松手躲开。
	var feet: float = room.player.body_rect().end.y - global_position.y
	wave_y = size.y * 0.5 if transition else clampf(feet, -size.y * 0.5 + 15, size.y * 0.5)

func _wave_tip() -> Vector2:
	return Vector2(size.x * 0.5 - (wave - warning) * 176, wave_y)

func _advance_wave(dt: float) -> void:
	if wave < 0:
		return
	wave += dt
	if wave < warning:
		return
	var tip := _wave_tip()
	if tip.x < -size.x * 0.5:
		wave = -1
	elif Rect2(global_position + tip - Vector2(5,15), Vector2(10,15)).intersects(room.player.body_rect()):
		wave = -1
		if not replaying:
			room.player._hurt(1, "pulse", false)

func _heart(p: Vector2, scale_px: int, tint: Color, canvas: CanvasItem = null) -> void:
	if canvas == null:
		canvas = self
	var colors := [Color.TRANSPARENT, INK, tint.darkened(0.35), tint]
	for y in CORE.size():
		for x in 7:
			var v := int(CORE[y][x])
			if v:
				canvas.draw_rect(Rect2((p + Vector2(x-3,y-3) * scale_px).round(), Vector2.ONE * scale_px),colors[v])

# 静拍的输入宽限不提前打断第四声击棒和指挥动作。
func _visual_silence() -> bool:
	return time >= ANSWER and count_in_silence()

# 合并同色水平段。镜像时反转段的起点，所有边缘落在逻辑像素上。
func _inlay(rows: Array, palette: Dictionary, x: int, y: int, side := 1) -> void:
	for row in rows.size():
		var strip: String = rows[row]
		var col := 0
		while col < strip.length():
			var start := col
			var key: String = strip[col]
			col += 1
			while col < strip.length() and strip[col] == key:
				col += 1
			if key != ".":
				var left := start if side > 0 else 1-col
				draw_rect(Rect2(x+left,y+row,col-start,1),palette[key])

func _baton(side: int, joint: Vector2, angle: float, strike: float) -> void:
	var reach := Vector2(side*cos(angle),sin(angle))*15.0
	# 先封墨边再嵌象牙，避免斜杆的相邻像素互相盖掉高光。
	for layer in 2:
		for i in 16:
			var p := joint + (reach*(i/15.0)).round()
			if layer == 0:
				draw_rect(Rect2(p-Vector2.ONE,Vector2(3,4)),BOSS_INK)
			else:
				draw_rect(Rect2(p,Vector2(1,2)),GILT["+"])
				draw_rect(Rect2(p,Vector2.ONE),GILT["@"] if i > 4 else GILT["*"])
	var tip := joint + reach.round()
	var flare := 2 + roundi(3*strike)
	draw_rect(Rect2(tip-Vector2(flare,0),Vector2(flare*2+1,1)),GOLD)
	draw_rect(Rect2(tip-Vector2(0,flare),Vector2(1,flare*2+1)),COOL if time >= ANSWER else GOLD)
	draw_rect(Rect2(tip-Vector2.ONE,Vector2(3,3)),IVORY)
	draw_rect(Rect2(joint-Vector2(3,2),Vector2(7,5)),BOSS_INK)
	draw_rect(Rect2(joint-Vector2(2,3),Vector2(5,7)),BOSS_INK)
	draw_rect(Rect2(joint-Vector2(2,2),Vector2(5,5)),GILT["+"])
	draw_rect(Rect2(joint-Vector2(2,2),Vector2(4,2)),GILT["*"])
	draw_rect(Rect2(joint-Vector2.ONE,Vector2(3,3)),GILT["-"])
	draw_rect(Rect2(joint,Vector2.ONE),IVORY)

func _chimes(side: int, y: int, phase: float) -> void:
	for i in 3:
		var x := side*(10+i*4)
		var top := y+31-i*2
		var length := 13-i*3+roundi(sin(phase-i*0.7))
		var foot := top+length
		draw_rect(Rect2(x-1,top,3,length),BOSS_INK)
		draw_rect(Rect2(x,top,1,length),GILT["+"])
		draw_rect(Rect2(x-1,foot-5,3,5),GILT["-"])
		draw_rect(Rect2(x-1,foot-5,2,5),GILT["*"])
		draw_rect(Rect2(x-2,foot,5,1),GILT["+"])
		draw_rect(Rect2(x,foot+1,1,1),IVORY)
		for j in range(length+2):
			var curl := roundi(1.5*sin(phase-i+j*0.4))
			var width := 1 if j > length-2 else 2
			var left := x-side*(3+curl) - (width-1 if side < 0 else 0)
			draw_rect(Rect2(left,top+j,width,1),RUBY[":" if j < length else "-"])

func _crown(cy: float, blink: bool) -> void:
	var quiet := _visual_silence()
	var phase := 0.0 if quiet else time*TAU/(STEP*2.0)
	var unfurl := smoothstep(0.0,1.0,wake)
	var strike := 0.0 if quiet or accent < 0 else smoothstep(0.0,0.15,flash)
	var pulse := 0.0 if quiet else maxf(strike,pow(0.5+0.5*cos(phase),4.0))
	var y := roundi(cy)-49
	var tissue := {
		"#": BOSS_INK, "=": Color("#2c0920"), ":": Color("#6e1432"),
		"+": Color("#b8254c"), "%": Color("#f2556b"), "-": Color("#d9713e"),
		"*": Color("#ffcf74").lerp(Color("#fff5cc"),pulse), "@": Color("#fff5cc")
	}
	for side: int in [-1,1]:
		var lift := roundi(4*(1.0-unfurl)+1.5*sin(phase)+2*strike)
		_inlay(ORGAN_WING,GILT,side*9,y+12+lift,side)
		_chimes(side,y,phase*0.5)
		var angle := -1.12 + unfurl*(0.35+0.34*sin(phase)+0.78*strike)
		_baton(side,Vector2(side*23,y+24+lift),angle,strike)
	_inlay(VENTRICLES,tissue,-13,y+14-roundi(pulse))
	for side: int in [-1,1]:
		_inlay(ARCH,GILT,0,y,side)
	for i in 3:
		var x := (i-1)*13
		var socket_y := y + (9 if i == 1 else 14)
		_inlay(BEZEL,GILT,x-5,socket_y-5)
		if i < stage:
			_inlay(SOCKET,CRACK,x-2,socket_y-2)
		else:
			_inlay(VALVE,RUBY,x-2,socket_y-2)
			if blink and strike > 0.0:
				draw_rect(Rect2(x-2,socket_y-1,3,1),IVORY)
				draw_rect(Rect2(x-1,socket_y-2,1,3),Color.WHITE)

func _afterglow(cy: float) -> void:
	# 原来朝下的骨肋松开成两道花萼。回访时保留，缺席的第三颗心也亮起来。
	var t := 1.0 if farewell < 0 else smoothstep(0.0,1.2,farewell)
	for side in [-1,1]:
		for i in 17:
			var x: int = (13+i*3)*side
			var y := roundi(cy-19+(18+sin(i*0.20)*16)*t)
			draw_rect(Rect2(x-1,y,3,5),Color("#365066"))
			draw_rect(Rect2(x-1,y,3,1),COOL)
			if i%4 == 0:
				draw_rect(Rect2(x,y-6,1,6),Color("#609785"))
				draw_rect(Rect2(x-1,y-8,3,3),GOLD)
	if t >= 1.0:
		_frame(0,roundi(cy)-18,20,6)
		for i in 3:
			_facet((i-1)*12,roundi(cy)-18,3,COOL,IVORY)

func _timing(cy: float) -> void:
	if timing_left <= 0 or _visual_silence() or cleared or (not boss and not engaged):
		return
	var y := roundi(cy)+44 if boss else drum_ui_y-12
	if not boss and miss_kind == "":
		y += 16
	_frame(0,y,23,5)
	draw_rect(Rect2(-18,y,37,1),Color("#93859a"))
	for i in range(-18,19,6):
		draw_rect(Rect2(i,y-1,1,3),BRASS)
	draw_rect(Rect2(-1,y-2,3,5),COOL)
	var offset := offset_ms if miss_kind == "" else miss_offset_ms
	var x := clampi(roundi(offset*0.15),-18,18)
	var color := Color.WHITE if absf(offset) <= Recital.TIGHT*1000 else GOLD
	if miss_kind in ["early","late"]:
		color = Color("#ff984e")
	elif miss_kind == "wrong_side":
		color = IVORY
	elif miss_kind == "missed":
		color = HOT
	_facet(x,y,2,color,IVORY)

func _draw_perch() -> void:
	var strip := _perch()
	var tangent := strip.size.normalized()
	var inward: Vector2 = [Vector2.UP,Vector2.RIGHT,Vector2.DOWN][stage]
	var span := roundi(strip.size.length())
	var phase := 0.0 if _visual_silence() else time*TAU/BAR
	var lit := COOL if engaged else GOLD
	# 同一条连续的双像素琴轨沿地面、左壁、穹顶转向。光点始终飘向室内。
	var origin := strip.position.round() + (Vector2.UP*2 if stage == 0 else Vector2.ZERO)
	draw_rect(Rect2(origin, tangent*span + inward.abs()*2), COOL if engaged else Color("#c58b39"))
	draw_rect(Rect2(origin+inward*2, tangent*span+inward.abs()*4), Color(lit,0.22 if engaged else 0.10))
	for i in range(0,span,4):
		var u := i*TAU/48.0 - phase
		var p := origin + tangent*i + inward*(1+roundi(sin(u)))
		var segment := tangent*mini(4,span-i) + inward.abs()*2
		var tint := lit.lerp(IVORY,0.5) if i%8 == 0 else lit
		draw_rect(Rect2(p,segment), Color(tint,0.72+0.26*cos(u)))
	for i in range(6,span-2,20):
		var rise := fposmod(phase/TAU + i*0.037,1.0)
		var p := origin + tangent*i + inward*roundi(3+rise*8)
		draw_rect(Rect2(p,Vector2(2,2)),Color(lit,sin(PI*rise)))
	if wave < 0:
		return
	if wave < warning:
		var wide := roundf(size.x * wave / warning)
		var edge := roundi(size.x*0.5)
		draw_rect(Rect2(-edge, roundf(wave_y)-2, roundi(size.x),2),HOT)
		draw_rect(Rect2(edge-wide,roundf(wave_y)-3,wide,2),GOLD)
		for i in range(0, int(size.x), 8):
			draw_rect(Rect2(i-edge,roundf(wave_y)-14,3,1), HOT)
	else:
		var tip := _wave_tip().round()
		for i in 5:
			var h := 15 - absi(i-2)*3
			draw_rect(Rect2(tip+Vector2(i*2-5,-h),Vector2(2,h)),HOT if i else GOLD)

func _draw_trio(cy: float, beat: float, tint: Color) -> void:
	# 先后出发、同时抵达。两束光的末端落在体心下缘。
	for i in 2:
		var start: float = phrase()[phrase().size() - 3 + i]
		var u := clampf((beat-start) / (phrase().back()-start), 0.0, 1.0)
		for k in 11:
			var point := Vector2((2*i-1) * (22-2*k),cy+8+mini(k,4))
			var color := tint if k <= u*10 and beat >= start else INK
			if u > 0.0 and k == roundi(u*10):
				color = Color.WHITE
			draw_rect(Rect2(point,Vector2(2,2)),color)
	if missing_heart > 0.0:
		for side in [-1,1]:
			_heart(Vector2(side*22,cy-13),1,COOL)
		_heart(Vector2(0,cy-13),1,HOT)

func _draw_trio_timing(cy: float) -> void:
	if trio_feedback_left <= 0.0:
		return
	if trio_feedback == "early":
		# 把按下瞬间的光头沿原轨迹下沿钉住，原光流继续向中间汇合。
		for i in 2:
			var start: float = phrase()[phrase().size() - 3 + i]
			var progress := clampf((trio_early_beat - start) / (phrase().back() - start), 0.0, 1.0)
			var k := roundi(progress * 10.0)
			var p := Vector2((2*i-1)*(22-2*k), cy+11+mini(k,4))
			draw_rect(Rect2(p-Vector2.ONE, Vector2(5,5)), INK)
			draw_rect(Rect2(p, Vector2(3,3)), Color.WHITE)
	elif trio_feedback == "late":
		var u := 1.0 - trio_feedback_left / TRIO_SCATTER_SECONDS
		# 散光离开原光流，避开下方八分音符。深边使白芯在红影上仍可辨认。
		var radius := 3 + roundi(33.0 * (1.0 - (1.0-u)*(1.0-u)))
		for side in [-1, 1]:
			var p := Vector2(side * radius, cy + 14)
			var center := Color.WHITE.lerp(HOT, smoothstep(0.65, 1.0, u))
			draw_rect(Rect2(p - Vector2(3,2), Vector2(7,5)), INK)
			draw_rect(Rect2(p - Vector2(2,1), Vector2(5,3)), center)
			for j in [-1, 1]:
				var tail := p + Vector2(-side*5, j * roundi(4.0*u + 1.0))
				draw_rect(Rect2(tail - Vector2.ONE, Vector2(3,2)), GOLD.lerp(HOT, u))

func _drum_index(voice: int) -> int:
	return voice if fields.score in ["rest", "trio"] else 0

func _drum_head(i: int) -> Vector2:
	if fields.score == "rest":
		return Vector2(-52 if i == 0 else 52, floor_y-22)
	if fields.score == "trio":
		return Vector2([-44,44,0][i], floor_y-[16,14,21][i])
	return Vector2(0, floor_y-16)

func _drum_strike(voice: int) -> void:
	var i := _drum_index(voice)
	drum_bounce[i] = RECOIL
	drum_ripples.append({"center":_drum_head(i), "age":0.0, "index":i})

func _draw_drum(i: int, half: int) -> void:
	var head := _drum_head(i)
	var x := int(head.x)
	var bounce: float = drum_bounce[i] / RECOIL
	# 压下四像素，回弹越过原位一像素，最后落稳。
	var squash := 4.0*smoothstep(0.48,0.90,bounce)
	var rebound := smoothstep(0.0,0.32,bounce)*(1.0-smoothstep(0.32,0.55,bounce))
	var y := int(head.y) - 2 + roundi(squash-rebound)
	var brass := Color("#cdf4ff") if i == 1 else GOLD
	var skin: Color = [Color("#ff9266"), COOL, HOT][i]
	var lacquer: Color = [Color("#a13c46"), Color("#285383"), Color("#842454")][i]
	var shadow := FRAME_INK
	var light := smoothstep(0.32,0.8,bounce)
	if _correcting_side() and i == _voice(hits):
		light = _correction_pulse()
		brass = brass.lerp(IVORY,light)
		lacquer = lacquer.lerp(GOLD,0.82*light)
	# 漆壳上沿受鼓皮投影，左肩窄反光，右侧逐层没入深靛。
	var depth := floor_y - y
	draw_rect(Rect2(x-half+1,floor_y,2*half-2,4),shadow)
	draw_rect(Rect2(x-half+3,floor_y+1,2*half-6,2),BRONZE)
	draw_rect(Rect2(x-half+5,floor_y+1,2*half-10,1),BRASS)
	for row in range(4,depth):
		var w := half - 2 - roundi(3.0*(row-4)/(depth-4))
		var face := lacquer.darkened(0.36) if row < 10 else lacquer
		draw_rect(Rect2(x-w,y+row,2*w,1),shadow)
		draw_rect(Rect2(x-w+1,y+row,2*w-2,1),face.darkened(0.58))
		draw_rect(Rect2(x-w+3,y+row,2*w-8,1),face.darkened(0.27))
		draw_rect(Rect2(x-w+5,y+row,2*w-13,1),face)
		draw_rect(Rect2(x-w+6,y+row,2,1),face.lerp(skin,0.38))
	for side: int in [-1,1]:
		var lug := x + side*(half-5)
		for k in range(7,depth-2):
			var t := float(k-7)/maxi(1,depth-10)
			var lace: int = lug - side*roundi(t*3)
			draw_rect(Rect2(lace-1,y+k,2,1),brass.darkened(0.25))
			if half >= 20 and fields.score != "rest":
				var dx := roundi((half-13)*sin(t*PI*0.5))
				draw_rect(Rect2(lug-side*(2+dx),y+k,2,1),BRONZE)
				draw_rect(Rect2(lug-side*(2+dx),y+k,1,1),brass)
		if fields.score == "rest":
			# 骨肋与铜箍随鼓皮压缩，刻槽留暗，避开中央拍点。
			for offset in [10, 15, 20]:
				var rib: int = x + side*offset
				var h := depth-11
				draw_rect(Rect2(rib-2,y+8,4,h),shadow)
				draw_rect(Rect2(rib-1,y+8,2,h),Color("#99713f"))
				draw_rect(Rect2(rib-1,y+9,1,h-2),IVORY)
				draw_rect(Rect2(rib-1,y+8,2,2),brass)
				draw_rect(Rect2(rib-1,floor_y-5,2,2),brass)
		draw_rect(Rect2(lug-side*3-2,floor_y-4,4,2),brass)
	draw_rect(Rect2(x-half+5,floor_y-3,2*half-10,2),brass.darkened(0.24))
	draw_rect(Rect2(x-half+9,floor_y-2,2*half-18,2),brass)
	var mid := y + roundi((depth+5)*0.5)
	var jewel := skin.lerp(IVORY,0.22+0.78*light)
	if depth < 17:
		# 短鼓压到底时只露出横向的金镶边与珠心。
		draw_rect(Rect2(x-4,mid-1,8,3),shadow)
		draw_rect(Rect2(x-3,mid-1,6,2),brass)
		draw_rect(Rect2(x-2,mid-1,4,1),jewel)
	else:
		var radius := mini(5 if fields.score == "rest" else 3, floor_y-3-mid)
		_facet(x,mid,radius+1,BRASS,brass)
		_facet(x,mid,radius-1,jewel,IVORY)
	# 弧形鼓面、内圈反光与双层包边。
	for row in 8:
		var inset: int = [9,4,1,0,0,1,4,9][row]
		var w := half - inset
		draw_rect(Rect2(x-w,y+row,2*w,1),shadow)
		if row > 0 and row < 7:
			draw_rect(Rect2(x-w+1,y+row,2*w-2,1),BRONZE)
			draw_rect(Rect2(x-w+2,y+row,2*w-4,1),brass if row < 5 else BRASS)
	for row in 4:
		var w := half - (9 if row == 0 or row == 3 else 4)
		draw_rect(Rect2(x-w,y+1+row,2*w,1),skin.lerp(IVORY,light).darkened(0.22))
	draw_rect(Rect2(x-half+7,y+2,2*half-14,2),skin.lerp(IVORY,0.32+0.68*light))
	draw_rect(Rect2(x-half+10,y+2,half-8,1),IVORY)
	draw_rect(Rect2(x-half+8,y+5,2*half-16,1),brass)
	for side: int in [-1,1]:
		for inset in [5,half-6]:
			var stud: int = x + side*(half-inset)
			draw_rect(Rect2(stud-2,y+5,4,4),shadow)
			draw_rect(Rect2(stud-1,y+5,2,3),BRASS)
			draw_rect(Rect2(stud-1,y+5,2,2),GILT["*"])
			draw_rect(Rect2(stud-1,y+5,1,1),IVORY)

# 用原有命中弧和鼓面波纹的寿命驱动星尘，不另开计时器。
func _dust(center: Vector2, u: float, tint: Color) -> void:
	for k in 12:
		var ray := Vector2.from_angle(-PI*(k+1)/13.0)
		var p := center + ray*(4+u*(18+4*(k%4))) + Vector2.DOWN*(10*u*u)
		var shine := 0.5+0.5*sin(k*2.4+TAU*2*u)
		var light := Color(tint.lerp(IVORY,shine),(1.0-u)*(0.45+0.55*shine))
		draw_rect(Rect2(p.round(),Vector2.ONE),light)
		if shine > 0.78:
			draw_rect(Rect2(p.round()-Vector2.UP,Vector2.ONE),light)
			draw_rect(Rect2(p.round()+Vector2.UP,Vector2.ONE),light)
			draw_rect(Rect2(p.round()-Vector2.RIGHT,Vector2(3,1)),light)

func _draw_drums() -> void:
	match fields.score:
		"rest":
			draw_rect(Rect2(-7,floor_y-18,14,22),Color(IVORY,0.10))
			draw_rect(Rect2(-3,floor_y-16,6,20),Color(GOLD,0.35))
			draw_rect(Rect2(-1,floor_y-15,2,19),IVORY)
			for i in 2:
				var x := -112 if i == 0 else 8
				var tint := GOLD if i == 0 else COOL
				draw_rect(Rect2(x,floor_y,104,4),INK)
				draw_rect(Rect2(x,floor_y,104,2),tint.darkened(0.38))
				_draw_drum(i,30)
		"trio":
			_draw_drum(0,17)
			_draw_drum(1,15)
			_draw_drum(2,22)
		_:
			_draw_drum(0,22)
	for ripple in drum_ripples:
		var u: float = ripple.age / RIPPLE
		var p: Vector2 = ripple.center
		var tint := Color(COOL if ripple.index == 1 else GOLD, 1.0-u)
		var r := 5 + roundi(24*u)
		Instruments.ring(self,p,r,2,tint)
		Instruments.ring(self,p,r-4,1,Color(IVORY,1.0-u))
		_dust(p,u,COOL if ripple.index == 1 else GOLD)

func _correcting_side() -> bool:
	return miss_kind == "wrong_side" and timing_left > 0.0

func _correction_pulse() -> float:
	return pow(sin(TAU*timing_left/MISS_SECONDS),2.0)

func _draw_rest() -> void:
	# 示范音落下后稍留一瞬，回奏只在命中后换边。
	var index := hits
	var clock := time - ANSWER
	if time < BAR:
		clock = time
		while index < phrase().size() and clock > phrase()[index]*STEP+0.12:
			index += 1
	var active := index < phrase().size() and (not broken or _correcting_side())
	for i in 2:
		var p := _drum_head(i)
		var tint := GOLD if i == 0 else COOL
		var selected := active and i == _voice(index)
		if selected:
			var until: float = phrase()[index]*STEP - clock
			var approach := clampf(until/(STEP*2),0.0,1.0)
			var intensity := _correction_pulse() if broken else 1.0-approach*0.5
			if broken:
				tint = GOLD.lerp(IVORY,intensity)
			var x := -112 if i == 0 else 8
			draw_rect(Rect2(x,floor_y,104,2),tint)
			draw_rect(Rect2(x,floor_y-3,104,3),Color(tint,0.28))
			for row in 14:
				var w := 18+row
				draw_rect(Rect2(p.x-w,p.y-28+2*row,w*2,2),Color(tint,(0.06+row*0.018)*intensity))
			var radius := 5+roundi(14*approach)
			Instruments.ring(self,p,radius,2,tint)
			Instruments.ring(self,p,radius-2,1,IVORY)
		var guide_side := selected and time >= BAR and not _correct_side()
		var center := int(p.x)+(-5 if i == 0 else 5)
		var y := drum_ui_y-12
		_frame(center,y,8,7)
		var arrow := Vector2(center-5,y-5)
		Keycaps.draw_glyph(self,arrow,"LEFT" if i == 0 else "RIGHT",2,tint if selected else tint.darkened(0.52))
		if guide_side:
			_facet(center,y+10,2,tint,IVORY)

# 铜框的两端缩进一格，给铆钉和反光留出像素。
func _frame(x: int, y: int, half: int, h: int, stone := Color("#10152e")) -> void:
	draw_rect(Rect2(x-half,y-h,2*half+1,2*h+1),FRAME_INK)
	draw_rect(Rect2(x-half+1,y-h+1,2*half-1,2*h-1),BRONZE)
	draw_rect(Rect2(x-half+2,y-h+2,2*half-3,2*h-3),stone)
	for side: int in [-1,1]:
		draw_rect(Rect2(x-half+2,y+side*(h-1),2*half-3,1),BRASS)
		var pin := x+side*half
		draw_rect(Rect2(pin-2,y-h+2,5,2*h-3),FRAME_INK)
		draw_rect(Rect2(pin-1,y-h+2,3,2*h-4),BRONZE)
		draw_rect(Rect2(pin-1,y-h+2,2,2*h-5),BRASS)
		draw_rect(Rect2(pin-1,y-1,3,3),BRONZE)
		draw_rect(Rect2(pin-1,y-1,2,2),GILT["*"])
		draw_rect(Rect2(pin-1,y-1,1,1),IVORY)
		for edge: int in [-1,1]:
			draw_rect(Rect2(pin-side*3-1,y+edge*(h-1),3,1),GILT["*"])

func _facet(x: int, y: int, radius: int, tint: Color, light: Color) -> void:
	for row in range(-radius,radius+1):
		var w := radius-absi(row)
		draw_rect(Rect2(x-w-1,y+row,2*w+3,1),FRAME_INK)
		draw_rect(Rect2(x-w,y+row,2*w+1,1),tint.darkened(0.43))
		draw_rect(Rect2(x-w,y+row,w+1,1),light if row < 0 else tint)
		if w > 0:
			draw_rect(Rect2(x,y+row,w,1),tint if row < 0 else light)
	draw_rect(Rect2(x-1,y-1,1,1),light)

func _score_rail() -> void:
	var total := chart().size()
	var half_span := 5*(total-1) + (4 if boss else 0)
	var y := roundi(size.y*0.5)-14 if boss else drum_ui_y-30
	if boss:
		# 司祭没有鼓台。立柱固定在原始地面，换到墙面与穹顶时不跟着翻转。
		for side: int in [-1,1]:
			var leg := side*(half_span+4)
			draw_rect(Rect2(leg-2,y+4,5,10),FRAME_INK)
			draw_rect(Rect2(leg-1,y+4,3,9),BRONZE)
			draw_rect(Rect2(leg-1,y+5,1,7),BRASS)
			draw_rect(Rect2(leg-3,y+11,7,2),BRASS)
			draw_rect(Rect2(leg-4,y+13,9,1),BRONZE)
	_frame(0,y,half_span+7,6,Color("#140a18") if boss else Color("#121631"))
	var pulse := 0.0 if _visual_silence() else 0.5+0.5*cos(time*TAU/(2*STEP))
	var x := -half_span
	for n in total:
		if boss and n > 0 and FACES[n] != FACES[n-1]:
			draw_rect(Rect2(x-3,y-3,1,7),BRASS)
			x += 4
		if n < line:
			_facet(x,y,3,GOLD,IVORY)
		elif n == line:
			var glint := Color("#fca1fc") if remix else GOLD
			draw_rect(Rect2(x-4,y-2,9,5),Color(COOL,0.12+0.16*pulse))
			_facet(x,y,3,COOL,COOL.lerp(IVORY,pulse))
			for side: int in [-1,1]:
				draw_rect(Rect2(x-1,y+side*4,3,1),glint)
			draw_rect(Rect2(x-1,y-1,1,1),Color.WHITE)
		else:
			_facet(x,y,3,Color("#593040"),Color("#91614b"))
		x += 10

# 听奏、入场、击鼓与重演均以象形纹样示意，按下时槌头落在鼓面上。
func _prompt(x: int, y: int, glyph: String, tint: Color, pressed := false) -> void:
	_frame(x,y,9,8)
	if glyph == "strike":
		var drop := 2 if pressed else 0
		draw_rect(Rect2(x-5,y+3,11,2),BRASS)
		draw_rect(Rect2(x-4,y+3,9,1),tint)
		for i in 6:
			draw_rect(Rect2(x+i-1,y-i+drop,2,1),IVORY)
		draw_rect(Rect2(x-4,y-3+drop,4,4),tint)
		draw_rect(Rect2(x-3,y-3+drop,2,1),IVORY)
		if pressed:
			draw_rect(Rect2(x-5,y+2,10,1),IVORY)
	else:
		Keycaps.draw_glyph(self,Vector2(x-4,y-5),glyph,2,tint)

func _draw_count_in(cy: float) -> void:
	var progress := (time-BAR)/(2*STEP)
	var beat := floori(progress)
	var phase := progress-beat
	var y := roundi(cy)+44 if boss else drum_ui_y-12
	var spacing := 16 if boss else 20
	_frame(0,y,2*spacing+1,7)
	for k in 4:
		var x := (k*2-3)*(spacing >> 1)
		var tint := IVORY if k == beat else (GOLD if k < beat else Color("#784053"))
		# 四扇尖拱音窗，亮起时由两侧短管衬出中间的长管。
		draw_rect(Rect2(x-6,y+3,13,1),BRASS)
		for pipe: int in [-1,0,1]:
			var left := x+pipe*4-1
			var top := y-4+absi(pipe)*2
			draw_rect(Rect2(left,top+1,3,y+2-top),tint.darkened(0.42))
			draw_rect(Rect2(left,top+1,2,y+1-top),tint)
			draw_rect(Rect2(left+1,top,1,2),tint.lerp(IVORY,0.38))
		if k == beat:
			Instruments.ring(self,Vector2(x,y),6+roundi(7*phase),1,Color(GOLD,1.0-phase))

func cue_beat() -> float:
	if not started or (time < ANSWER and time >= BAR) or time >= REST:
		return 0.0
	return fposmod(time, BAR) / STEP

func _draw() -> void:
	if not is_node_ready():
		return
	if not boss:
		var focus := smoothstep(BAR,ANSWER,time)
		singer_layer.self_modulate.a = 1.0-0.60*focus
		singer_layer.queue_redraw()
		if started and not broken and time >= BAR and time < ANSWER:
			_draw_transfer()
		_draw_drums()
		if clear_left > 0.0:
			_draw_clear_wave()
		elif (resting or broken) and time >= CYCLE-2*STEP:
			_draw_upbeat()
	_draw_stage()
	_draw_hits()
	_timing(roundf(-size.y*0.5)+62)

func _draw_transfer() -> void:
	var count := 2 if fields.score == "rest" else mini(3,phrase().size())
	var voice := _voice(0)
	var seat := _singer_offset(mini(voice,count-1),count)
	var head := _drum_head(_drum_index(voice))
	var phase := fposmod((time-BAR)/(2*STEP),1.0)
	var tint := GOLD.lerp(COOL,(time-BAR)/BAR)
	for i in 9:
		var u := clampf(phase*1.24-i*0.03,0.0,1.0)
		var p := seat.lerp(head,u)
		p.x += 45.0*sin(PI*u)*(-1 if head.x < 0 else 1)
		var w := 3 if i < 3 else 1
		draw_rect(Rect2(p.round()-Vector2(w,1),Vector2(2*w+1,3)),Color(tint,1.0-i*0.10))
	Instruments.ring(self,head,5+roundi(14*phase),2,Color(tint,smoothstep(0.55,0.90,phase)))

func _draw_clear_wave() -> void:
	var u := 1.0-clear_left/BAR
	for side in [-1,1]:
		for x in range(0,112,4):
			var d := absf(x-132.0*u)
			if d > 25.0:
				continue
			var glow := 1.0-d/25.0
			var p := Vector2(side*(x+2)-2,floor_y-5-roundi(6*glow))
			draw_rect(Rect2(p-Vector2(0,2),Vector2(4,6)),Color(COOL,0.34*glow))
			draw_rect(Rect2(p,Vector2(4,2)),Color(GOLD.lerp(IVORY,glow),glow))
	if not cleared and time >= CYCLE-2*STEP:
		_draw_upbeat()

func _draw_upbeat() -> void:
	var u := (time-CYCLE+2*STEP)/(2*STEP)
	var head := _drum_head(_drum_index(_voice(0)))
	Instruments.ring(self,head,roundi(26-21*u),2,Color(GOLD,0.4+0.6*u))

func _draw_stage() -> void:
	var cy := roundi(-size.y * 0.5) + (62 if boss else 21)
	if cleared:
		if boss:
			_afterglow(cy)
		var rating: int = stars if stars > 0 else maxi(records[0],records[1])
		if rating > 0:
			_frame(0,cy+17,16,5)
			Recital.draw_stars(self,Vector2(-12,cy+14),rating,GOLD)
		if replay_prompt:
			_prompt(0,cy+32,"RESET",Color("#dda5f5") if prefer_side_b else COOL)
			if prefer_side_b:
				_facet(0,cy+32,2,COOL,IVORY)
		if boss and farewell >= 0.0 and farewell < 2.3:
			for i in 3:
				var dt := farewell - (2+i)*STEP/rate
				var pos := Vector2([-36,36,0][i],cy)
				var active := dt >= 0 and dt < 1.04/rate
				Choir.singer(self,pos,COOL if dt >= 0 else INK,active,float(active))
			return
		if fields.score == "trio":
			for side in [-1,1]:
				_heart(Vector2(22*side,cy), 1, COOL)
			_heart(Vector2(0,cy+5), 2, COOL)
		else:
			Choir.singer(self,Vector2(0,cy),COOL,false,0.0)
		return
	_score_rail()
	if invited:
		_prompt(0,drum_ui_y-12,"PLAY",GOLD)
	if not boss and not engaged:
		Choir.singer(self, Vector2(0,cy), GOLD, false, 0.0)
		return
	var vis_responding := started and time >= ANSWER and time < REST
	var vis_preparing := started and time >= BAR and time < ANSWER
	var tint := COOL if vis_responding else GOLD
	if broken:
		tint = HOT
	var beat := cue_beat()
	var blink := flash > 0.08
	if boss:
		_crown(cy,blink)
		_draw_perch()
	if resting or (started and time >= REST):
		Choir.singer(self,Vector2(0,cy),HOT if broken else COOL,false,0.0)
		return
	if not started:
		if not boss:
			Choir.singer(self,Vector2(0,cy),GOLD,false,0.0)
		return
	if fields.score == "rest":
		_draw_rest()
	if fields.score == "trio":
		_draw_trio(drum_ui_y-40 if vis_responding else cy,beat,tint)
	if vis_preparing:
		_draw_count_in(cy)
	var prompt_x := 83 if fields.score == "rest" else 59
	var prompt_y := cy+24 if boss else drum_ui_y-12
	if (vis_preparing or vis_responding) and not _visual_silence() and not broken and _correct_side():
		var due := (vis_responding and hits < phrase().size() and _correct_side()
			and absf(time - ANSWER - int(phrase()[hits]) * STEP) <= 0.065)
		_prompt(prompt_x,prompt_y,"strike",IVORY if due else tint,tap_left > 0 or due)
	elif started and time < BAR:
		_prompt(prompt_x,prompt_y,"SPK",GOLD)
	if boss:
		_draw_singers()
	if fields.score == "trio":
		_draw_trio_timing(drum_ui_y-40)
	if _visual_silence():
		return
	# 八个骨珠从左到右。金色示范，青色留给玩家补音。错拍只重唱这一句。
	# 每两格共用一个预备块。错拍时同一行让给偏移刻度，避免视线上下跳。
	if not boss and broken and timing_left > 0.0:
		return
	var bar_y := cy+18 if boss else drum_ui_y-16
	var cursor := fposmod(time,BAR)/STEP
	if boss or not vis_preparing:
		_frame(0,bar_y+6,43,8)
	for i in 8:
		var note := phrase().find(i)
		var done := vis_responding and note >= 0 and note < hits
		# 主线保留谱面。B 面仍考记忆。
		var show_score: bool = not remix or retries >= 2 or (not vis_responding and started and beat >= i)
		var mark: bool = done or (note >= 0 and show_score and (not remix or not _silent(i) or vis_preparing or vis_responding))
		if not boss and vis_preparing:
			draw_rect(Rect2(-38+i*10,bar_y+11,7,2),GOLD if mark else INK)
			continue
		if fields.score == "rest" and mark:
			Keycaps.draw_glyph(self, Vector2(-37+i*10,bar_y-6),"LEFT" if sides()[note] < 0 else "RIGHT",1,tint)
		var height := 6 if mark else (3 if i%2 == 0 else 2)
		var x := -35+i*10
		var color := IVORY if done else (tint if mark else Color("#815367"))
		draw_rect(Rect2(x-4,bar_y,9,9),FRAME_INK)
		if i % 2 == 0:
			var downbeat := Color.WHITE if absf(cursor - i) < 0.32 else tint.darkened(0.42)
			draw_rect(Rect2(x-3,bar_y+11,7,2),downbeat)
		var top := bar_y+8-height
		draw_rect(Rect2(x-3,top+1,7,height-1),color.darkened(0.42))
		draw_rect(Rect2(x-2,top,5,height-1),color)
		if mark:
			draw_rect(Rect2(x-1,top-1,3,1),color)
			draw_rect(Rect2(x,top-2,1,2),IVORY)
			draw_rect(Rect2(x-2,top+1,1,3),IVORY)
			draw_rect(Rect2(x,top+2,2,3),color.darkened(0.36))
	if started and not vis_preparing:
		draw_rect(Rect2(-39 + roundi(beat * 10),bar_y+9,8,2),tint)

func _draw_singers() -> void:
	if cleared or resting or not started or time >= REST or (not boss and not engaged):
		return
	var canvas: CanvasItem = self if boss else singer_layer
	var beat := cue_beat()
	var blink := flash > 0.08
	var tint := COOL if time >= ANSWER else GOLD
	if broken:
		tint = HOT
	var count := 2 if fields.score == "rest" else mini(3,phrase().size())
	var singers := 0 if objection and objection.visible else count
	for i in singers:
		var seat := _singer_offset(i,count)
		var large := blink and (i == accent or _coda())
		if large:
			seat.y -= roundf(3.0 * flash / 0.17)
		if not boss and time < BAR:
			Instruments.ring(canvas,seat,12+int(large)*2,4,Color(GOLD,0.24 if large else 0.12))
		var color := IVORY if large else tint
		if fields.score == "trio" and i == 2:
			large = large or absf(beat - phrase().back()) < 0.30
			color = tint if large else Color("#60203f")
			if missing_heart > 0:
				color = HOT
			_heart(seat, 2 + int(large), color, canvas)
		else:
			var singing := not broken and flash > 0.0 and i == accent and not _coda()
			var glow := clampf(flash/0.17,0.0,1.0) if singing else float(large)
			Choir.singer(canvas,seat,color,singing,glow)

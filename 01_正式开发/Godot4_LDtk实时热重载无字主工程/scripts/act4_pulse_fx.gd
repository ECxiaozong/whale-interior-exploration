extends Node2D
const GameKeys := preload("res://scripts/gameplay_keys.gd")
## 《双生脉搏》每小节四拍。前一小节示范，后一小节用虾炮回句。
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
const PRE_ROLL := 0.25
const MIX_RATE := 22050
const THREE_HEARTS := [0, 2, 6]
const TRIO_SCATTER_SECONDS := 0.32
# 谱面按原带的八分音符编号。低音室和每层骨冠先给骨架，再把新声部填进空拍。
const SCORES := {
	"call": [[4], [2, 4, 5]],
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
const TEMPO := {"call":96.0, "echo":108.0, "rest":108.0, "trio":108.0, "boss":120.0}
const CLAW := preload("res://assets/sprites/shrimp_claw_vfx_sheet.png")
const GOLD := Color("#ffd679")
const COOL := Color("#7bffe5")
const HOT := Color("#ff536b")
const INK := Color("#39132c")
const CORE := ["0110110","1231321","1233321","1223221","0122210","0012100","0001000"]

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
var hats: PackedByteArray
var snare: PackedByteArray
var hits := 0
var broken := false
var started := false
var time := 0.0
var last_slot := -1
var bar_offset := 0.0
var flash := 0.0
var accent := -1
var missing_heart := 0.0
var trio_feedback := ""
var trio_feedback_left := 0.0
var trio_early_beat := 0.0
var trio_miss_voice: AudioStreamPlayer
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
	tight_streak = 0
	tight_voice.stop()
	last_side_b = side_b
	remix = side_b
	replaying = true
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
	timing_left = 0.0
	farewell = -1.0
	wave = -1.0
	last_slot = -1
	flash = 0.0
	sounded_at = -1.0
	missing_heart = 0.0
	_clear_trio_feedback()
	if trio_miss_voice != null:
		trio_miss_voice.stop()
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
	wave = -1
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
	hats = _percussion(false)
	snare = _percussion(true)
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
	if fields.score == "trio":
		# 和开炮同帧也能听见。失败声不占用虾炮组的冷却和体心的低音。
		trio_miss_voice = AudioStreamPlayer.new()
		trio_miss_voice.bus = &"Feedback"
		trio_miss_voice.stream = make_trio_miss()
		trio_miss_voice.volume_db = -6.0
		add_child(trio_miss_voice)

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

# 闭镲用短促高通噪声，军鼓用三次相隔几毫秒的拍手和一层鼓皮。
static func _percussion(clap: bool) -> PackedByteArray:
	var rng := RandomNumberGenerator.new()
	rng.seed = 412 if clap else 414
	var samples := PackedByteArray()
	samples.resize(2 * roundi(MIX_RATE * (0.13 if clap else 0.047)))
	var previous := 0.0
	for j in range(0, samples.size(), 2):
		var t := j / (2.0 * MIX_RATE)
		var noise := rng.randf_range(-1.0, 1.0)
		var value := (noise - previous) * exp(-97.0 * t)
		if clap:
			var tail := t - minf(2.0, floorf(t / 0.009)) * 0.009
			value = (noise + previous * 0.45) * exp(-tail * 45.0) + 0.45 * sin(TAU * 186.0 * t) * exp(-32.0 * t)
		samples.encode_s16(j, roundi(value * 15500.0))
		previous = noise
	return samples

func _mix(data: PackedByteArray, slot: float, samples: PackedByteArray, gain: float) -> void:
	var start := 2 * roundi((PRE_ROLL + slot * STEP) * MIX_RATE)
	for j in range(0, mini(samples.size(), data.size() - start), 2):
		var mixed := data.decode_s16(start + j) + roundi(samples.decode_s16(j) * gain)
		data.encode_s16(start + j, clampi(mixed, -32768, 32767))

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
	return _coda() and not cleared and started and time >= BAR - window() and retries < 2 and not broken

# 贴墙抽掉旋律，只剩鼓组。穹顶回句从四分脉冲减到两拍，再撤掉全部底拍。
func _backbeat(slot: int) -> bool:
	if _coda() and slot > phrase()[0]:
		return false
	if remix and slot >= 8:
		return false
	if not boss or stage < 2:
		return slot % 2 == 0
	if slot < 8:
		return slot % 2 == 0
	match line - FACES.find(2):
		0: return slot % 2 == 0
		1: return slot % 4 == 0
	return false

# 伴奏、旋律和留给玩家的空拍共用采样网格。轻镲落十六分格，判定和主音保持正拍。
func _make_guide() -> AudioStreamWAV:
	var clip := AudioStreamWAV.new()
	clip.mix_rate = MIX_RATE
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	var data := PackedByteArray()
	var layered := boss or line > 0
	var fullness := float(line) / maxf(1.0, chart().size()-1)
	# B 面只示范一小节。终句从分界采样开始留白，连上一击的尾音也不能跨界。
	var cutoff := 2 * roundi((PRE_ROLL + BAR) * MIX_RATE)
	var silent_tail := remix or _coda()
	data.resize(cutoff if silent_tail else 2 * roundi((PRE_ROLL + 2 * BAR) * MIX_RATE))
	for slot in (8 if silent_tail else 16):
		var note := phrase().find(slot)
		if note >= 0 and not _silent(slot):
			var source: AudioStreamWAV = voices[_voice(note)].stream
			# 骨冠加花时，旧声部退后约 5 dB。最后的合奏仍需打出全部重音。
			var previous: bool = boss and line > 0 and FACES[line-1] == stage and slot in chart()[line-1]
			_mix(data, slot, source.data, 0.54 if previous else 0.96)
			# 保留原打击音头。体心空拍和终句独鼓不叠人声。
			if not _coda():
				var pitch: int = [60, 67, 55][_voice(note)]
				_mix(data, slot, Choir.vowel(pitch, true, rate).data, 0.07 if previous else 0.12)
		elif _backbeat(slot):
			_mix(data, slot, voices[3].stream.data, 0.43 if slot % 8 == 0 else 0.23)
		if layered and not _coda() and slot % 4 == 0 and _backbeat(slot) and not _silent(slot):
			# G2 心搏上叠 D4，圆唇声部慢起，让开示范音头。
			_mix(data, slot, Instruments.note("trio",2,rate).data, lerpf(0.18,0.26,fullness))
			_mix(data, slot, Choir.vowel(62,false,rate).data, lerpf(0.06,0.11,fullness))
		if layered and (stage < 2 or (slot < 8 and not _coda())):
			_mix(data, slot, hats, 0.14 if slot % 2 else 0.06)
			if slot % 4 == 2:
				_mix(data, slot, snare, 0.24)
			if (boss or line == 2) and slot % 4 in [0, 3] and slot != 15:
				_mix(data, slot + 0.5, hats, 0.12 if slot % 4 else 0.07)
	if silent_tail:
		for j in range(cutoff-220,cutoff,2):
			data.encode_s16(j, roundi(data.decode_s16(j)*(cutoff-j)/220.0))
		data.resize(2 * roundi((PRE_ROLL + 2 * BAR) * MIX_RATE))
	clip.data = data
	return clip

func _on_note(at: float) -> bool:
	if hits >= phrase().size():
		return false
	if fields.score == "rest":
		var side: int = sides()[hits]
		if (room.player.global_position.x - global_position.x) * side < 8:
			return false
	return absf(at - BAR - int(phrase()[hits]) * STEP) <= window()

func capture_press(ready_now: bool) -> float:
	var now: float = music.beat_clock() if DisplayServer.get_name() != "headless" else -1.0
	var at := time if now < 0.0 else fposmod(now - bar_offset, 2 * BAR)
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
	var period := BAR if not started else 2 * BAR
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

func response_heat() -> float:
	if cleared or broken or not engaged:
		return 0.0
	return minf(1.0, 0.16*tight_streak + 0.09*hits + timing_left)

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
	var down := GameKeys.held(KEY_E)
	var pressed := down and not e_down
	e_down = down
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
		engaged = _near_stage()
		if not engaged:
			if objection:
				objection.streak = 0
			started = false
			broken = false
			hits = 0
			if trio_miss_voice != null:
				_clear_trio_feedback()
				missing_heart = 0.0
				if trio_miss_voice.playing:
					trio_miss_voice.stop()
			tight_streak = 0
	if engaged or (boss and started):
		var backing_gain := 0.0
		if not remix and not (boss and stage > 0):
			backing_gain = lerpf(0.48,0.68,float(line)/maxf(1.0,chart().size()-1))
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
	time = fposmod(now - bar_offset, BAR * 2)
	# 到位后就近接入下一个完整小节。已开唱的句子始终保留完整答句。
	if not started and engaged and last_slot == 7 and time >= BAR and time < BAR + STEP:
		bar_offset = BAR - bar_offset
		time -= BAR
	if live:
		_queue_guide()
	var slot := floori(time / STEP)
	# 错过最后一击就给反馈，不等下一次示范把漏拍盖掉。
	# 按键可能在本物理帧前已经到达，先让虾炮处理完缓冲再结算漏拍。
	if started and not broken and hits < phrase().size() and time > BAR + phrase()[hits] * STEP + window() and not room.player.has_pending_beat():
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
			if live and started and not guide_queued:
				_play_guide(PRE_ROLL + time)
			guide_queued = false
			# 只让体心红影跨句，上一句的时机提示到此为止。
			_clear_trio_feedback()
		last_slot = slot
		if started:
			if slot < 8 and slot in phrase():
				# 体心只在玩家补上第三击时真正发声。
				if not _silent(slot):
					_strike(phrase().find(slot), not live)
			elif not live and _backbeat(slot):
				voices[3].play()
	queue_redraw()

func _strike(index: int, play_sound := true) -> void:
	accent = _voice(index)
	flash = 0.17
	if play_sound:
		voices[accent].play()

func reply() -> void:
	if not started or cleared or (not replaying and room.channels.has(fields.channel)):
		return
	if broken:
		# 超时已经结算，只回应同一答句中迟到的第一次开火。
		if time >= BAR and not room.exiting and _near_stage():
			if trio_feedback == "missing":
				_trio_late()
			elif objection:
				objection.miss(room.player.global_position.x < global_position.x)
		return
	var at: float = room.player.shot_clock
	if at < 0.0:
		at = time
	if at < BAR - window():
		return
	if not (_in_position() if boss else _near_stage()):
		return
	if not _on_note(at):
		_miss(true, at)
		return
	offset_ms = (at - BAR - int(phrase()[hits])*STEP) * 1000.0 / rate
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
	room.pixel_burst(room, position, COOL, -45.0)
	if line + 1 < chart().size():
		line += 1
		retries = 0
		hits = 0
		started = false
		guide_queued = false
		if boss and FACES[line] != stage:
			stage = FACES[line]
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
		var data := PackedByteArray()
		data.resize(2 * roundi(BAR*MIX_RATE))
		for i in 3:
			_mix(data, 2 + i - PRE_ROLL/STEP, Choir.vowel([63,67,55][i], false, rate).data, 0.42)
		response.data = data
		guide.stream = response
		guide.play()
	elif applause and stars == 3:
		applause.celebrate()
	else:
		music.effect("altar_save_chime")

func _singer_offset(i: int, count: int) -> Vector2:
	var index: int = [0,2,1][i] if count == 3 else i
	var dx := (float(index) - (count-1)*0.5) * (36 if boss else (80 if fields.score == "rest" else 22))
	return Vector2(dx, -size.y*0.5 + (62 if boss else 21) + (5 if i == 2 else 0))

func _hit_feedback(tight: bool) -> void:
	if tight:
		tight_voice.stream = Instruments.overtone_ping(fields.score, accent, rate)
		tight_voice.play()
	var origin: Vector2 = room.player.body_rect().get_center()
	var count := 2 if fields.score == "rest" else mini(3,phrase().size())
	var target := _singer_offset(accent, count)
	if boss and (accent >= count or _coda()):
		target = Vector2(0, 47-size.y*0.5)
	hit_arcs.append({"start":to_local(origin), "end":target, "age":0.0, "tight":tight})
	var at := to_global(target)
	room.pixel_burst(room, room.to_local(at), GOLD if tight else COOL, -28.0 if tight else -18.0)
	var arteries := room.get_node_or_null("Act4ArteryFX")
	if arteries:
		arteries.trigger_resonance(origin, at, tight)
	var game := get_tree().current_scene
	if game and game.has_method("pulse_heart_hit"):
		game.pulse_heart_hit(tight, at-origin)
	queue_redraw()

func _draw_hits() -> void:
	for arc in hit_arcs:
		var u: float = arc.age / 0.22
		var head := minf(1.0, u*2.1)
		var tint := Color(GOLD if arc.tight else COOL, 1.0-u)
		var start: Vector2 = arc.start
		var finish: Vector2 = arc.end
		var steps := ceili(start.distance_to(finish)*0.5)+10
		for j in range(floori(u*steps), roundi(head*steps)+1):
			var t := float(j)/steps
			var p := start.lerp(finish,t) + Vector2.UP*roundf(48*t*(1.0-t))
			draw_rect(Rect2(p.round(),Vector2(2,2)),tint)
		var center := finish.round()
		var radius := 3 + roundi(u*13)
		for side in [-1,1]:
			draw_rect(Rect2(center+Vector2(-radius,side*radius),Vector2(2*radius+1,1)),tint)
			draw_rect(Rect2(center+Vector2(side*radius,-radius),Vector2(1,2*radius+1)),tint)
		if arc.tight:
			var arm := 2+roundi(8*(1.0-u))
			draw_rect(Rect2(center-Vector2(arm,0),Vector2(2*arm+1,1)),Color(COOL,1.0-u))
			draw_rect(Rect2(center-Vector2(0,arm),Vector2(1,2*arm+1)),Color(Color.WHITE,1.0-u))

func _trio_late() -> void:
	trio_feedback = "late"
	trio_feedback_left = TRIO_SCATTER_SECONDS

func _miss(from_shot := false, at := 0.0) -> void:
	tight_streak = 0
	broken = true
	failures += 1
	retries += 1
	flash = 0.20
	accent = -1
	if fields.score == "trio":
		if hits == phrase().size() - 1:
			missing_heart = 1.05
			var until_heart: float = BAR + phrase().back() * STEP - at
			if not from_shot:
				trio_feedback = "missing"
			elif until_heart > 0.0:
				trio_feedback = "early"
				trio_early_beat = maxf(0.0, at - BAR) / STEP
				trio_feedback_left = until_heart / rate + 0.18
			else:
				_trio_late()
		trio_miss_voice.pitch_scale = 1.16 if trio_feedback == "early" else 1.0
		trio_miss_voice.play()
	else:
		if objection and (from_shot or hits > 0) and objection.miss(room.player.global_position.x < global_position.x):
			return
		music.effect("shrimp_shoot_soft_muffled")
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

func _heart(p: Vector2, scale_px: int, tint: Color) -> void:
	var colors := [Color.TRANSPARENT, INK, tint.darkened(0.35), tint]
	for y in CORE.size():
		for x in 7:
			var v := int(CORE[y][x])
			if v:
				draw_rect(Rect2((p + Vector2(x-3,y-3) * scale_px).round(), Vector2.ONE * scale_px),colors[v])

func _crown(cy: float, blink: bool) -> void:
	# 从中心向外逐片画心瓣，短暂收缩时露出内侧的金色纹路。
	var breath := 0.0 if count_in_silence() else time * TAU / BAR
	var unfurl := smoothstep(0.0,1.0,wake)
	for side in [-1,1]:
		for i in 36:
			var x: int = side * roundi((i * 2 + 1)*lerpf(0.42,1.0,unfurl))
			var rib := i % 9
			var y := cy - 15 - roundi(8 * sin(breath + i*0.12)) - i * 0.4
			var span := 18 + (8-absf(rib-4)*2)*1.8 - i*0.32
			var length := roundi(span*lerpf(0.45,1.0,unfurl)) + (4 if blink else 0)
			var top := roundi(y)
			draw_rect(Rect2(x,top,2,length), Color("#56203b") if rib < 3 else Color("#8f2746"))
			draw_rect(Rect2(x,top+2,2,3),Color("#ca4156"))
			draw_rect(Rect2(x,top+length-2,2,2),Color("#e47055"))
			if rib == 4:
				draw_rect(Rect2(x,top-6,2,length+9),Color("#e2a369"))
				draw_rect(Rect2(x,top-8,2,4),Color("#fff1b6"))
		for k in 10:
			var y := roundi(cy) - 16 - k * 2
			draw_rect(Rect2(side*(6+k*2)-1,y,4,3),Color("#ffcc78"))
			draw_rect(Rect2(side*(7+k*2)-1,y,2,2),Color("#fff2c7"))
		# 面具的眼睑随玩家登台抬起，答奏时目光朝向玩家。
		var eye := Vector2(side*12, cy-15)
		var h := 1 + roundi(6*unfurl)
		draw_rect(Rect2(eye.x-5,eye.y-floorf(h*0.5),11,h),INK)
		if h > 2:
			var look: Vector2 = (room.player.position-global_position).normalized()
			draw_rect(Rect2(eye+Vector2(-3,-1)+(look*2).round(),Vector2(6,3)),GOLD)
			draw_rect(Rect2(eye+Vector2(0,-1)+(look*2).round(),Vector2(2,3)),INK)
		else:
			draw_rect(Rect2(eye-Vector2(4,0),Vector2(9,1)),GOLD)
	# 每拆一层，骨冠少一对悬坠。静拍收起指挥动作。
	for i in 3:
		var live := i >= stage
		_heart(Vector2(i*12-12,cy-32),1,HOT if live else INK)
		if live:
			for side in [-1,1]:
				var px: int = side*roundi((44+10*i)*lerpf(0.42,1.0,unfurl))
				var y := cy - 6 + (2*i)
				draw_rect(Rect2(px,y-13,1,13),Color("#8f5064"))
				draw_rect(Rect2(px-1,y,3,5),GOLD)
				draw_rect(Rect2(px,y+1,1,2),Color.WHITE)
	if started and not count_in_silence():
		var sweep := sin(time*TAU/(STEP*2))
		var tip := Vector2(55+roundf(9*sweep),cy+13+roundf(5*absf(sweep)))
		for n in 17:
			var pos := Vector2(71,cy+14).lerp(tip,n/16.0)
			draw_rect(Rect2(pos.round(),Vector2(2,2)),GOLD)
		draw_rect(Rect2(tip-Vector2.ONE,Vector2(4,4)),COOL if time >= BAR else Color.WHITE)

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
		for i in 3:
			_heart(Vector2((i-1)*12,cy-18),1,COOL)

func _timing(cy: float) -> void:
	if timing_left <= 0 or count_in_silence():
		return
	var y := cy + (44 if boss else 33)
	draw_rect(Rect2(-18,y,37,1), Color("#93859a"))
	draw_rect(Rect2(-1,y-2,3,5), COOL)
	var x := clampi(roundi(offset_ms*0.15),-18,18)
	var color := Color.WHITE if absf(offset_ms) <= Recital.TIGHT*1000 else GOLD
	draw_rect(Rect2(x-1,y-2,3,4),color)

func _draw_perch() -> void:
	var strip := _perch()
	var tangent := strip.size.normalized()
	var inward := [Vector2.UP,Vector2.RIGHT,Vector2.DOWN][stage] as Vector2
	var phase := 0.0 if count_in_silence() else fposmod(time / STEP, 1.0)
	var lit := COOL if engaged else GOLD
	for i in range(0, int(strip.size.length()), 8):
		var p := strip.position + tangent * i + inward * 2
		draw_rect(Rect2(p.round() - Vector2.ONE,Vector2(3,3)),lit)
		if not engaged or stage > 0:
			var d := p + inward * roundf(8.0 * (1.0-phase))
			draw_rect(Rect2(d,Vector2(2,2)),Color.WHITE)
			for side in [-1,1]:
				var wing: Vector2 = d + inward*2 + tangent*2*side
				draw_rect(Rect2(wing,Vector2(2,2)),lit)
	if wave < 0:
		return
	if wave < warning:
		var wide := roundf(size.x * wave / warning)
		draw_rect(Rect2(-size.x * 0.5, roundf(wave_y)-2, size.x,2),HOT)
		draw_rect(Rect2(size.x * 0.5-wide,roundf(wave_y)-3,wide,2),GOLD)
		for i in range(0, int(size.x), 8):
			draw_rect(Rect2(i-size.x*0.5,roundf(wave_y)-14,3,1), HOT)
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

func _draw_rest(beat: float, tint: Color) -> void:
	# 两片瓣下方轮流亮起，过中线的光点给出留白的时长和方向。
	var y := size.y * 0.5 + 45
	var leg := 0
	while leg < phrase().size()-2 and beat >= phrase()[leg+1]:
		leg += 1
	var start: float = phrase()[leg]
	var progress := clampf((beat - start) / (phrase()[leg + 1] - start), 0.0, 1.0)
	if sides()[leg] > 0:
		progress = 1.0 - progress
	for side in [-1, 1]:
		var active: bool = (side == -1) == (progress < 0.5)
		var color := tint if active else INK
		draw_rect(Rect2(side * 40 - 22, y, 44, 3), color)
		for i in 5:
			draw_rect(Rect2(side * 40 - 1, y - 10 - i * 7, 2, 3), color)
	for i in 5:
		var x := roundi(80 * progress) - 40 - i * 3
		draw_rect(Rect2(x, y - 6, 3, 3), Color.WHITE if i == 0 else tint.darkened(i * 0.14))

func cue_beat() -> float:
	# 提前输入窗也属于答句，光点先回到起拍，不能继续指向上一句末尾。
	if not started or (time < BAR and time >= BAR - window()):
		return 0.0
	return fposmod(time, BAR) / STEP

func _draw() -> void:
	if not is_node_ready():
		return
	_draw_stage()
	_draw_hits()

func _draw_stage() -> void:
	var cy := -size.y * 0.5 + (62 if boss else 21)
	if cleared:
		if boss:
			_afterglow(cy)
		var rating: int = stars if stars > 0 else maxi(records[0],records[1])
		if rating > 0:
			Recital.draw_stars(self, Vector2(-12,cy+13),rating,GOLD)
		if replay_prompt:
			Keycaps.draw_keycap(self, Vector2(-10, roundf(cy)+23), "E", 1, COOL)
			Keycaps.draw_glyph(self, Vector2(3, roundf(cy)+26), "B" if prefer_side_b else "RESET", 1, GOLD)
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
			_heart(Vector2(0,cy), 1, COOL)
		return
	_timing(cy)
	# 每句一枚菱形，换吸附面时留一格。仅亮出已完成的句子和当前句。
	var total: int = chart().size()
	var x := -4 * (total - 1) - (2 if boss else 0)
	for n in total:
		if boss and n > 0 and FACES[n] != FACES[n-1]:
			x += 2
		var p := Vector2(x, cy + (36 if boss else -15))
		var col := COOL if n < line else ((Color("#fca1fc") if remix else GOLD) if n == line else INK)
		draw_rect(Rect2(p - Vector2(2, 1), Vector2(5, 3)), col)
		draw_rect(Rect2(p - Vector2(1, 2), Vector2(3, 5)), col)
		if n == line:
			draw_rect(Rect2(p, Vector2.ONE), Color.WHITE)
		x += 8
	var responding := started and time >= BAR - window()
	var tint := COOL if responding else GOLD
	if broken:
		tint = HOT
	var beat := cue_beat()
	var blink := flash > 0.08
	if boss:
		_crown(cy,blink)
		_draw_perch()
		if not started:
			return
	if fields.score == "rest":
		_draw_rest(beat, tint)
	if fields.score == "trio":
		_draw_trio(cy,beat,tint)
	if responding and not broken:
		draw_texture_rect_region(CLAW,Rect2(-12,cy+27,24,24),Rect2(48,0,48,48))
	var count := 2 if fields.score == "rest" else mini(3,phrase().size())
	var singers := 0 if objection and objection.visible else count
	for i in singers:
		var seat := _singer_offset(i,count)
		var large := blink and (i == accent or _coda())
		var color := Color.WHITE if large else tint
		if fields.score == "trio" and i == 2:
			large = large or absf(beat - phrase().back()) < 0.30
			color = tint if large else Color("#60203f")
			if missing_heart > 0:
				color = HOT
			_heart(seat, 2 + int(large), color)
		else:
			var singing := not responding and not broken and flash > 0.0 and i == accent and not _coda()
			Choir.singer(self,seat,color,singing,float(large))
	if fields.score == "trio":
		_draw_trio_timing(cy)
	if count_in_silence():
		return
	# 八个骨珠从左到右。金色示范，青色留给玩家补音。错拍只重唱这一句。
	for i in 8:
		var note := phrase().find(i)
		var done := responding and note >= 0 and note < hits
		# 示范逐格点亮。进阶句答奏时要自己记拍，连续失误两次后保留提示。
		var show_score: bool = (fields.score == "call" and not remix) or retries >= 2 or (not responding and started and beat >= i)
		var mark: bool = done or (note >= 0 and not _silent(i) and show_score)
		var height := 6 if mark else (3 if i%2 == 0 else 1)
		if i % 2 == 0:
			var downbeat := Color.WHITE if absf(beat - i) < 0.32 else tint.darkened(0.42)
			draw_rect(Rect2(-38+i*10,cy+29,7,2), downbeat)
		draw_rect(Rect2(-37+i*10,cy+25-height,5,height),Color.WHITE if done else (tint if mark else Color("#8a5b68")))
	draw_rect(Rect2(-39 + roundi(beat * 10),cy+27,8,2),tint)

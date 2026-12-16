extends Node2D
## 三段搁浅在心室里的声音。相邻裂壁只漏出一小节线索，唱片室只收藏演过的声音。
const Album := preload("res://scripts/act4_tide_record.gd")
const Recital := preload("res://scripts/act4_recital.gd")
const Choir := preload("res://scripts/act4_choir.gd")
const Pulse := preload("res://scripts/act4_pulse_fx.gd")
const STAGES := ["A4_23","A4_24","A4_25"]
const HALLS := ["A4_11","A4_15","A4_18"]
const SPOTS := [384,256,128]
const BEDS := [96,256,400]
const CALLS := [[1,0,2],[2,1,0,2,1]]
const NOTES := [[0,3,6],[0,2,3,5,6]]
const FLIGHTS := [4,6,8]
var side := 0
var hint := false
var track: AudioStreamPlayer
var parts: Array[AudioStreamPlayer] = []
var beat := 0.0
var pulse := -1
var progress := 0
var won := false
var error := 0.0
var last_jump := 0
var last_shot := 0
var blink := [0.0,0.0,0.0]
var cue := -1
var combo := 0
var call_at := 2
var awake := false
var planted := [false,false,false]
var takeoff := -1.0
var freeze := false
var held := false
var moved := false
var period: float
var lead := 0.0
var latency := 0.0
var loops := 0
var prev := 0.0
var panorama := preload("res://scripts/act4_trace_art.gd").new()
@onready var room = get_parent()
@onready var music = get_node("/root/AudioManager")

func _ready() -> void:
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	panorama.material = ink
	panorama.z_index = 3 if hint else -1
	add_child(panorama)
	last_jump = room.player.mimic_jump_seq
	last_shot = room.player.mimic_shot_seq
	for i in 4:
		var part := AudioStreamPlayer.new()
		part.bus = &"Feedback"
		part.volume_db = -7 if i < 3 else -10
		add_child(part)
		parts.append(part)
	period = Album.PERIODS[side]
	if hint:
		return
	latency = AudioServer.get_output_latency()
	track = AudioStreamPlayer.new()
	track.bus = &"Score"
	track.volume_db = -6
	add_child(track)
	var cut := Album.load_cut(side)
	if cut:
		lead = Album.LEADS[side]
		cut.loop = true
		track.stream = cut
	else:
		track.stream = _instrumental()
	track.play()

# 未安装本地唱片时用同拍速的四小节原创伴奏，音头和关卡共用时间轴。
func _instrumental() -> AudioStreamWAV:
	var mix := PackedFloat32Array()
	mix.resize(roundi(period*16*Pulse.MIX_RATE))
	var kit := [Pulse.make_hit(2).data,Pulse._percussion(true),Pulse._percussion(false)]
	var chords := [[50,53,57,60],[53,57,60,64],[48,52,55,59],[55,59,62,65]]
	for bar in 4:
		var chord: Array = chords[(bar+side)%4]
		for j in 4:
			var t := (bar*4+j*0.5)*period/Pulse.STEP
			Album._lay(mix,t,Choir.vowel(chord[j]+(12 if side==2 else 0)).data,0.55)
		for j in 8:
			var t := (bar*4+j*0.5)*period/Pulse.STEP
			if j%2 == 0:
				Album._lay(mix,t,kit[(j>>1)%2],0.42 if side != 2 else 0.13)
			if side != 2:
				Album._lay(mix,t+(0.11 if side==1 and j%2 else 0.0),kit[2],0.2)
	return Album._wav(mix,true)

func _voice(i: int, midi: int) -> void:
	parts[i].stream = Choir.vowel(midi,true)
	parts[i].play()
	if i < 3:
		blink[i] = 0.36

func _miss() -> void:
	error = 0.42
	var mix := PackedFloat32Array()
	mix.resize(roundi(0.48*Pulse.MIX_RATE))
	match side:
		0: Album._slide(mix,0,1050,90,0.33,0.55)
		1:
			Album._slide(mix,0,650,110,0.17,0.42)
			Album._slide(mix,0.58,130,750,0.18,0.44)
		2: Album._slide(mix,0,920,460,0.40,0.44)
	parts[3].stream = Album._wav(mix,false)
	parts[3].play()

func _win() -> void:
	won = true
	room._unlock_channel(Recital.FLIPS[side])
	room.pixel_burst(room,room.player.position-Vector2(0,16),Recital.COLORS[side],-46)
	for i in 3:
		_voice(i,[60,64,67][i])

func _advance_clock(dt: float) -> void:
	if DisplayServer.get_name() == "headless" or hint:
		beat += dt/period
		return
	var cursor := track.get_playback_position()
	if prev-cursor > 1.0:
		loops += 1
	prev = cursor
	# 对齐玩家实际听到的音头。MP3 填充和淡出留在末拍，不把误差累积到下一轮。
	var now := cursor+AudioServer.get_time_since_last_mix()-latency-lead
	var length := 32 if track.stream is AudioStreamMP3 else 16
	beat = maxf(beat,loops*length+minf(now/period,length))

func _physics_process(dt: float) -> void:
	if not is_instance_valid(room.player) or room.exiting:
		return
	_advance_clock(dt)
	error = maxf(0.0,error-dt)
	for i in 3:
		blink[i] = maxf(0.0,blink[i]-dt)
	var slot := floori(beat*2)
	var change := slot != pulse
	pulse = slot
	var hero = room.player
	var foot: Vector2 = hero.position
	if hint:
		panorama.position = Vector2(64 if side==0 else 464,205)
		if not awake and foot.distance_to(panorama.position)<75:
			awake = true
			_voice(side,[48,67,79][side])
		panorama.queue_redraw()
		return
	music.set_listening(true,0.0)
	var jump: bool = last_jump != hero.mimic_jump_seq
	var shot: bool = last_shot != hero.mimic_shot_seq
	last_jump = hero.mimic_jump_seq
	last_shot = hero.mimic_shot_seq
	var on_stage := foot.y > 211
	if not won:
		match side:
			0: _dance(foot.x,on_stage and hero.is_on_floor(),change)
			1: _garden(foot.x,on_stage and shot and hero.mimic_shot_dir.y < -0.9,change)
			2: _tide(foot.x,jump and foot.y > 202)
	elif side == 1 and change:
		_layers()
	panorama.queue_redraw()

# 前三拍跟上白鞋印，第四拍定格整拍。只站在终点等不会招来整支舞队。
func _dance(x: float, floor_ok: bool, change: bool) -> void:
	var stop := fposmod(beat,4.0) >= 3.0
	var ready: bool = floor_ok and absf(x-SPOTS[progress]) < 23
	if not stop and not ready:
		moved = true
	if change and pulse%8 == 5:
		_voice(3,74)
	if stop:
		if not freeze:
			held = ready and moved
			_voice(3,48)
		if not ready or absf(room.player.velocity.x)>5:
			held = false
	elif freeze:
		if held:
			_voice(progress,55+progress*5)
			progress += 1
			moved = true
			if progress == 3:
				_win()
		else:
			if moved and x < 445:
				_miss()
			moved = true
	freeze = stop

# 听蜜蜂在花间跳出的两条采样。已开花的声部变成伴奏，下一句要从中听出领蜂。
func _layers() -> void:
	for i in 3:
		if planted[i] and pulse%8 in [[0,5],[3,7],[2,6]][i]:
			_voice(i,[48,55,64][i])

func _garden(x: float, shot: bool, change: bool) -> void:
	if change:
		_layers()
		if pulse >= call_at+24 and combo == 0:
			call_at = pulse
			awake = false
		var slot := pulse-call_at
		if not awake:
			var idx: int = NOTES[progress].find(slot)
			if idx >= 0:
				cue = CALLS[progress][idx]
				_voice(cue,[60,67,76][cue])
			if slot == 8:
				awake = true
				cue = -1
	if not shot or not awake:
		return
	for i in 3:
		if absf(x-BEDS[i]) > 24:
			continue
		if i != CALLS[progress][combo]:
			_miss()
			combo = 0
			call_at = pulse+4
			awake = false
			cue = -1
			return
		planted[i] = true
		_voice(i,[60,67,76][i])
		room.pixel_burst(room,Vector2(BEDS[i],184),Recital.COLORS[1],-20)
		combo += 1
		if combo == CALLS[progress].size():
			progress += 1
			combo = 0
			call_at = pulse+4
			awake = false
			if progress == 2:
				_win()
		return

# 羽毛每次飞得更远。第二次飞过云层，最后一次只留下离岸时的两拍。
func _tide(x: float, jump: bool) -> void:
	var center := absf(x-256) < 44
	if takeoff < 0:
		track.volume_db = -6
		if jump and center:
			takeoff = beat
			_voice(0,72)
		return
	var elapsed := beat-takeoff
	var wait: int = FLIGHTS[progress]
	var n := floori(elapsed)
	if n>0 and n!=cue and n < wait:
		cue = n
		if progress==0 or (progress==1 and n%2==0) or n==1:
			_voice(3,60 if n%2 else 67)
	if progress == 2:
		track.volume_db = -6 - 74*smoothstep(0.5,2.0,elapsed)
	elif progress == 1:
		track.volume_db = -6 - 14*smoothstep(1.0,3.0,elapsed)
	if not jump and (elapsed-wait)*period <= 0.16:
		return
	takeoff = -1
	cue = -1
	track.volume_db = -6
	if not center or not jump or absf(elapsed-wait)*period > 0.16:
		_miss()
		return
	_voice(progress,67+progress*5)
	progress += 1
	if progress == 3:
		_win()

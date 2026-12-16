extends Node2D
## 三段搁浅在心室里的声音。相邻裂壁只漏出一小节线索，唱片室只收藏演过的声音。
const Album := preload("res://scripts/act4_tide_record.gd")
const Recital := preload("res://scripts/act4_recital.gd")
const Choir := preload("res://scripts/act4_choir.gd")
const Pulse := preload("res://scripts/act4_pulse_fx.gd")
const STAGES := ["A4_23","A4_24","A4_25"]
const HALLS := ["A4_11","A4_15","A4_18"]
# 坐标为落脚格，分别对应三阶舞台、根/右翼/花冠和沿海四处落点。
const SPOTS := [Vector2(22,10),Vector2(16,12),Vector2(8,14)]
const BEDS := [Vector2(8,14),Vector2(21,10),Vector2(13,6)]
const PIERS := [Vector2(6,14),Vector2(20,14),Vector2(37,12),Vector2(54,14)]
const CALLS := [[1,0,2],[2,1,0,2,1]]
const NOTES := [[0,3,6],[0,2,3,5,6]]
const FLIGHTS := [4,6,8]
var side := 0
var hint := false
const Ensemble := preload("res://scripts/act4_ensemble.gd")
var track: Ensemble
var parts: Array[AudioStreamPlayer] = []
var beat := 0.0
var pulse := -1
var progress := 0
var won := false
var finale_at := 0.0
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
	if not hint:
		var stage := preload("res://scripts/act4_stage.gd").new()
		stage.material = ink
		stage.side = side
		stage.grid = room.grid
		stage.z_index = -1
		add_child(stage)
	add_child(panorama)
	last_jump = room.player.mimic_jump_seq
	last_shot = room.player.mimic_shot_seq
	for i in 4:
		var part := AudioStreamPlayer.new()
		part.bus = &"Feedback"
		part.volume_db = -7 if i < 3 else -10
		add_child(part)
		parts.append(part)
	period = Ensemble.SUITES[side][0].get_length()/16.0
	if hint:
		return
	room.grid.visible = false
	# 房间构建完毕后移除通用洞顶血藤，不影响角色、灯光和水面交互。
	_hide_cavern.call_deferred()
	latency = AudioServer.get_output_latency()
	track = Ensemble.new()
	add_child(track)
	track.start(side,true)

func _hide_cavern() -> void:
	if is_instance_valid(room) and room.cavern_decor:
		room.cavern_decor.hide()

func _mix_parts(dt: float) -> void:
	match side:
		0:
			track.balance([float(progress>=1),float(progress>=2)],dt)
		1:
			track.balance([float(planted[0]),float(planted[1]),float(planted[2])],dt)
		2:
			var in_flight := takeoff >= 0
			var fade := smoothstep(0.5,2.0,beat-takeoff) if in_flight and progress==2 else 0.0
			var gain := lerpf(1.0,0.0001,fade)
			track.volume_db = linear_to_db(move_toward(db_to_linear(track.volume_db+6),gain,dt*5.0))-6
			track.balance([float(not in_flight or progress<2),float(not in_flight or progress==0)],dt)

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
	finale_at = beat
	room._unlock_channel(Recital.FLIPS[side])
	room.pixel_burst(room,room.player.position-Vector2(0,16),Recital.COLORS[side],-46)
	# 各有自己的结束和声。夜街保留升 C 小调，海岸回到钢琴的根音。
	var chord: Array = [[61,64,68],[60,67,72],[49,56,65]][side]
	for i in 3:
		_voice(i,chord[i])

func _advance_clock(dt: float) -> void:
	if DisplayServer.get_name() == "headless" or hint:
		beat += dt/period
		return
	var cursor := track.get_playback_position()
	if prev-cursor > 1.0:
		loops += 1
	prev = cursor
	# 从实际循环帧长推算每拍时长，补偿设备缓冲。
	var now := cursor+AudioServer.get_time_since_last_mix()-latency
	var length := 16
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
	if not won:
		match side:
			0: _dance(foot,hero.is_on_floor(),change)
			1: _garden(foot,shot and hero.mimic_shot_dir.y < -0.9,change)
			2: _tide(foot,jump)
	elif side == 1 and change:
		_layers()
	_mix_parts(dt)
	panorama.queue_redraw()

# 前三拍跟上白鞋印，第四拍定格整拍。只站在终点等不会招来整支舞队。
func _dance(foot: Vector2, floor_ok: bool, change: bool) -> void:
	var stop := fposmod(beat,4.0) >= 3.0
	var ready := floor_ok and _near(foot,SPOTS[progress])
	if not stop and not ready:
		moved = true
	if change and pulse%8 == 5:
		_voice(3,73)
	if stop:
		if not freeze:
			held = ready and moved
			_voice(3,49)
		if not ready or absf(room.player.velocity.x)>5:
			held = false
	elif freeze:
		if held:
			_voice(progress,[56,61,64][progress])
			progress += 1
			moved = true
			if progress == 3:
				_win()
		else:
			if moved and foot.x < 430:
				_miss()
			moved = true
	freeze = stop

# 听蜜蜂在花间跳出的两条采样。已开花的声部变成伴奏，下一句要从中听出领蜂。
func _layers() -> void:
	for i in 3:
		if planted[i] and pulse%8 in [[0,5],[3,7],[2,6]][i]:
			blink[i] = 0.23

func _garden(foot: Vector2, shot: bool, change: bool) -> void:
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
				_voice(cue,[60,67,74][cue])
			if slot == 8:
				awake = true
				cue = -1
	if not shot or not awake:
		return
	for i in 3:
		if not _near(foot,BEDS[i]):
			continue
		if i != CALLS[progress][combo]:
			_miss()
			combo = 0
			call_at = pulse+4
			awake = false
			cue = -1
			return
		planted[i] = true
		_voice(i,[60,67,74][i])
		room.pixel_burst(room,BEDS[i]*16-Vector2(0,34),Recital.COLORS[1],-20)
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
func _tide(foot: Vector2, jump: bool) -> void:
	if takeoff < 0:
		if jump and _near(foot,PIERS[progress]):
			takeoff = beat
			_voice(0,73)
		return
	var elapsed := beat-takeoff
	var wait: int = FLIGHTS[progress]
	var n := floori(elapsed)
	if n>0 and n!=cue and n < wait:
		cue = n
		if progress==0 or (progress==1 and n%2==0) or n==1:
			_voice(3,61 if n%2 else 68)
	# 途中要跳上堤岸。只有在起点连跳、终点接羽或超时才结算。
	var caught := jump and _near(foot,PIERS[progress+1])
	var repeated := jump and _near(foot,PIERS[progress])
	var offset := (elapsed-wait)*period
	if not caught and not repeated and offset <= 0.16:
		return
	takeoff = -1
	cue = -1
	if not caught or absf(offset) > 0.16:
		_miss()
		return
	_voice(progress,[68,73,80][progress])
	progress += 1
	if progress == 3:
		_win()

func _near(foot: Vector2, target: Vector2) -> bool:
	var delta := foot-target*16
	return absf(delta.x) < 22 and absf(delta.y) < 9

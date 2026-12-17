extends Node2D
## 蚌的一声。停步听蚌示范，原地用 E 传珠。走开恢复房间本来的声部。
const Keys := preload("res://scripts/pixel_keycap_fx.gd")
const Art := preload("res://scripts/special_orange_art.gd")
const SHEET := preload("res://assets/sprites/clam_stage.png")
const TEMPO := [102,102,102,102,102, 93,93,112,112,112, 82,82,72,72,72]
const WINDOW := [0.14,0.118,0.10]
const GOLD := Color("#ffe395")
const MINT := Color("#8ff5e7")
enum State { ROOM, READY, DEMO, AIR, RESULT, BOW }
enum Hit { PERFECT, CLOSE, EARLY, BONK, GULP, CODA, LAND, SHINE, ANSWER }
var state := State.ROOM
var fruit: Area2D
var earned := false
var near_time := 0.0
var called := false
var age := 0.0
var index := 0
var misses := 0
var hit := Hit.CLOSE
var preview := false
var latency := 0.0
var reply_at := -1.0
var backing := AudioStreamPlayer.new()
var voice := AudioStreamPlayer.new()
var stand := Vector2.ZERO
@onready var audio = get_node("/root/AudioManager")
var bank: AudioStreamWAV
var hits: Array[AudioStreamWAV] = []
@onready var room = get_parent()

func bind_fruit(area: Area2D) -> void:
	fruit = area
	earned = fruit.collision_layer == 0
	fruit.collision_layer = 0
	fruit.visible = earned
	position = fruit.position.round()
	z_index = 4

func _ready() -> void:
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(backing)
	add_child(voice)
	backing.bus = &"Score"
	voice.bus = &"Feedback"

func _exit_tree() -> void:
	if state != State.ROOM:
		leave()

func _near() -> bool:
	var hero = room.player
	return not room.exiting and is_instance_valid(hero) and hero.is_on_floor() \
		and absf(hero.position.x-position.x) <= 28 and absf(hero.position.y-position.y) <= 18 \
		and hero.interaction_target() == null

func _clip(start: int, length: int) -> AudioStreamWAV:
	# clam_score.py 每句占 6 秒；尾部静音让游标在迟按窗口中仍然有效。
	var clip := AudioStreamWAV.new()
	clip.mix_rate = bank.mix_rate
	clip.stereo = true
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	var stride := bank.mix_rate * 4
	clip.data = bank.data.slice(start * stride, (start + length) * stride)
	return clip

func _load_bank() -> void:
	if bank != null:
		return
	bank = load("res://assets/audio/heart/clam.wav")
	for k in Hit.size():
		hits.append(_clip(6 * TEMPO.size() + k, 1))

func _sound(k: Hit, db := -3.0) -> void:
	voice.volume_db = db
	voice.stream = hits[k]
	voice.play()

func _start() -> void:
	_load_bank()
	audio.set_listening(true, 0.0)
	stand = room.player.position
	if absf(stand.x-position.x)>1.0:
		room.player.facing = int(signf(position.x-stand.x))
	latency = AudioServer.get_output_latency()
	if index == TEMPO.size():
		index = 0
	_toss(true)

func leave() -> void:
	state = State.ROOM
	age = 0
	near_time = 0
	backing.stop()
	voice.stop()
	audio.set_listening(false)
	queue_redraw()

func handle(event: InputEventKey) -> bool:
	if not event.pressed or event.echo or not _near():
		return false
	match state:
		State.ROOM:
			if near_time < 0.38:
				return false
			_start()
		State.READY:
			_toss(false)
		State.AIR:
			_catch(_clock() - duration())
	return true

func duration() -> float:
	return 360.0 / TEMPO[index]

func _toss(demo: bool) -> void:
	preview = demo
	state = State.DEMO if demo else State.AIR
	age = 0
	reply_at = -1.0
	var clip := _clip(index * 6, 6)
	# 高延迟时只把自然落珠声写在正拍上。命中才在后半拍答奏。
	if latency > 0.055 or demo:
		var pcm := clip.data
		var at := roundi(duration() * clip.mix_rate) * 4
		var sample := hits[Hit.LAND if latency > 0.055 else Hit.PERFECT].data
		clip.data = pcm.slice(0,at) + sample
	voice.stop()
	backing.volume_db = -3.0
	backing.stream = clip
	backing.play()
	queue_redraw()

func _clock() -> float:
	if DisplayServer.get_name() == "headless" or not backing.playing:
		return age
	return maxf(0,backing.get_playback_position()+AudioServer.get_time_since_last_mix()-latency)

func _catch(diff: float) -> void:
	var window: float = WINDOW[index / 5]
	state = State.RESULT
	age = 0
	if diff < -window:
		hit = Hit.EARLY
		backing.stop()
		_sound(hit)
		reply_at = 0.18
	elif diff > window:
		hit = Hit.GULP
		_sound(hit)
	else:
		hit = Hit.PERFECT if absf(diff) <= 0.042 else Hit.CLOSE
		if latency > 0.055:
			reply_at = maxf(0, 30.0 / TEMPO[index] - latency - diff)
		elif not preview:
			_sound(hit)
		if not preview:
			index += 1
			misses = 0
			if index == TEMPO.size() and not earned:
				earned = true
				fruit.show()
				room.player.special_orange_taken.emit(fruit)
				queue_redraw()
		return
	misses += 1

func _physics_process(dt: float) -> void:
	age += dt
	if state == State.ROOM:
		near_time = near_time+dt if _near() and absf(room.player.velocity.x)<6 else 0.0
		if not called and is_instance_valid(room.player) and room.player.position.distance_to(position) < 128:
			called = true
			age = 0
			_load_bank()
			_sound(Hit.BONK,-11)
		queue_redraw()
		return
	# 走动、起跳、后坐力和离开灯台都能自然中止，不锁移动和菜单。
	if not _near() or room.player.position.distance_to(stand)>4.0 or (state==State.READY and age>9.0):
		leave()
		return
	if state in [State.DEMO,State.AIR]:
		var diff := _clock()-duration()
		if state == State.DEMO and diff >= 0:
			_catch(0)
		elif diff > WINDOW[index / 5]:
			_catch(diff)
	elif state == State.RESULT:
		if reply_at >= 0 and age >= reply_at:
			_sound(Hit.BONK if hit == Hit.EARLY else (Hit.SHINE if hit == Hit.PERFECT else Hit.ANSWER))
			reply_at = -1
		if age >= (1.05 if hit in [Hit.EARLY,Hit.GULP] else 0.8):
			age = 0
			if index == TEMPO.size():
				state = State.BOW
				_sound(Hit.CODA)
			else:
				state = State.READY
	elif state == State.BOW and age > 2.2:
		leave()
	queue_redraw()

const MOUTH := Vector2(0,-3)

func _pearl(p: Vector2, size := 10) -> void:
	draw_texture_rect_region(SHEET,Rect2((p-Vector2.ONE*size/2).round(),Vector2.ONE*size),Rect2(0,36,12,12))

func _spark(p: Vector2, size: int) -> void:
	draw_texture_rect_region(SHEET,Rect2((p-Vector2.ONE*size/2).round(),Vector2.ONE*size),Rect2(14,36,12,12))

func _draw() -> void:
	var flying := state in [State.DEMO,State.AIR]
	var t := _clock() if flying else age
	var phase := fmod(t,2.5)
	var hop := sin(phase*PI/0.8) if phase<0.8 else 0.0
	var pose := 0
	if state==State.ROOM and near_time<0.28 and hop<0.02:
		pose = 2
	elif flying:
		pose = 1
	elif state == State.RESULT:
		if hit==Hit.GULP:
			pose = 6 if age>0.32 and age<0.62 else 1
		else:
			pose = 2 if age<0.21 else (3 if age<0.34 else (5 if hit==Hit.EARLY else 4))
	elif state==State.BOW:
		pose = 4
	draw_texture_rect_region(SHEET,Rect2(-12,-7,24,18),Rect2(pose%4*24,pose/4*18,24,18))
	if state==State.ROOM:
		if not earned or near_time>0.28:
			_pearl(MOUTH-Vector2(0,hop*16))
		if near_time>=0.38:
			Keys.draw_keycap(self,Vector2(-6,-34),"E",1,MINT)
		return
	# 六颗小水泡只在示范、换速和连续失手时标拍。珍珠在暗中消失，不以轨迹泄露落点。
	var nose := (stand-position+Vector2(0,-16)).round()
	if flying:
		if t<0.17:
			_pearl((MOUTH if preview else nose)-Vector2(0,t*166),10-roundi(t*36))
		if preview or misses>=2 or index in [0,5,7,10,12]:
			var beat := floori(t * TEMPO[index] / 60.0)
			for i in 6:
				_pearl(Vector2(-20+i*7,-29),8 if i==beat else (5 if i<beat else 3))
	elif state==State.READY:
		_pearl(nose)
		Keys.draw_keycap(self,Vector2(-6,-29),"E",1,GOLD)
	elif state==State.RESULT:
		if hit==Hit.EARLY:
			if t<0.52:
				_pearl(MOUTH-Vector2(0,maxf(0,(0.18-t)*135)+13*absf(sin(11*maxf(0,t-0.18)))))
			for i in 2:
				_spark(Vector2(cos(t*9+i*PI)*10,-12+sin(t*9+i*PI)*4),7)
		elif hit==Hit.GULP:
			if t<0.14:
				_pearl(MOUTH-Vector2(0,24-t*175))
			elif t>0.32 and t<0.74:
				_pearl(MOUTH-Vector2(0,(t-0.32)*65),5)
		else:
			var u := clampf((t-0.18)/0.44,0,1)
			if index<TEMPO.size():
				_pearl(MOUTH.lerp(nose,u)-Vector2(0,48*u*(1-u)))
			if t<0.32:
				for i in (7 if hit==Hit.PERFECT else 4):
					_spark(MOUTH+Vector2.from_angle(i*2.4)*(8+t*40),8-roundi(t*17))
			if preview:
				Keys.draw_keycap(self,Vector2(-6,-29),"E",1,GOLD)
	if index==TEMPO.size():
		var rise := clampf(t/0.4,0,1) if state==State.RESULT else 1.0
		draw_texture_rect(Art.texture_for(fruit.get_meta("variant")),Rect2(-8,-10-roundf(18*rise),16,16),false)
	elif not flying:
		for i in index:
			_pearl(Vector2(-24+3*i+3*(i/5),14),4)

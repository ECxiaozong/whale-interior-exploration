extends Node2D
## 静息廊。八拍后伸手，第三位歌者会在大家散场时再扔一次。
const Pulse := preload("res://scripts/act4_pulse_fx.gd")
const Record := preload("res://scripts/act4_tide_record.gd")
const Recital := preload("res://scripts/act4_recital.gd")
const Keys := preload("res://scripts/pixel_keycap_fx.gd")
const FRIEND := Recital.PEARL
const FLIGHT := 8 * 2 * Pulse.STEP
const WINDOW := 0.10
const MINT := Color("#88ffe7")
const GOLD := Color("#ffe698")
enum Mode { IDLE, DEMO, READY, AIR, CAUGHT, DROPPED, BOW }
var mode := Mode.IDLE
var round_no := 0
var misses := 0
var perfect := false
var friend := false
var age := 0.0
var early := false
var origin: Vector2
var hand: Vector2
var latency := 0.0
var backing := AudioStreamPlayer.new()
var hits: Array[AudioStreamWAV] = []
var ping := AudioStreamPlayer.new()
var builder := Thread.new()
static var beds: Array[AudioStreamWAV] = []
@onready var room = get_parent()
@onready var choir = room.get_node("HeartChoir")
@onready var music = get_node("/root/AudioManager")

# 单段音频，同一采样时基。保留末尾静音，判定时音频游标仍然有效。
static func _arrange() -> Array[AudioStreamWAV]:
	var clips: Array[AudioStreamWAV] = []
	var kick := Pulse.make_hit(2).data
	var clap := Pulse._percussion(true)
	var hat := Pulse._percussion(false)
	var low := Record._key(36,true)
	var fifth := Record._key(43,true)
	var notes := {}
	for pitch in [60,63,67,70,72]:
		notes[pitch] = Record._key(pitch,false)
	for n in 6:
		var mix := PackedFloat32Array()
		mix.resize(roundi((FLIGHT+0.65)*Pulse.MIX_RATE))
		Record._lay(mix,0,Pulse.make_hit(3).data,0.65)
		for i in (8 if n<4 else (2 if n==4 else 0)):
			if i%2 == 0 and (n != 3 or i%4 == 0):
				Record._lay(mix,i*2,kick,0.63)
			if (i%2 == 1 and n!=3) or (n==3 and i%4==2):
				Record._lay(mix,i*2,clap,0.55)
			Record._lay(mix,i*2,hat,0.20)
			if n != 3:
				Record._lay(mix,i*2+(1.22 if n==2 else 1.0),hat,0.13)
			if n<=1 or n==4:
				Record._lay(mix,i*2,low if i%4<3 else fifth,0.41)
		if n == 0:
			for pair in [[0,60],[2,67],[3,70],[6,63],[8,60],[10,67],[11,72],[14,70]]:
				Record._lay(mix,pair[0],notes[pair[1]],0.32,2.5)
		elif n == 2:
			for slot in [0,3,5,7.5,9,11,14]:
				Record._lay(mix,slot,low if slot in [0,5,9,14] else fifth,0.57)
		elif n == 3:
			for i in 6:
				Record._lay(mix,i*8.0/3.0,fifth if i%3 else low,0.51)
		clips.append(Record._wav(mix,false))
	return clips

func _ready() -> void:
	z_index = 5
	material = choir.material
	origin = choir.seats.back()
	latency = AudioServer.get_output_latency()
	for i in 4:
		hits.append(Pulse.make_hit(i))
	for p in [backing,ping]:
		p.bus = &"Feedback"
		p.volume_db = -6
		add_child(p)
	if beds.is_empty():
		builder.start(_arrange)

func _exit_tree() -> void:
	if builder.is_started():
		beds = builder.wait_to_finish()
	if mode != Mode.IDLE:
		music.set_listening(false)

func restore(records: Dictionary) -> void:
	friend = Recital.unlocked(records,FRIEND)

func _near() -> bool:
	var hero = room.player
	return not room.exiting and hero.is_on_floor() and absf(hero.position.x-origin.x)<27 and absf(hero.position.y-origin.y)<55 and hero.interaction_target()==null

func _toss(demo: bool) -> void:
	choir.solo = true
	music.set_listening(true,0.0)
	age = 0
	mode = Mode.DEMO if demo else Mode.AIR
	early = false
	backing.stream = beds[0 if demo else round_no]
	backing.play()

func _clock() -> float:
	if DisplayServer.get_name()=="headless" or not backing.playing:
		return age
	return maxf(age,backing.get_playback_position()+AudioServer.get_time_since_last_mix()-latency)

func _sound(index: int) -> void:
	ping.stream = hits[index]
	ping.play()

func can_play() -> bool:
	return mode in [Mode.READY,Mode.AIR] and _near()

func press() -> void:
	if mode == Mode.READY:
		_toss(false)
		return
	if early:
		return
	var diff := _clock()-FLIGHT
	if diff < -WINDOW:
		early = true
	elif diff <= WINDOW:
		perfect = absf(diff)<=0.035
		misses = 0
		round_no += 1
		mode = Mode.CAUGHT
		age = 0
		_sound(1 if perfect else 0)
		if round_no == beds.size():
			room._unlock_channel(FRIEND)
			friend = true
			room.pixel_burst(room,hand,GOLD,-36.0)

func _physics_process(dt: float) -> void:
	if builder.is_started() and not builder.is_alive():
		beds = builder.wait_to_finish()
	if beds.is_empty() or not is_instance_valid(room.player):
		return
	if not _near():
		age = 0
		choir.turned = false
		if mode != Mode.IDLE:
			backing.stop()
			music.set_listening(false)
			choir.solo = false
			choir.reaction = 0.0
			mode = Mode.IDLE
			queue_redraw()
		return
	hand = room.player.position+Vector2(8*room.player.facing,-13)
	age += dt
	choir.turned = round_no==5 and mode in [Mode.AIR,Mode.BOW]
	choir.reaction = maxf(0.0,1.0-2.0*age) if mode==Mode.CAUGHT else 0.0
	match mode:
		Mode.IDLE:
			if age<0.4 or absf(room.player.velocity.x)>5:
				return
			misses = 0
			round_no = 5 if friend else 0
			_toss(not friend)
		Mode.AIR,Mode.DEMO:
			if DisplayServer.get_name()!="headless" and backing.playing:
				age = maxf(0,backing.get_playback_position()+AudioServer.get_time_since_last_mix()-latency)
			if mode==Mode.DEMO and age>=FLIGHT:
				_sound(1)
				mode = Mode.READY
				age = 0
			elif mode==Mode.AIR and age>=FLIGHT+(0.0 if early else WINDOW):
				_sound(2)
				mode = Mode.DROPPED
				misses += 1
				age = 0
		Mode.CAUGHT:
			if round_no==6 and age>=0.16 and age-dt<0.16:
				_sound(3)
			if age>0.55:
				age = 0
				mode = Mode.BOW if round_no>=5 else Mode.READY
		Mode.BOW:
			if round_no==5 and age>1.15:
				_toss(false)
			elif round_no==6 and age>1.2:
				round_no = 0
				mode = Mode.READY
				music.set_listening(false)
				choir.solo = false
		Mode.DROPPED:
			if age>0.72:
				mode = Mode.READY
				age = 0
				if misses%3==0:
					_toss(true)
	queue_redraw()

func _draw() -> void:
	if mode==Mode.IDLE or not choir.solo:
		return
	var palm := origin+Vector2(10,1)
	var ball := hand
	var tint := MINT
	var high := false
	match mode:
		Mode.DEMO, Mode.AIR:
			var u := clampf(age/FLIGHT,0,1)
			var base := palm if mode==Mode.DEMO else hand
			var start := palm if mode==Mode.DEMO or round_no==5 else hand
			ball = start.lerp(base,u)-Vector2(0,4*u*(1-u)*(310 if mode==Mode.DEMO or round_no<2 else 3150))
			high = ball.y < -5
		Mode.READY:
			ball = palm.lerp(hand,smoothstep(0,0.38,age)) if round_no==0 else hand
			Keys.draw_keycap(self,hand+Vector2(-5,-21),"E",1.0,MINT)
		Mode.DROPPED:
			ball += Vector2(age*24,10-absf(sin(age*9))*(1-age)*21)
			tint = Color("#ff9086")
		Mode.CAUGHT:
			tint = GOLD if perfect else MINT
			for i in 7:
				var offset := Vector2.from_angle(TAU*i/7)*age*37
				draw_rect(Rect2((hand+offset).round(),Vector2.ONE),Color(tint,maxf(0,1-2*age)))
		Mode.BOW:
			ball = hand.lerp(palm,smoothstep(0,0.36,age))
	draw_rect(Rect2(palm-Vector2(2,0),Vector2(5,2)),MINT)
	draw_rect(Rect2(hand+Vector2(-3,1),Vector2(6,2)),Color("#abddea"))
	if early and mode==Mode.AIR:
		draw_rect(Rect2(hand-Vector2(2,2),Vector2(4,4)),Color("#abddea"))
	if high:
		return
	ball = ball.round()-Vector2(0,3)
	draw_rect(Rect2(ball-Vector2(2,3),Vector2(5,7)),tint.darkened(0.35))
	draw_rect(Rect2(ball-Vector2(3,2),Vector2(7,5)),tint)
	draw_rect(Rect2(ball-Vector2(1,2),Vector2(2,2)),Color.WHITE)

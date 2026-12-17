extends Node2D
## 留在主路上的声部。播放器共用十六拍的游标，临近时才接手房间音乐。
const Recital := preload("res://scripts/act4_recital.gd")
const Ensemble := preload("res://scripts/act4_ensemble.gd")
var side := 0
var active := false
var found := false
var track := Ensemble.new()
var beat := 0.0
var period := 0.0
var latency := 0.0
var loops := 0
var previous := 0.0
@onready var room = get_parent()
@onready var hero = room.player
@onready var audio = get_node("/root/AudioManager")

func _ready() -> void:
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	z_index = 3
	add_child(track)
	period = Ensemble.SUITES[side][0].get_length()/16.0
	latency = AudioServer.get_output_latency()

func restore(records: Dictionary) -> void:
	found = Recital.unlocked(records,Recital.FLIPS[side])

func collect(at: Vector2) -> void:
	if found:
		return
	found = true
	room._unlock_channel(Recital.FLIPS[side])
	room.pixel_burst(room,at,Recital.COLORS[side],-24.0)

func listen(on: bool) -> void:
	if on==active:
		return
	active = on
	audio.set_listening(on,0.0)
	if on:
		beat = 0
		loops = 0
		previous = 0
		track.start(side,true)
		track.volume_db = -80
	else:
		track.stop()
		track.stop_parts()

func _exit_tree() -> void:
	if active:
		audio.set_listening(false)

func advance(dt: float) -> void:
	if DisplayServer.get_name()=="headless":
		beat += dt/period
		return
	var cursor := track.get_playback_position()
	if previous-cursor>1.0:
		loops += 1
	previous = cursor
	var now := cursor+AudioServer.get_time_since_last_mix()-latency
	beat = maxf(beat,loops*16+minf(now/period,16))

func mix(gains: Array, dt: float, speed := 4.0) -> void:
	for i in gains.size():
		var voice: AudioStreamPlayer = track if i==0 else track.voices[i-1]
		var gain := move_toward(db_to_linear(voice.volume_db+6),gains[i],dt*speed)
		voice.volume_db = -6+linear_to_db(maxf(0.0001,gain))

func pixel(p: Vector2,w: int,h: int,c: Color) -> void:
	draw_rect(Rect2(p.round(),Vector2(w,h)),c)

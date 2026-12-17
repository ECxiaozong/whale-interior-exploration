extends Node2D
## 共用房间音轨和节拍。窗口以秒计，错拍和周期以拍计。
const Instruments := preload("res://scripts/act4_instruments.gd")
const BEAT := 60.0 / 96.0
const GOLD := Color("#ffd679")
const MINT := Color("#7bffe5")
const PEAK := Color("#fff4d2")
@onready var room = get_parent()
@onready var hero = room.player
@onready var music = get_node("/root/AudioManager")
@onready var fields: Dictionary = get_meta("fields")
@onready var size: Vector2 = get_meta("size")
var flash := 0.0
var perfect := false
var voices: Array[AudioStreamPlayer] = []

func _ready() -> void:
	z_index = 2
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink

func delta_sec() -> float:
	var now: float = music.beat_clock()
	if now < 0.0 or DisplayServer.get_name() == "headless":
		now = room.elapsed
	var beats: float = now / BEAT - fields.beat_offset
	var half: float = fields.beat_stride * 0.5
	return (fposmod(beats + half, fields.beat_stride) - half) * BEAT

func play_note(clip: AudioStream, db: float, pitch := 1.0) -> void:
	var voice: AudioStreamPlayer
	for candidate in voices:
		if not candidate.playing:
			voice = candidate
			break
	if not voice:
		voice = AudioStreamPlayer.new()
		voice.bus = &"HeartChamber"
		add_child(voice)
		voices.append(voice)
	voice.stream = clip
	voice.volume_db = db
	voice.pitch_scale = pitch
	voice.play()

func miss() -> void:
	play_note(Instruments.note("rest", 0), -19.0, 0.62)
	room.pixel_burst(self, Vector2.ZERO, Color("#d97874"), 44.0)

func accent(score: String, index: int, delta: float) -> void:
	flash = 0.28
	perfect = absf(delta) <= 0.055
	play_note(Instruments.note(score, index), -3.0)
	if perfect:
		play_note(Instruments.overtone_ping(score, index), -6.0)
	room.pixel_burst(self, Vector2.ZERO, GOLD if perfect else MINT, -28.0)
	var arteries := room.get_node_or_null("Act4ArteryFX")
	if arteries:
		arteries.trigger_resonance(hero.body_rect().get_center(), global_position, perfect)
	var game := get_tree().current_scene
	if game and game.has_method("shake_camera"):
		game.shake_camera(1.6 if perfect else 1.0, 0.08)

func _physics_process(dt: float) -> void:
	flash = maxf(0.0, flash - dt)
	queue_redraw()

func corners(half: Vector2, tint: Color) -> void:
	for x in [-1, 1]:
		for y in [-1, 1]:
			var p := (half * Vector2(x,y)).round()
			draw_rect(Rect2(p - Vector2(3 if x > 0 else 0,0), Vector2(4,1)), tint)
			draw_rect(Rect2(p - Vector2(0,3 if y > 0 else 0), Vector2(1,4)), tint)

func sparks() -> void:
	if not perfect or flash <= 0.0:
		return
	for sign_x in [-1,1]:
		var p := Vector2(sign_x * roundi(20 - flash * 36), -7 * sign_x)
		var r := ceili(flash * 15)
		draw_rect(Rect2(p - Vector2(r,0), Vector2(2*r+1,1)), GOLD)
		draw_rect(Rect2(p - Vector2(0,r), Vector2(1,2*r+1)), MINT)
		draw_rect(Rect2(p,Vector2.ONE), PEAK)

extends Control
## 三烛门首次通关。所有位移与停顿只作用在演出自己的 320×180 画布上。
signal finished
const LIGHTS := ["candle_sync:a5_21_from_a5_19", "candle_sync:a5_21_from_a5_22", "candle_sync:a5_21_from_a5_16"]
const Whale3DPixelRig := preload("res://scripts/whale_3d_pixel_rig.gd")
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const Resonance := preload("res://scripts/title_resonance.gd")
const HERO := preload("res://assets/sprites/hippo_base_sheet.png")
const GROVE := preload("res://assets/environment/parallax/act5_brain/bg_far.png")
const ARCH := preload("res://assets/environment/parallax/act5_brain/bg_mid.png")
const NIGHT := Color("#040712")
const BLOOD := Color("#ff1735")
const BONE := Color("#fff0db")
const FRAME := Vector2(320, 180)
const TIDE := 127
const PULSES := [0.86, 1.19, 1.52]
const EMERGE := 2.6
const ROAR := 4.12
const LUNGE := 6.2
const CLENCH := 6.72
const SNAP := 6.93
const BLACKOUT := 7.10
const CARD := 7.8
const DURATION := 12.0

var elapsed := 0.0
var whale: Whale3DPixelRig
var _pulse := Resonance.new()
var _echo := Sprite2D.new()
var _stage := Node2D.new()
var _front := Node2D.new()
var _done := false
var _audio: Node
var _glow: Texture2D

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	_glow = Atmosphere.light_texture()
	_audio = get_node("/root/AudioManager")
	_audio.set_listening(true, 0.18)
	_audio.effect("mirror_turn", -5.0)
	_pulse.prepare(true)
	add_child(_pulse)
	add_child(_stage)
	_stage.draw.connect(_draw_mirror)
	# 先建好独立三维通道，突袭起点只改变姿态，不在冲刺途中建网格。
	whale = Whale3DPixelRig.new()
	whale.mode = Whale3DPixelRig.WRAITH
	whale.canvas_size = Vector2i(352, 212)
	whale.position = FRAME / 2
	whale.hide()
	_stage.add_child(_echo)
	_stage.add_child(whale)
	whale.set_process(false)
	_echo.texture = whale.sprite.texture
	# 通道红值编码骨面亮度。残影只取轮廓，咬合闪帧直接反转骨面明暗。
	var negative := ShaderMaterial.new()
	negative.shader = Shader.new()
	negative.shader.code = """
		shader_type canvas_item;
		varying vec4 tint;
		void vertex() { tint = COLOR; }
		void fragment() {
			vec4 bone = texture(TEXTURE, UV);
			COLOR = vec4(tint.rgb * (1.0 - bone.r), tint.a * bone.a);
		}
	"""
	_echo.material = negative
	_stage.add_child(_front)
	_front.draw.connect(_draw_foreground)
	resized.connect(_resize_stage)
	_resize_stage()
	_update_shot()

func _resize_stage() -> void:
	_stage.scale = size / FRAME

func _input(event: InputEvent) -> void:
	if elapsed < CARD or _done or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton:
		get_viewport().set_input_as_handled()
		_finish()

func _finish() -> void:
	if _done:
		return
	_done = true
	set_process(false)
	set_process_input(false)
	finished.emit()

func _process(delta: float) -> void:
	if _done:
		return
	var before := elapsed
	elapsed += delta
	for i in PULSES.size():
		if before < PULSES[i] and elapsed >= PULSES[i]:
			_pulse.play_note(i % 2, -3.0 + i)
	if before < PULSES[2] and elapsed >= PULSES[2]:
		_audio.effect("bill_inhale", -4.0)
	if before < ROAR and elapsed >= ROAR:
		_audio.effect("whale_ghost_roar", 2.0)
	if before < SNAP and elapsed >= SNAP:
		_pulse.stop()
		_audio.stop_all()
		_audio.effect("teeth_snap", 3.0)
	_update_shot()
	if elapsed >= DURATION:
		_finish()

func _update_shot() -> void:
	whale.visible = elapsed >= EMERGE and elapsed < BLACKOUT
	_echo.hide()
	_stage.queue_redraw()
	_front.queue_redraw()
	# 咬合后定住颌骨和水花，冲击震动仍有短促余波。
	var t := minf(elapsed, SNAP)
	var rush := smoothstep(LUNGE, CLENCH, t)
	var shock := float(elapsed >= SNAP) * (1.0 - smoothstep(SNAP, BLACKOUT, elapsed))
	var tremor := smoothstep(0.5, 2.5, t) * (0.7 + smoothstep(ROAR, LUNGE, t) * 1.4)
	var shake := (tremor + 2.0 * rush + 6.0 * shock) if elapsed < BLACKOUT else 0.0
	_stage.position = (Vector2(sin(91 * elapsed), sin(127 * elapsed)) * shake).round() * _stage.scale
	if not whale.visible:
		return
	var approach := smoothstep(EMERGE, LUNGE, t)
	var bite := smoothstep(CLENCH, SNAP, t)
	whale.swim_phase = (t - EMERGE) * 1.85 + rush
	whale.turn = 0.14 * (1.0 - approach) + 0.08 * rush
	whale.yaw = lerpf(-115, -164, approach) + 21 * rush
	whale.pitch = lerpf(13, -3, approach) - 4 * rush
	whale.roll = lerpf(-7, 4, approach) - 9 * rush + 5 * bite
	whale.gape = smoothstep(3.91, 5.92, t) * (1.0 - bite)
	# 远处先看全身，最后半秒把镜头焦点从脊椎推进到上下颌之间。
	whale.view_height = lerpf(320, 110, approach) - 67 * rush
	whale.focus = Vector3(25, -21, 0).lerp(Vector3(-4, -3, 0), approach).lerp(
		Vector3(-18, -10 + 6 * bite, 0), rush)
	whale.modulate.a = smoothstep(EMERGE, 3.75, t)
	whale.apply_pose()
	# 残影复用本帧骨骼与描边，不再渲染一套模型。
	_echo.visible = t >= ROAR and t < CLENCH
	_echo.position = whale.position - Vector2(5 + roundf(12 * rush), 3 + roundf(5 * rush))
	_echo.modulate = Color(BLOOD, 0.22 + 0.18 * rush)
	if t >= SNAP:
		whale.modulate.a = 0.0
		_echo.show()
		_echo.position = whale.position
		_echo.modulate = BONE.lerp(BLOOD, 1.0 - shock)

func _halo(layer: Node2D, center: Vector2, radius: Vector2, color: Color) -> void:
	layer.draw_texture_rect(_glow, Rect2((center - radius).round(), radius * 2), false, color)

func _draw_mirror() -> void:
	if elapsed >= BLACKOUT:
		_stage.draw_rect(Rect2(Vector2.ZERO, FRAME), Color.BLACK)
		return
	var t := minf(elapsed, SNAP)
	var red := smoothstep(0.85, EMERGE, t)
	var rush := smoothstep(ROAR, CLENCH, t)
	_stage.draw_rect(Rect2(-16, -16, 352, 212), NIGHT)
	var tint := Color("#97c5ff").lerp(Color("#fa5376"), red)
	_stage.draw_texture(GROVE, Vector2.ZERO, tint)
	_stage.draw_texture(ARCH, Vector2.ZERO, tint)
	_halo(_stage, Vector2(136, 67), Vector2(171, 129), Color(BLOOD, red * (0.31 + 0.55 * rush)))
	for i in 78:
		var pos := Vector2((i * 137) % 320, floorf(fposmod(i * 41 - t * (3 + i % 6), TIDE)))
		_stage.draw_rect(Rect2(pos, Vector2.ONE), Color(tint, 0.4 + 0.32 * sin(t * 3 + i)))
	# 逐行翻转树冠，越深相位差越大。
	for y in range(0, 66):
		var dx := roundi(sin(t * 5 + y * 0.4) * (1 + y * 0.07 + rush * 5))
		_stage.draw_texture_rect_region(GROVE, Rect2(dx, TIDE + y, 320, 1),
			Rect2(0, TIDE - 1 - y, 320, 1), Color(tint, 0.53 - y * 0.008))
	for i in 104:
		var depth := (i * 17 + floori(i * i / 7.0)) % 43
		var x := fposmod(i * 107 + sin(t * 4 + i) * 6, 320)
		_stage.draw_rect(Rect2(roundf(x), TIDE + depth, 2 + i % 16, 1),
			Color(Color("#96deff").lerp(BLOOD, red), (0.53 - depth * 0.011) * (0.7 + 0.3 * sin(t * 6 + i))))
	for i in 3:
		_draw_flame(i, t)

func _draw_flame(i: int, t: float) -> void:
	var fade := 1.0 - smoothstep(2.65, 4.15, t)
	if fade <= 0:
		return
	var change := smoothstep(PULSES[i] - 0.12, PULSES[i] + 0.19, t)
	var fire := Color("#c377ff").lerp(BLOOD, change)
	var p := Vector2(89 + i * 56, 76 - (i % 2) * 26 + 2 * sin(t * 3 + i))
	p = p.lerp(Vector2(129, 59), smoothstep(2.22, 3.52, t)).round()
	_halo(_stage, p, Vector2(43, 55), Color(fire, fade * 0.88))
	for j in 22:
		var dx := roundi(sin(j * 0.35 + 9 * t + i) * (1 + 0.12 * j))
		var width := 1 + floori(3 * (1 - j / 22.0))
		_stage.draw_rect(Rect2(p.x + dx - width, p.y - j + 2, width * 2, 1), Color(fire, fade * (1 - j / 22.0)))
		_stage.draw_rect(Rect2(p.x + dx * 2 - width, TIDE + j * 2, width * 3, 1), Color(fire, fade * (0.8 - j * 0.036)))
	_stage.draw_rect(Rect2(p.x - 1, p.y - 6, 2, 10), Color(BONE, fade))
	_stage.draw_rect(Rect2(p.x - 6, p.y - 1, 12, 1), Color(BONE, fade))

func _draw_foreground() -> void:
	if elapsed >= BLACKOUT:
		if elapsed >= CARD:
			_draw_card()
		return
	var t := minf(elapsed, SNAP)
	var rush := smoothstep(ROAR, CLENCH, t)
	if rush > 0:
		for i in 57:
			var x := roundf(fposmod(i * 113 + (t - ROAR) * (145 + 27 * (i % 9)), 390) - 55)
			var y := (i * 61) % 180
			var width := roundf((6 + i % 23) * rush)
			_front.draw_rect(Rect2(x, y, width, 1), Color(BLOOD if i % 4 else BONE, rush * (0.14 + 0.07 * (i % 5))))
	if t < CLENCH + 0.1:
		_draw_hero(t)
	if elapsed < 0.45:
		_front.draw_rect(Rect2(-16, -16, 352, 212), Color(NIGHT, 1.0 - smoothstep(0, 0.45, t)))
	if elapsed >= SNAP:
		var flash := smoothstep(SNAP, BLACKOUT, elapsed)
		_front.draw_rect(Rect2(-16, -16, 352, 212), Color(BONE.lerp(BLOOD, flash), 0.48 - flash * 0.29))

func _draw_hero(t: float) -> void:
	var pull := smoothstep(6.06, CLENCH + 0.1, t)
	var pivot := Vector2(262, TIDE - 14).lerp(Vector2(173, 91), pull)
	pivot.y -= 6 * sin(pull * PI) + 4 * sin(PI * smoothstep(1.43, 1.76, t))
	pivot = pivot.round()
	var frame := int(t * 6) % 4
	var row := 64 if pull > 0.1 else 0
	var facing := -1 if t > PULSES[2] else 1
	var light := Color("#86edff").lerp(BONE, pull)
	_halo(_front, pivot, Vector2(32, 32), Color(light, 0.42))
	if pull > 0.0:
		for i in 27:
			var age := fposmod((t - 6.06) * 2.3 + 0.06 * (i % 6), 1.0)
			var x := 262 + (i % 2 * 2 - 1) * age * (14 + i % 23)
			var y := TIDE - age * (1.0 - age) * (32 + i * 3)
			_front.draw_rect(Rect2(roundf(x), roundf(y), 1, 2), Color(light, 0.62 * (1.0 - pull)))
	_front.draw_set_transform(pivot, 0, Vector2(facing, 1))
	for i in range(0, 24, 2):
		var dx := roundf(sin(t * 6 + i) * 2)
		_front.draw_texture_rect_region(HERO, Rect2(-16 + dx, 2 * (TIDE - pivot.y) + i - 14, 32, 1),
			Rect2(frame * 32, row + 29 - i, 32, 1), Color(light, (0.52 - i * 0.021) * (1.0 - pull)))
	_front.draw_texture_rect_region(HERO, Rect2(-16, -16, 32, 32), Rect2(frame * 32, row, 32, 32))
	_front.draw_set_transform(Vector2.ZERO)

# 每行九位，字肩与衬线留出骨白高光，下沿沉入暗红。
const GLYPHS := {
	"G": [0x07e,0x0c3,0x183,0x180,0x180,0x19f,0x186,0x186,0x186,0x0c6,0x07c],
	"A": [0x038,0x038,0x06c,0x06c,0x0c6,0x0c6,0x0fe,0x183,0x183,0x183,0x1c7],
	"M": [0x1c7,0x1c7,0x1ef,0x1ab,0x1bb,0x193,0x193,0x183,0x183,0x183,0x1c7],
	"E": [0x1ff,0x0c3,0x0c0,0x0c4,0x0c4,0x0fc,0x0c4,0x0c4,0x0c0,0x0c3,0x1ff],
	"O": [0x07c,0x0c6,0x183,0x183,0x183,0x183,0x183,0x183,0x183,0x0c6,0x07c],
	"V": [0x1c7,0x183,0x183,0x183,0x0c6,0x0c6,0x06c,0x06c,0x038,0x038,0x010],
	"R": [0x1fc,0x0c6,0x0c3,0x0c3,0x0c6,0x0fc,0x0d8,0x0cc,0x0c6,0x0c3,0x1c3],
}

func _draw_card() -> void:
	var t := elapsed - CARD
	var fade := 1.0 - smoothstep(11.38, DURATION, elapsed)
	for i in 8:
		var age := t - i * 0.12
		if age <= 0:
			break
		var reveal := smoothstep(0, 0.37, age)
		var rows: Array = GLYPHS["GAMEOVER"[i]]
		var x := 64 + i * 23 + (13 if i >= 4 else 0)
		var y := 78 + roundi((1 - reveal) * 4 * sin(age * 46 + i))
		for j in rows.size():
			var tone := BONE.lerp(Color("#b34544"), pow(j / 10.0, 2))
			var color := Color(BLOOD.lerp(tone, reveal), fade * reveal)
			for k in 9:
				if rows[j] & (1 << (8 - k)):
					_front.draw_rect(Rect2(x + k * 2, y + j * 2 + 1, 2, 2), Color("#651226", color.a))
					_front.draw_rect(Rect2(x + k * 2, y + j * 2, 2, 2), color)
	for i in 3:
		var ember := smoothstep(0, 0.6, t) * (1 - smoothstep(2.1 + i * 0.4, 2.9 + i * 0.4, t))
		var p := Vector2(144 + i * 16, 115 - (i % 2) * 2)
		_halo(_front, p, Vector2(16, 14), Color(BLOOD, ember * 0.6))
		_front.draw_rect(Rect2(p.x - 2, p.y, 5, 1), Color(BLOOD, ember))
		_front.draw_rect(Rect2(p.x, p.y - 2, 1, 5), Color(BONE, ember))

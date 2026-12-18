extends Control
## 从镜中遗骨到三点星光。只在首次穿过下层烛门时播放。
signal finished
const LIGHTS := ["candle_sync:a5_21_from_a5_19", "candle_sync:a5_21_from_a5_22", "candle_sync:a5_21_from_a5_16"]
const SPIRITS := [
	preload("res://assets/npc/spirits_and_skeletons/shrimp_spirit_sheet.png"),
	preload("res://assets/npc/spirits_and_skeletons/puffer_spirit_sheet.png"),
	preload("res://assets/npc/spirits_and_skeletons/octopus_spirit_sheet.png")
]
const COLORS := [Color("#ffac93"), Color("#89e6ff"), Color("#eda7fc")]
const SHORE := preload("res://assets/environment/parallax/act6_requiem/bg_far.png")
const WHALE := preload("res://assets/ui/title_distance.png")
const HERO := preload("res://assets/sprites/hippo_base_sheet.png")
const CREST := preload("res://assets/ui/title_crest.png")
const NIGHT := Color("#040712")
const GOLD := Color("#ffe7a0")
const DURATION := 17.0
var elapsed := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	get_node("/root/AudioManager").effect("altar_save_chime")

func _process(delta: float) -> void:
	var before := elapsed
	elapsed += delta
	if before < 5.0 and elapsed >= 5.0:
		get_node("/root/AudioManager").change_music("07_sky_garden")
	if before < 12.0 and elapsed >= 12.0:
		get_node("/root/AudioManager").effect("altar_save_chime", -4.0)
	if elapsed >= DURATION:
		set_process(false)
		finished.emit()
	queue_redraw()

func _star(pos: Vector2, color: Color, radius: int) -> void:
	pos = pos.round()
	draw_rect(Rect2(pos - Vector2(radius, 0), Vector2(radius * 2 + 1, 1)), color)
	draw_rect(Rect2(pos - Vector2(0, radius), Vector2(1, radius * 2 + 1)), color)
	draw_rect(Rect2(pos - Vector2.ONE, Vector2(3, 3)), Color(color, color.a * 0.42))

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, size / Vector2(320, 180))
	var t := elapsed
	var dawn := smoothstep(5.0, 8.0, t)
	var seal := smoothstep(11.6, 13.2, t)
	var frame := int(t * 5) % 4
	draw_rect(Rect2(0, 0, 320, 180), NIGHT)
	draw_texture(SHORE, Vector2.ZERO, Color(0.35 + dawn, 0.56 + 0.56 * dawn, 1, 0.34 + 0.66 * dawn))
	# 水线下降，鲸影从灯火下游过，潜回远海。
	var tide := roundf(91 + 47 * dawn)
	if dawn < 1:
		draw_rect(Rect2(0, tide, 320, 180 - tide), Color(NIGHT, (1 - dawn) * 0.83))
	for i in 90:
		var x := 32 + (i * 113) % 256
		var y := 8 + (i * 37) % 108
		var light := 0.5 + 0.5 * sin(t * 1.9 + i * 7.1)
		if y < tide - 5:
			draw_rect(Rect2(x, y, 1, 1), Color(GOLD, light * 0.75))
		if i < 58:
			var band := i % 12
			var ripple := sin(i * 1.2 + t * 2.4)
			var width := 1 + i % 9
			draw_rect(Rect2(x + roundi(4 * ripple), tide + band, width, 1),
				Color(GOLD if dawn > 0.5 else COLORS[1], light * (0.65 - band * 0.048)))
	# 鲸影只露出海面以上的部分，入水和出水时分别掀起水花。
	var crossing := clampf((t - 6.5) / 5.0, 0.0, 1.0)
	var whale_pos := Vector2(6 + 164 * crossing, 147 - 100 * 4 * crossing * (1 - crossing)).round()
	var exposed := clampf(tide - whale_pos.y, 0, 80)
	if exposed > 0:
		var visible_size := Vector2(144, exposed)
		draw_texture_rect_region(WHALE, Rect2(whale_pos, visible_size), Rect2(Vector2(0, 80), visible_size),
			Color(Color.WHITE, smoothstep(6.7, 7.8, t)))
	for side in 2:
		for i in 30:
			var age := t - (7.0 if side == 0 else 10.3) - i % 9 * 0.065
			if age < 0 or age > 1:
				continue
			var x := (99 if side == 0 else 224) + (i * 31 % 41 - 20) * (1 + age * 1.8)
			var y := tide - age * (44 + i * 17 % 50) + 95 * age * age
			if y <= tide:
				draw_rect(Rect2(roundf(x), roundf(y), 1, 2), Color(GOLD, 0.9 - age * 0.8))
	var hero_pos := Vector2(144, tide - 29)
	for i in range(1, 20, 2):
		var wobble := roundf(2.0 * sin(t * 4 + i * 0.6))
		draw_texture_rect_region(HERO, Rect2(144 + wobble, tide + i, 32, 1),
			Rect2(frame * 32, 29 - i, 32, 1), Color(COLORS[1], 0.35 - 0.016 * i))
	draw_texture_rect_region(HERO, Rect2(hero_pos, Vector2(32, 32)), Rect2(frame * 32, 0, 32, 32))
	draw_rect(Rect2(145, tide, 28, 1), Color(GOLD, 0.68))
	for i in 3:
		var rise := smoothstep(2.2 + 0.5 * i, 5.8 + 0.5 * i, t)
		var fade := smoothstep(0.15 + i * 0.35, 1.25 + i * 0.35, t) * (1 - smoothstep(0.45, 0.95, rise))
		var pos := Vector2(160 + (i - 1) * 65, 54 - 22 * (i % 2) + 3 * sin(t * 2 + i))
		var star := Vector2(160 + (i - 1) * 28, 27 - 9 * (i % 2))
		pos = pos.lerp(star, rise).round()
		var clip := Rect2(frame * 32, 0, 32, 32)
		draw_texture_rect_region(SPIRITS[i], Rect2(pos - Vector2(16, 16), Vector2(32, 32)), clip, Color(Color.WHITE, fade))
		clip.position.y = 128
		draw_texture_rect_region(SPIRITS[i], Rect2(pos.x - 16, 166 - pos.y, 32, 32), clip, Color(COLORS[i], fade * 0.67))
		_star(pos + Vector2(0, -18 * (1 - rise)), Color(COLORS[i].lerp(GOLD, rise), maxf(fade, rise)),
			2 + roundi(sin(t * 3 + i)))
	draw_texture(CREST, Vector2(85, 41), Color(Color.WHITE, seal))
	draw_rect(Rect2(0, 0, 320, 180), Color(NIGHT, 1.0 - smoothstep(0.0, 0.8, t) + smoothstep(15.7, DURATION, t)))

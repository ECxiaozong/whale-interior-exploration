extends Node2D
## 无字动物灵授能仪式（#11）：首次触碰能力祭坛时播放纯像素吸收光环，并在头顶展示无字方向图标引导。

const ICONS := preload("res://assets/ui/hud_icons_sheet.png")

var ability := "shrimp"
var altar_pos := Vector2.ZERO
var player: Node2D
var timer := 0.0
var cue_left := 4.8
var dismissed := false
var _glyph_tex: ImageTexture

func _get_arrow_glyph() -> ImageTexture:
	# 9x9 无字像素十字方向键小徽标（纯像素图，无文本）
	var rows := [
		"....H....",
		"...HHH...",
		"..H.H.H..",
		".H..c..H.",
		"HHccWccHH",
		".H..c..H.",
		"..H.H.H..",
		"...HHH...",
		"....H...."
	]
	var pal := {
		".": Color(0, 0, 0, 0),
		"H": Color("#7ef4ff"),
		"c": Color("#38a8cc"),
		"W": Color("#ffffff"),
	}
	var img := Image.create(9, 9, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 9:
		var r: String = rows[y]
		for x in 9:
			if pal.has(r[x]):
				img.set_pixel(x, y, pal[r[x]])
	return ImageTexture.create_from_image(img)

func setup(ab: String, a_pos: Vector2, p: Node2D) -> void:
	ability = ab.to_lower()
	altar_pos = a_pos
	player = p
	z_index = 25
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_glyph_tex = _get_arrow_glyph()
	if is_instance_valid(player) and player.has_signal("shot_fired"):
		player.shot_fired.connect(_on_ability_used)

func _on_ability_used(_dir: Vector2, _hit: Object, _recoil: bool) -> void:
	if ability == "shrimp":
		dismissed = true

func _process(dt: float) -> void:
	timer += dt
	if is_instance_valid(player):
		if ability == "puffer" and player.get("inflated"):
			dismissed = true
		elif ability == "octopus" and player.get("_hat"):
			dismissed = true
	if dismissed:
		cue_left = minf(cue_left, 0.25)
	if timer > 1.1:
		cue_left -= dt
	if cue_left <= 0.0:
		queue_free()
		return
	queue_redraw()

func _icon_cell() -> Vector2:
	match ability:
		"puffer":
			return Vector2(4, 1)
		"octopus":
			return Vector2(1, 2)
		_:
			return Vector2(1, 1)

func _tint_color() -> Color:
	match ability:
		"puffer":
			return Color("#ffd36b")
		"octopus":
			return Color("#cf8dff")
		_:
			return Color("#6cf5ff")

func _draw() -> void:
	if not is_instance_valid(player):
		return
	var p_center := player.global_position + Vector2(0.0, -14.0)
	var col := _tint_color()
	if timer <= 1.15:
		var k := clampf(timer / 1.15, 0.0, 1.0)
		var ring_r := lerpf(34.0, 4.0, k * k)
		var alpha := sin(k * PI) * 0.9
		for i in 12:
			var ang := float(i) * TAU / 12.0 + timer * 6.2
			var pt := p_center.lerp(altar_pos, maxf(0.0, 1.0 - k * 1.3)) + Vector2(cos(ang), sin(ang)) * ring_r
			draw_rect(Rect2(roundf(pt.x - 1.0), roundf(pt.y - 1.0), 2.0, 2.0), Color(col.r, col.g, col.b, alpha))
		var spirit_pos := altar_pos.lerp(p_center, clampf(k * 1.15, 0.0, 1.0)) + Vector2(0.0, -sin(k * PI) * 14.0)
		var s := 1.0 + 0.35 * sin(k * PI)
		draw_texture_rect_region(
			ICONS,
			Rect2(spirit_pos - Vector2(8.0 * s, 8.0 * s), Vector2(16.0 * s, 16.0 * s)),
			Rect2(_icon_cell() * 16.0, Vector2(16.0, 16.0)),
			Color(1, 1, 1, clampf(1.2 - k * 0.4, 0.0, 1.0))
		)
	else:
		var fade := clampf(cue_left / 0.45, 0.0, 1.0)
		var bob := roundf(sin(timer * 5.0) * 1.5)
		var anchor := p_center + Vector2(0.0, -18.0 + bob)
		draw_rect(Rect2(anchor - Vector2(19, 9), Vector2(38, 17)), Color(0.03, 0.06, 0.13, 0.86 * fade))
		draw_rect(Rect2(anchor - Vector2(19, 9), Vector2(38, 17)), Color(col.r, col.g, col.b, 0.78 * fade), false, 1.0)
		draw_texture_rect_region(
			ICONS,
			Rect2(anchor - Vector2(16, 6), Vector2(12, 12)),
			Rect2(_icon_cell() * 16.0, Vector2(16, 16)),
			Color(1, 1, 1, fade)
		)
		if _glyph_tex != null:
			draw_texture(_glyph_tex, anchor + Vector2(-2, -5), Color(1, 1, 1, fade))
		# 若为虾灵，附加“发射水炮箭头 + 反向反冲”无字微动画
		if ability == "shrimp":
			var phase := fmod(timer * 2.6, 1.0)
			var bx := anchor.x + 10.0 + roundf(phase * 5.0)
			draw_rect(Rect2(bx, anchor.y - 1.0, 3.0, 2.0), Color(col.r, col.g, col.b, (1.0 - phase) * fade))
			draw_rect(Rect2(anchor.x + 10.0, anchor.y - 1.0, 2.0, 2.0), Color(1.0, 1.0, 1.0, fade))

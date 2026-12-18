extends Node2D
## 动物灵授能仪式（#8 / #10）：聚光吸入双环 + 全清晰像素键帽教学卡（彻底告别抽象暗号）。

const ICONS := preload("res://assets/ui/hud_icons_sheet.png")
const Keycaps := preload("res://scripts/pixel_keycap_fx.gd")
const SHRIMP_TEX := preload("res://assets/environment/props/shrine_shrimp.png")

var ability := "shrimp"
var altar_pos := Vector2.ZERO
var player: Node2D
var timer := 0.0
var cue_left := 7.0
var dismissed := false
var _mat: CanvasItemMaterial

func setup(ab: String, a_pos: Vector2, p: Node2D) -> void:
	ability = ab.to_lower()
	altar_pos = a_pos
	player = p
	z_index = 26
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_mat = CanvasItemMaterial.new()
	_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = _mat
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
		cue_left = minf(cue_left, 0.45)
	if timer > 1.55:
		cue_left -= dt
	if cue_left <= 0.0:
		queue_free()
		return
	queue_redraw()

func _icon_cell() -> Vector2:
	match ability:
		"puffer": return Vector2(4, 1)
		"octopus": return Vector2(1, 2)
		_: return Vector2(1, 1)

func _tint_color() -> Color:
	match ability:
		"puffer": return Color("#ffd36b")
		"octopus": return Color("#cf8dff")
		_: return Color("#6cf5ff")

func _draw() -> void:
	if not is_instance_valid(player):
		return
	var p_center := player.global_position + Vector2(0.0, -14.0)
	var col := _tint_color()
	if timer <= 1.55:
		var k := clampf(timer / 1.55, 0.0, 1.0)
		var pulse_r := lerpf(38.0, 6.0, k * k)
		var ring_a := sin(k * PI) * 0.92
		var halo := roundf(lerpf(6.0, 40.0, k))
		draw_rect(Rect2(altar_pos.x - halo, altar_pos.y - 10.0 - halo, halo * 2.0, halo * 2.0), Color(col.r, col.g, col.b, (1.0 - k) * 0.16))
		for i in 16:
			var ang := float(i) * TAU / 16.0 + timer * 6.8
			var pt := altar_pos.lerp(p_center, clampf(k * 1.15, 0.0, 1.0)) + Vector2(cos(ang), sin(ang)) * pulse_r
			draw_rect(Rect2(roundf(pt.x - 1.0), roundf(pt.y - 1.0), 2.0, 2.0), Color(col.r, col.g, col.b, ring_a))
		var sp := altar_pos.lerp(p_center, smoothstep(0.1, 0.95, k)) + Vector2(0.0, -sin(k * PI) * 18.0)
		var sc := 1.15 + 0.4 * sin(k * PI)
		draw_texture_rect_region(ICONS, Rect2(sp - Vector2(8 * sc, 8 * sc), Vector2(16 * sc, 16 * sc)),
			Rect2(_icon_cell() * 16.0, Vector2(16, 16)), Color(1, 1, 1, clampf(1.3 - k * 0.35, 0.0, 1.0)))
	else:
		var fade := clampf(cue_left / 0.45, 0.0, 1.0)
		var bob := roundf(sin(timer * 4.5) * 1.5)
		var anchor := p_center + Vector2(0.0, -24.0 + bob)
		var arrows: bool = ability == "shrimp" and player.twin_stick_arrows
		var pw := 76.0 if arrows else 68.0 if ability == "shrimp" else 52.0
		var box := Rect2(anchor.x - pw * 0.5, anchor.y - 11.0, pw, 22.0)
		draw_rect(box, Color(0.03, 0.06, 0.13, 0.92 * fade))
		draw_rect(box, Color(col.r, col.g, col.b, 0.85 * fade), false, 1.0)
		draw_texture_rect_region(ICONS, Rect2(box.position + Vector2(4, 3), Vector2(14, 14)),
			Rect2(_icon_cell() * 16.0, Vector2(16, 16)), Color(1, 1, 1, fade))
		if arrows:
			# 方向键独立开炮。逐个点亮，先示范朝右破岩。
			var keys := ["UP", "DOWN", "LEFT", "RIGHT"]
			var beat := (timer - 1.55) / 0.72
			for i in keys.size():
				var pressed := (int(beat) + 3) % 4 == i and fmod(beat, 1.0) < 0.45
				Keycaps.draw_keycap(self, box.position + Vector2(21 + 13 * i, 5), keys[i], 1.0,
					Color("#ffe26d") if pressed else col, pressed, fade)
		elif ability == "shrimp":
			var pressed_j := fmod(timer, 1.0) < 0.25
			Keycaps.draw_keycap(self, box.position + Vector2(21, 5), "WASD", 1.0, Color("#a5f4ff"), false, fade)
			Keycaps.draw_glyph(self, box.position + Vector2(47, 8), "+", 1.0, Color(col.r, col.g, col.b, fade))
			Keycaps.draw_keycap(self, box.position + Vector2(52, 5), "J", 1.0, Color("#ffe26d"), pressed_j, fade)
		elif ability == "puffer":
			var pressed_k := fmod(timer, 1.2) < 0.35
			Keycaps.draw_keycap(self, box.position + Vector2(22, 5), "K", 1.0, Color("#ffd36b"), pressed_k, fade)
			Keycaps.draw_keycap(self, box.position + Vector2(36, 5), "F", 1.0, Color("#ffd36b"), pressed_k, fade)
		else:
			var held := fmod(timer, 1.4) < 0.9
			Keycaps.draw_keycap(self, box.position + Vector2(21, 5), "SHIFT", 1.0, Color("#cf8dff"), held, fade)

extends Node2D
const ICONS := preload("res://assets/ui/hud_icons_sheet.png")
var player
var flash_left := 0.0
var orange_lit := false
var special_count := 0

func _process(dt: float) -> void:
	flash_left = maxf(0.0, flash_left - dt)
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(player):
		return
	var heart_slots := maxi(1, int(ceil(float(player.health_limit) / 2.0)))
	for i in heart_slots:
		var hp := clampi(int(player.half_hearts) - i * 2, 0, 2)
		icon(Vector2(5 + i * 15, 4), Vector2(2 - hp, 0))
	var lit := [player.shrimp_unlocked, player.puffer_unlocked, player.octopus_unlocked]
	var cells := [Vector2(0, 1), Vector2(3, 1), Vector2(0, 2)]
	for i in 3:
		icon(Vector2(262 + i * 17, 4), cells[i] + (Vector2.RIGHT if lit[i] else Vector2.ZERO))
	var orange_x := 8 + heart_slots * 15
	var show_lit := orange_lit or special_count > 0
	# 未收集态采用与右上三灵剪影一致的清爽冷蓝描边感，避免棕灰发脏。
	icon(Vector2(orange_x, 4), Vector2(4 if show_lit else 3, 2), Color.WHITE if show_lit else Color(0.62, 0.80, 0.90, 0.88))
	# 无字 4 格进心槽：加黑底描边框，在深浅砖面上都锐利清晰。
	var filled_pips := 4 if special_count >= 12 else (special_count % 4)
	var pip_lit_color := Color("#ffe66b") if special_count >= 12 else Color("#ffad4d")
	for p in 4:
		var px := orange_x + 17 + p * 6
		draw_rect(Rect2(px, 9, 5, 5), Color("#07131d"))
		draw_rect(Rect2(px + 1, 10, 3, 3), pip_lit_color if p < filled_pips else Color("#3b6478"))
	if get_tree().paused:
		draw_rect(Rect2(0, 0, 320, 180), Color(0.02, 0.05, 0.09, 0.48))
		for x in [153, 163]:
			draw_rect(Rect2(x, 82, 4, 16), Color("#e8edd3"))
	if flash_left > 0:
		var emerald := Color("#ffe366") if flash_left > 0.30 else Color("#83edbd")
		emerald.a = minf(1, flash_left * 12)
		for edge in [Rect2(0, 0, 320, 1), Rect2(0, 179, 320, 1), Rect2(0, 1, 1, 178), Rect2(319, 1, 1, 178)]:
			draw_rect(edge, emerald)

func icon(pos: Vector2, cell: Vector2, tint := Color.WHITE) -> void:
	draw_texture_rect_region(ICONS, Rect2(pos, Vector2(16, 16)), Rect2(cell * 16, Vector2(16, 16)), tint)

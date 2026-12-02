extends Node2D
const ICONS := preload("res://assets/ui/hud_icons_sheet.png")
var player
var flash_left := 0.0
var orange_lit := false

func _process(dt: float) -> void:
	flash_left = maxf(0.0, flash_left - dt)
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(player):
		return
	for i in 3:
		var hp := clampi(int(player.half_hearts) - i*2, 0, 2)
		icon(Vector2(5+i*15, 4), Vector2(2-hp, 0))
	var lit := [player.shrimp_unlocked, player.puffer_unlocked, player.octopus_unlocked]
	var cells := [Vector2(0,1), Vector2(3,1), Vector2(0,2)]
	for i in 3:
		icon(Vector2(262+i*17,4), cells[i] + (Vector2.RIGHT if lit[i] else Vector2.ZERO))
	icon(Vector2(51,4), Vector2(4 if orange_lit else 3,2), Color.WHITE if orange_lit else Color(0.65,0.65,0.65,0.65))
	if get_tree().paused:
		draw_rect(Rect2(0,0,320,180), Color(0.02,0.05,0.09,0.48))
		for x in [153,163]:
			draw_rect(Rect2(x,82,4,16), Color("#e8edd3"))
	if flash_left > 0:
		var emerald := Color("#83edbd")
		emerald.a = minf(1,flash_left*12)
		for edge in [Rect2(0,0,320,1), Rect2(0,179,320,1), Rect2(0,1,1,178), Rect2(319,1,1,178)]:
			draw_rect(edge, emerald)

func icon(pos: Vector2, cell: Vector2, tint := Color.WHITE) -> void:
	draw_texture_rect_region(ICONS, Rect2(pos,Vector2(16,16)), Rect2(cell*16,Vector2(16,16)), tint)

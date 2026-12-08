extends Node2D
## 《动物井》式极简无字底部边角 HUD：
## - 左下角：深渊半透明精框三灵槽（紧凑不抢戏，把整个上空洞腔奇观 100% 让给画面）；
## - 右下角：迷你精致心槽 + 奇异橘子 4 格进心槽（零巨大页游贴片感）。

const ICONS := preload("res://assets/ui/hud_icons_sheet.png")
var player
var flash_left := 0.0
var orange_lit := false
var special_count := 0
var has_pelican_badge := false
var _badge_tex: ImageTexture

static var _heart_tex: Array[ImageTexture] = []

static func _get_heart(state: int) -> ImageTexture:
	# 0=空心, 1=半心, 2=满心（9x8 紧凑精绘像素心，对标 Animal Well 右下角迷你红心）
	if _heart_tex.is_empty():
		var full := [
			".oo...oo.",
			"oHmo.ommo",
			"oHmmoomdo",
			"oHmmmmmdo",
			".ommmmdo.",
			"..ommdo..",
			"...odo...",
			"....o...."
		]
		var half := [
			".oo...oo.",
			"oHmo.oeeo",
			"oHmmooeeo",
			"oHmmmeeeo",
			".ommmeeo.",
			"..omdeo..",
			"...odo...",
			"....o...."
		]
		var empty := [
			".oo...oo.",
			"oeeo.oeeo",
			"oeeoooeeo",
			"oeeeeeEEo",
			".oeeeeEo.",
			"..oeeEo..",
			"...oEo...",
			"....o...."
		]
		var pal := {
			".": Color(0, 0, 0, 0),
			"o": Color("#0a0814"),
			"H": Color("#ffc4d6"),
			"m": Color("#ff5c8a"),
			"d": Color("#b82958"),
			"e": Color("#1d263d"),
			"E": Color("#121829"),
		}
		for rows in [empty, half, full]:
			var img := Image.create(9, 8, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			for y in 8:
				var row: String = rows[y]
				for x in 9:
					var ch := row[x]
					if pal.has(ch):
						img.set_pixel(x, y, pal[ch])
			_heart_tex.append(ImageTexture.create_from_image(img))
	return _heart_tex[clampi(state, 0, 2)]

func _process(dt: float) -> void:
	flash_left = maxf(0.0, flash_left - dt)
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(player):
		return
	# 1. 左下角：三灵槽（精巧 10x10 图标 + 深渊极简 1px 描边暗框，类似 Animal Well 左下角道具框）
	var tray_rect := Rect2(5, 162, 39, 13)
	draw_rect(tray_rect, Color(0.02, 0.04, 0.09, 0.82), true)
	draw_rect(tray_rect, Color(0.28, 0.44, 0.68, 0.65), false, 1.0)
	var lit := [player.shrimp_unlocked, player.puffer_unlocked, player.octopus_unlocked]
	var cells := [Vector2(0, 1), Vector2(3, 1), Vector2(0, 2)]
	for i in 3:
		var col := Color.WHITE if lit[i] else Color(0.55, 0.65, 0.82, 0.48)
		icon_sized(Vector2(7 + i * 12, 163), Vector2(11, 11), cells[i] + (Vector2.RIGHT if lit[i] else Vector2.ZERO), col)
	if has_pelican_badge:
		if _badge_tex == null:
			_badge_tex = preload("res://scripts/pelican_boss_art.gd").badge_tex()
		var b_rect := Rect2(46, 162, 13, 13)
		draw_rect(b_rect, Color(0.02, 0.04, 0.09, 0.82), true)
		draw_rect(b_rect, Color("#d89c32"), false, 1.0)
		draw_texture_rect(_badge_tex, Rect2(47, 163, 11, 11), false)

	# 2. 右下角：迷你心槽 + 奇异橘子 4 格进心点（总高仅 11px，绝不遮挡画面上方奇观）
	var heart_slots := maxi(1, int(ceil(float(player.health_limit) / 2.0)))
	var hearts_w := heart_slots * 10 - 1
	var rx := 315 - hearts_w
	for i in heart_slots:
		var hp := clampi(int(player.half_hearts) - i * 2, 0, 2)
		draw_texture(_get_heart(hp), Vector2(rx + i * 10, 166))

	var show_lit := orange_lit or special_count > 0
	var filled_pips := 4 if special_count >= 12 else (special_count % 4)
	var pip_lit_color := Color("#ffe66b") if special_count >= 12 else Color("#ffad4d")
	var pips_x := rx - 21
	for p in 4:
		var px := pips_x + p * 4
		draw_rect(Rect2(px, 168, 3, 3), Color("#050912"))
		draw_rect(Rect2(px + 1, 169, 2, 2), pip_lit_color if p < filled_pips else Color("#28435e"))
	icon_sized(Vector2(pips_x - 11, 165), Vector2(10, 10), Vector2(4 if show_lit else 3, 2),
		Color.WHITE if show_lit else Color(0.75, 0.78, 0.86, 0.58))

	if get_tree().paused:
		draw_rect(Rect2(0, 0, 320, 180), Color(0.02, 0.04, 0.09, 0.52))
		for x in [153, 163]:
			draw_rect(Rect2(x, 82, 4, 16), Color("#e8edd3"))
	if flash_left > 0:
		var emerald := Color("#ffe366") if flash_left > 0.30 else Color("#83edbd")
		emerald.a = minf(1, flash_left * 12)
		for edge in [Rect2(0, 0, 320, 1), Rect2(0, 179, 320, 1), Rect2(0, 1, 1, 178), Rect2(319, 1, 1, 178)]:
			draw_rect(edge, emerald)

func icon_sized(pos: Vector2, sz: Vector2, cell: Vector2, tint := Color.WHITE) -> void:
	draw_texture_rect_region(ICONS, Rect2(pos, sz), Rect2(cell * 16, Vector2(16, 16)), tint)

func icon(pos: Vector2, cell: Vector2, tint := Color.WHITE) -> void:
	draw_texture_rect_region(ICONS, Rect2(pos, Vector2(16, 16)), Rect2(cell * 16, Vector2(16, 16)), tint)

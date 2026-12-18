extends Node2D
## 《动物井》式极简无字底部边角 HUD：
## - 左下角：深渊半透明精框三灵槽（紧凑不抢戏，把整个上空洞腔奇观 100% 让给画面）；
## - 右下角：迷你精致心槽 + 奇异橘子 4 格进心槽（零巨大页游贴片感）。

const ICONS := preload("res://assets/ui/hud_icons_sheet.png")
const Keycaps := preload("res://scripts/pixel_keycap_fx.gd")
var player
var flash_left := 0.0
var orange_lit := false
var special_count := 0
var has_pelican_badge := false
var _badge_tex: ImageTexture
var _prev_lit := [false, false, false]
var _hint_left := [0.0, 0.0, 0.0]
var _pulse := [0.0, 0.0, 0.0]
var _prev_badge := false
var _badge_toast_left := 0.0
var _init_synced := false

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
	_badge_toast_left = maxf(0.0, _badge_toast_left - dt)
	for i in 3:
		_hint_left[i] = maxf(0.0, _hint_left[i] - dt)
		_pulse[i] = maxf(0.0, _pulse[i] - dt * 3.5)
	if is_instance_valid(player):
		var lit := [bool(player.shrimp_unlocked), bool(player.puffer_unlocked), bool(player.octopus_unlocked)]
		if not _init_synced:
			_prev_lit = lit
			_prev_badge = has_pelican_badge
			_init_synced = true
		else:
			for i in 3:
				if lit[i] and not _prev_lit[i]:
					_hint_left[i] = 4.0
					_pulse[i] = 1.0
			if has_pelican_badge and not _prev_badge:
				_badge_toast_left = 2.6
			elif not has_pelican_badge:
				_badge_toast_left = 0.0
			_prev_lit = lit
			_prev_badge = has_pelican_badge
		if int(player._cooldown) > 0:
			_pulse[0] = 1.0
		if bool(player.inflated):
			_pulse[1] = 1.0
		if bool(player._hat):
			_pulse[2] = 1.0
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(player):
		return
	# 1. 左下角：无框透明极简三灵图标（仅显示已解锁灵物，平直暗底阴影融入画面，平时零字母）
	var lit := [bool(player.shrimp_unlocked), bool(player.puffer_unlocked), bool(player.octopus_unlocked)]
	var cells := [Vector2(0, 1), Vector2(3, 1), Vector2(0, 2)]
	var keys := ["J", "F", "SH"]
	var sx := 6
	var sy := 165
	for i in 3:
		if not lit[i]:
			continue
		var col := Color(0.92, 0.96, 1.0, lerpf(0.68, 1.0, _pulse[i]))
		icon_sized(Vector2(sx + 1, sy + 1), Vector2(10, 10), cells[i] + Vector2.RIGHT, Color(0.02, 0.04, 0.08, 0.72))
		icon_sized(Vector2(sx, sy), Vector2(10, 10), cells[i] + Vector2.RIGHT, col)
		if _hint_left[i] > 0.0:
			var kc := Color("#6cf5ff") if i == 0 else (Color("#ffd36b") if i == 1 else Color("#cf8dff"))
			kc.a = minf(1.0, _hint_left[i]) * 0.90
			if i == 0 and player.twin_stick_arrows:
				# 首授时和头顶键帽一致，同时列出四个方向，不挤占相邻灵物。
				var arrows := ["UP", "DOWN", "LEFT", "RIGHT"]
				for j in arrows.size():
					Keycaps.draw_glyph(self, Vector2(sx + 6 * (j % 2), sy - 13 + 6 * (j >> 1)), arrows[j], 1.0, kc)
			else:
				Keycaps.draw_glyph(self, Vector2(sx + (2 if i < 2 else 0), sy - 7), keys[i], 1.0, kc)
		sx += 13
	if has_pelican_badge and _badge_toast_left > 0.0:
		if _badge_tex == null:
			_badge_tex = preload("res://scripts/pelican_boss_art.gd").badge_tex()
		var ba := minf(1.0, _badge_toast_left / 0.6)
		draw_texture_rect(_badge_tex, Rect2(sx + 4, sy + 1, 10, 10), false, Color(0.02, 0.04, 0.08, 0.65 * ba))
		draw_texture_rect(_badge_tex, Rect2(sx + 3, sy, 10, 10), false, Color(1.0, 1.0, 1.0, ba))

	# 2. 右下角：迷你心槽 + 奇异橘子 4 格进心点（总高仅 11px，绝不遮挡画面上方奇观）
	var heart_slots := maxi(1, int(ceil(float(player.health_limit) / 2.0)))
	var hearts_w := heart_slots * 10 - 1
	var rx := 315 - hearts_w
	for i in heart_slots:
		var hp := clampi(int(player.half_hearts) - i * 2, 0, 2)
		draw_texture(_get_heart(hp), Vector2(rx + i * 10, 166))

	var show_lit := orange_lit or special_count > 0
	var at_health_limit: bool = player.health_limit >= player.MAX_HEALTH_LIMIT
	var filled_pips := 4 if at_health_limit else (special_count % 4)
	var pip_lit_color := Color("#ffe66b") if at_health_limit else Color("#ffad4d")
	var pips_x := rx - 21
	for p in 4:
		var px := pips_x + p * 4
		draw_rect(Rect2(px, 168, 3, 3), Color("#050912"))
		draw_rect(Rect2(px + 1, 169, 2, 2), pip_lit_color if p < filled_pips else Color("#28435e"))
	icon_sized(Vector2(pips_x - 11, 165), Vector2(10, 10), Vector2(4 if show_lit else 3, 2),
		Color.WHITE if show_lit else Color(0.75, 0.78, 0.86, 0.58))

	if get_tree().paused and not is_instance_valid(get_tree().root.get_node_or_null("Main/PauseMenuFX")) and (get_parent() == null or get_parent().get_node_or_null("PauseMenuFX") == null):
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

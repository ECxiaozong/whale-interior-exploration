extends Control

signal start_chosen(room_number: int)
signal continue_chosen
signal title_chosen
signal language_chosen

const BASE := preload("res://assets/sprites/hippo_base_sheet.tres")
const PUFF := preload("res://assets/sprites/hippo_puffer_sheet.tres")
const OCTO := preload("res://assets/sprites/octopus_hat_cling_sheet.tres")
const CLAW := preload("res://assets/sprites/shrimp_claw_vfx_sheet.tres")
const PROPS := preload("res://assets/environment/props/props_sheet.png")
const INK := Color("#101a2b")
const CREAM := Color("#fff1d2")
const AQUA := Color("#91e7d4")
const GOLD := Color("#ffc17b")
const HEART := ["0110110","1111111","1111111","0111110","0011100","0001000"]

var mode := "title"
var locale := "en"
var strings: Dictionary
var room: Node2D
var oranges := 0
var has_save := false
var show_hint := false
var notice_key := ""
var notice_time := 0.0
var controls: Dictionary
var lines := {}
var title_frame := 0

func localize(key: String) -> String:
	var entry: Dictionary = strings[key]
	var value: String = entry.get(locale, entry.en)
	return value.format({"fire":controls.fire[locale], "cling":controls.cling,
		"move":controls.move, "jump":controls.jump, "vertical":controls.vertical,
		"inflate":controls.inflate, "reset":controls.reset, "count":oranges})

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func caption(id: String, value: String, rect: Rect2, pixels: int, color: Color = CREAM) -> Label:
	var label := Label.new()
	label.position = rect.position
	label.size = rect.size
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(label)
	lines[id] = label
	return label

func _style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_content_margin_all(1)
	return style

func button(key: String, rect: Rect2, fn: Callable, primary: bool = false) -> Button:
	var b := Button.new()
	if mode == "game":
		b.focus_mode = Control.FOCUS_NONE
	b.name = key.replace(".", "_")
	b.text = localize(key)
	b.add_theme_font_size_override("font_size", 10)
	var fill := AQUA if primary else Color("#172a3e")
	var foreground := INK if primary else CREAM
	b.add_theme_color_override("font_color", foreground)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_color_override("font_focus_color", foreground)
	b.add_theme_stylebox_override("normal", _style(fill, AQUA if primary else Color("#506579")))
	b.add_theme_stylebox_override("hover", _style(GOLD, CREAM))
	b.add_theme_stylebox_override("pressed", _style(AQUA, CREAM))
	var focus := _style(Color.TRANSPARENT, GOLD)
	b.add_theme_stylebox_override("focus", focus)
	b.position = rect.position
	b.size = rect.size
	b.pressed.connect(fn)
	add_child(b)
	return b

func rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	lines.clear()
	if mode == "title":
		caption("title", localize("ui.title").to_upper(), Rect2(13,21,293,32), 24)
		caption("opening", localize("act.01"), Rect2(15,54,285,16), 12, AQUA)
		button("ui.start", Rect2(15,84,83,20), start_chosen.emit.bind(1), true)
		if has_save:
			button("ui.continue", Rect2(103,84,111,20), continue_chosen.emit)
		caption("rooms", localize("slice.rooms"), Rect2(15,117,150,14), 10, GOLD)
		for n in range(1,4):
			button("slice.room%d" % n, Rect2(15+(n-1)*98,137,94,22), start_chosen.emit.bind(n))
		button("slice.lang", Rect2(254,4,62,16), language_chosen.emit)
	elif mode == "game":
		caption("count", str(oranges), Rect2(101,2,15,16), 10, GOLD)
		caption("room", localize("slice.room%d" % room.number), Rect2(118,2,150,16), 11)
		button("slice.language_hud", Rect2(273,1,44,17), language_chosen.emit)
		button("slice.hints", Rect2(280,162,38,17), toggle_hint)
		caption("hint", "", Rect2(5,161,273,18), 9)
		_update_hint()
	else:
		caption("end", localize("slice.complete"), Rect2(25,35,273,32), 22, AQUA)
		caption("summary", localize("slice.summary"), Rect2(26,73,273,18), 12)
		caption("gathered", localize("slice.count"), Rect2(26,94,273,17), 11, GOLD)
		button("slice.replay", Rect2(26,124,105,22), start_chosen.emit.bind(1), true)
		button("slice.title_back", Rect2(138,124,75,22), title_chosen.emit)
		button("slice.lang", Rect2(254,4,62,16), language_chosen.emit)
	queue_redraw()

func toggle_hint() -> void:
	show_hint = not show_hint
	notice_time = 0
	_update_hint()

func announce(key: String) -> void:
	notice_key = key
	notice_time = 2.5
	_update_hint()

func _update_hint() -> void:
	if mode == "game" and lines.has("hint"):
		var key := "slice.controls"
		if notice_time > 0:
			key = notice_key
		elif show_hint:
			key = room.hint_key()
		var label: Label = lines.hint
		var value := localize(key)
		if label.text != value:
			var font := label.get_theme_font("font")
			var pixels := 9
			while pixels > 7 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > 271:
				pixels -= 1
			label.add_theme_font_size_override("font_size", pixels)
			label.text = value

func _process(dt: float) -> void:
	if mode == "title":
		var frame := int(Time.get_ticks_msec() / 230.0) % 4
		if frame != title_frame:
			title_frame = frame
			queue_redraw()
	if mode == "game" and is_instance_valid(room):
		notice_time = maxf(0.0, notice_time - dt)
		_update_hint()
		lines.count.text = str(oranges)
		queue_redraw()

func _icon(frames: SpriteFrames, anim: StringName, x: int, tint: Color) -> void:
	draw_texture_rect(frames.get_frame_texture(anim, 0), Rect2(x,1,16,16), false, tint)

func _draw() -> void:
	if mode == "game" and is_instance_valid(room):
		draw_rect(Rect2(0,0,320,20), Color(0.035,0.065,0.12,0.91))
		draw_line(Vector2(0,20),Vector2(320,20),Color("#456577"))
		draw_rect(Rect2(0,161,320,19),Color(0.035,0.065,0.12,0.94))
		for i in range(3):
			for y in range(HEART.size()):
				for x in range(7):
					if HEART[y][x] == "1":
						var full: bool = room.player.half_hearts >= 2*i+2
						var half: bool = room.player.half_hearts == 2*i+1 and x <= 2
						var color := Color("#fb767a") if full or half else Color("#624453")
						draw_rect(Rect2(4+i*9+x,7+y,1,1),color)
		var dim := Color("#556277")
		_icon(CLAW,&"claw_flash",34,Color.WHITE if room.player.shrimp_unlocked else dim)
		_icon(PUFF,&"float_glide",51,Color.WHITE if room.player.inflated else dim)
		_icon(OCTO,&"hat_idle",68,Color.WHITE if room.player._hat else dim)
		draw_texture_rect_region(PROPS,Rect2(86,2,15,15),Rect2(208,0,16,16))
	elif mode == "title":
		draw_rect(Rect2(0,0,320,180),Color(0.03,0.04,0.09,0.30))
		draw_rect(Rect2(0,113,320,67),Color(0.035,0.06,0.105,0.89))
		draw_line(Vector2(15,132),Vector2(304,132),Color("#436477"))
		draw_rect(Rect2(13,19,43,1),GOLD)
		draw_texture_rect_region(PROPS, Rect2(239,99,27,20), Rect2(160,0,16,16))
		draw_texture_rect_region(PROPS, Rect2(266,99,27,20), Rect2(160,0,16,16))
		draw_texture_rect(BASE.get_frame_texture(&"idle",title_frame),Rect2(246,60,44,44),false)
	else:
		draw_rect(Rect2(0,0,320,180),Color(0.035,0.055,0.115,0.94))
		draw_rect(Rect2(26,31,42,2),GOLD)


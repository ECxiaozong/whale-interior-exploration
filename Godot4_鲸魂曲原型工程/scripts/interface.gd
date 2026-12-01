extends Control

signal start_chosen(room_number: int)
signal continue_chosen
signal title_chosen
signal language_chosen

const LOGO := preload("res://assets/ui/whale_requiem_title_logo.png")
const ICONS := preload("res://assets/ui/hud_icons_sheet.png")
const ICON_SPEC := "res://assets/ui/hud_icons.json"
const COAST := preload("res://scripts/coast.gd")
const CREAM := Color("#fff1d2")
const AQUA := Color("#91e7d4")
const GOLD := Color("#ffc17b")
var icons: Dictionary
var seconds := 0
var acts := 0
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


func localize(key: String) -> String:
	var entry: Dictionary = strings[key]
	var value: String = entry.get(locale, entry.en)
	return value.format({"fire":controls.fire[locale], "cling":controls.cling,
		"move":controls.move, "jump":controls.jump, "vertical":controls.vertical,
		"inflate":controls.inflate, "reset":controls.reset, "count":oranges, "acts":acts, "holds":room.holds if mode == "complete" else 0,
		"time":"%d:%02d" % [floori(seconds / 60.0), seconds % 60]})

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	icons = JSON.parse_string(FileAccess.get_file_as_string(ICON_SPEC)).groups
	theme = preload("res://assets/ui/whale_ui_theme.tres")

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

func panel(rect: Rect2, variation: StringName = &"") -> void:
	var frame := PanelContainer.new()
	frame.position = rect.position
	frame.size = rect.size
	frame.theme_type_variation = variation
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)

func button(key: String, rect: Rect2, fn: Callable) -> Button:
	var b := Button.new()
	b.name = key.replace(".", "_")
	b.text = localize(key)
	b.add_theme_font_size_override("font_size", 10)
	b.add_theme_color_override("font_color", CREAM)
	if mode == "game":
		b.focus_mode = Control.FOCUS_NONE
	# Preserve the source eight-pixel borders while fitting compact HUD controls.
	for state in [&"normal", &"hover", &"pressed"]:
		var style := theme.get_stylebox(state, &"Button").duplicate() as StyleBoxTexture
		style.content_margin_top = 1
		style.content_margin_bottom = 1
		style.content_margin_left = 3
		style.content_margin_right = 3
		b.add_theme_stylebox_override(state, style)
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
		var logo := TextureRect.new()
		logo.name = "TitleLogo"
		logo.texture = LOGO
		logo.position = Vector2(0,42)
		logo.size = Vector2(320,96)
		logo.tooltip_text = localize("ui.title")
		add_child(logo)
		panel(Rect2(7,2,306,33))
		button("ui.start", Rect2(19,7,94,22), start_chosen.emit.bind(1))
		button("ui.continue", Rect2(116,7,94,22), continue_chosen.emit).disabled = not has_save
		button("slice.lang", Rect2(213,7,87,22), language_chosen.emit)
		panel(Rect2(7,134,306,45))
		caption("rooms", localize("slice.rooms"), Rect2(20,135,276,16), 10, AQUA)
		for n in range(1,7):
			var act := button("slice.act%d" % n, Rect2(18+(n-1)*48,151,44,22), start_chosen.emit.bind(n))
			act.tooltip_text = localize("slice.room%d" % n)
	elif mode == "game":
		caption("count", str(oranges), Rect2(115,1,17,18), 10, GOLD)
		caption("room", localize("slice.room%d" % room.number), Rect2(136,1,133,18), 10)
		button("slice.language_hud", Rect2(273,1,46,18), language_chosen.emit)
		button("slice.hints", Rect2(279,161,40,18), toggle_hint)
		caption("hint", "", Rect2(4,161,271,18), 9)
		_update_hint()
	else:
		add_child(COAST.new())
		panel(Rect2(8,106,304,71), &"AltarPanel")
		caption("end", localize("slice.complete"), Rect2(20,109,178,20), 13, GOLD)
		caption("gathered", localize("slice.stats"), Rect2(20,129,278,18), 10)
		button("slice.replay", Rect2(19,149,98,21), start_chosen.emit.bind(1))
		button("slice.title_back", Rect2(123,149,68,21), title_chosen.emit)
		button("slice.lang", Rect2(219,149,80,21), language_chosen.emit)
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
	if mode == "game" and is_instance_valid(room):
		notice_time = maxf(0.0, notice_time - dt)
		_update_hint()
		lines.count.text = str(oranges)
		queue_redraw()

func _icon(group: String, state: String, x: int) -> void:
	var r: Array = icons[group].frames[state].rect
	draw_texture_rect_region(ICONS, Rect2(x,2,16,16), Rect2(r[0],r[1],r[2],r[3]))

func _ability(group: String, unlocked: bool, active: bool, x: int) -> void:
	_icon(group, ("active" if active else "ready") if unlocked else "locked", x)

func _draw() -> void:
	if mode != "game" or not is_instance_valid(room):
		return
	draw_rect(Rect2(0,0,320,20), Color("#101a2bee"))
	draw_rect(Rect2(0,161,320,19), Color("#101a2bf2"))
	var p = room.player
	for i in 3:
		var units := clampi(p.half_hearts - 2*i,0,2)
		var state := String(["empty","half","full"][units])
		if p.inflated and units > 0:
			state = "shield_" + state
		_icon("health",state,2+i*16)
	_ability("shrimp",p.shrimp_unlocked,p._cooldown > 0,51)
	_ability("puffer",p.puffer_unlocked,p.inflated,67)
	_ability("octopus",p.octopus_unlocked,p._hat,83)
	_icon("orange","glint" if int(room.elapsed*2)%4 == 0 else "idle",99)

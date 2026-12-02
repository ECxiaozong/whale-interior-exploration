extends Control

const FONT := preload("res://assets/fonts/LXGWWenKaiLite-Medium.ttf")
const ACTS := ["口腔", "胃囊", "肺气道", "心室", "大脑", "归途"]
const INKS := ["#d7b197","#e19698","#8cc8c2","#cf929e","#aba0d3","#cf997f"]
const QUESTIONS := {"purpose":"房间目的", "knowledge":"教会什么", "view":"第一眼",
	"safety":"安全与重试", "mechanics":"机关与格距", "reward":"奖励与叙事", "connections":"出入口"}
const MATS := {"#":"硬糙", ":":"软糙", "=":"硬滑", "%":"软滑"}
const PAPER := Color("#e8e6db")
const MUTED := Color("#a4b6b7")
const NIGHT := Color("#132329")
var world
var panel := ""
var buttons := {}
var centers := {}
var card: ScrollContainer
var widgets := Control.new()
var bottom_hint := ""
var player_at_top := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	widgets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(widgets)
	widgets.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func setup(game) -> void:
	world = game
	refresh()

func text_at(pos: Vector2, value: String, font_size := 15, ink := PAPER, width := -1) -> void:
	draw_string(FONT,pos,value,HORIZONTAL_ALIGNMENT_LEFT,width,font_size,ink)

func refresh() -> void:
	if world == null:
		return
	if panel == "map":
		_style_buttons()
	queue_redraw()

func _process(_dt: float) -> void:
	if world == null or not panel.is_empty():
		return
	var feet: Vector2 = world.room.get_node("Player").get_global_transform_with_canvas().origin
	var move_bar: bool = feet.y < 110 and not world.ending
	if player_at_top != move_bar:
		player_at_top = move_bar
		queue_redraw()
	var bay = world.bay_near_player()
	var new_hint := "" if bay == null else ("W / X  上测量台 · " + str(bay.get_meta("label")))
	if bottom_hint != new_hint:
		bottom_hint = new_hint
		queue_redraw()

func close_panel() -> void:
	panel = ""
	get_tree().paused = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in widgets.get_children():
		widgets.remove_child(child)
		child.queue_free()
	card = null
	buttons.clear()
	centers.clear()
	queue_redraw()

func toggle(which: String) -> void:
	if which == panel or world == null:
		close_panel()
		return
	close_panel()
	panel = which
	mouse_filter = Control.MOUSE_FILTER_STOP
	get_tree().paused = true
	if which == "map":
		_build_map()
	else:
		_build_card()
	queue_redraw()

func _box(color: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	return box

func _make_button(label: String, center: Vector2, bounds: Vector2, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.position = center-bounds/2
	button.size = bounds
	button.add_theme_font_size_override("font_size",14)
	button.add_theme_stylebox_override("hover",_box(Color("#465b63"),PAPER))
	button.pressed.connect(action)
	widgets.add_child(button)
	return button

func _build_map() -> void:
	for act in range(1,7):
		var ids: Array = []
		for item in world.blueprint.rooms:
			if int(item.act) == act:
				ids.append(item.id)
		for index in ids.size():
			var factor := float(index)/(ids.size()-1)
			if act % 2 == 0:
				factor = 1.0-factor
			var point := Vector2(124+factor*456, 112+(act-1)*57)
			var id: String = ids[index]
			centers[id] = point
			buttons[id] = _make_button(id,point,Vector2(57,31),world.teleport.bind(id))
			buttons[id].tooltip_text = world.rooms[id].name
	buttons[world.room_id].grab_focus()
	_style_buttons()

func _style_buttons() -> void:
	for id in buttons:
		var item = buttons[id]
		var accent := Color(INKS[int(world.rooms[id].act)-1])
		var fill := NIGHT
		if world.visited.has(id):
			fill = NIGHT.lerp(accent,0.32)
		var here: bool = id == world.room_id and not world.ending
		item.add_theme_stylebox_override("normal",_box(accent if here else fill,accent))
		item.add_theme_color_override("font_color",NIGHT if here else PAPER)

func _build_card() -> void:
	card = ScrollContainer.new()
	card.position = Vector2(52,91)
	card.size = Vector2(856,373)
	card.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	widgets.add_child(card)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",7)
	card.add_child(body)
	var data: Dictionary = world.room.data
	for key in QUESTIONS:
		var title := Label.new()
		title.text = QUESTIONS[key]
		title.add_theme_color_override("font_color",Color(INKS[int(data.act)-1]))
		title.add_theme_font_size_override("font_size",16)
		body.add_child(title)
		var desc := Label.new()
		desc.text = data.questions[key]
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size",17)
		body.add_child(desc)

func _arrow(a: Vector2,b: Vector2, color: Color, two := false) -> void:
	if a.is_equal_approx(b):
		return
	draw_line(a,b,color,1.5)
	var d := (b-a).normalized()
	var side := d.orthogonal()*3
	draw_colored_polygon(PackedVector2Array([b,b-d*6+side,b-d*6-side]),color)
	if two:
		draw_colored_polygon(PackedVector2Array([a,a+d*6+side,a+d*6-side]),color)

func _arc(a: Vector2,b: Vector2,color: Color,two := false) -> void:
	var unit := (b-a).normalized()
	var pad := 31 if absf(unit.x) > 0.5 else 17
	_arrow(a+unit*pad,b-unit*pad,color,two)

func _draw_map() -> void:
	text_at(Vector2(34,50),"全图走房",27)
	text_at(Vector2(172,48),"选房后按 A 或点击瞬移",16,MUTED)
	var outbound := Color("#aac8bf")
	var inbound := Color("#eeb2a0")
	for i in 6:
		var y := 112+i*57
		var ink := Color(INKS[i])
		draw_rect(Rect2(31,y-22,586,44),Color(ink,0.09))
		draw_rect(Rect2(31,y-22,3,44),ink)
		text_at(Vector2(44,y+6),ACTS[i],16,ink)
	for item in world.blueprint.rooms:
		for edge in item.exits:
			if edge.to == "SEA" or edge.lane == "高":
				continue
			var n: int = int(str(item.id).substr(1))
			var m: int = int(str(edge.to).substr(1))
			if n > m:
				continue
			var two := false
			for opposite in world.rooms[edge.to].exits:
				if opposite.to == item.id and opposite.phase == edge.phase:
					two = true
			_arc(centers[item.id],centers[edge.to],inbound if edge.phase=="归途" else outbound,two)
	text_at(Vector2(653,92),"归途分流",20,inbound)
	for leg in range(27,30):
		var id := "R%d" % leg
		var y := 132+(leg-27)*101
		var high: Dictionary
		var low: Dictionary
		for edge in world.rooms[id].exits:
			if edge.lane == "高":
				high = edge
			else:
				low = edge
		var a := Vector2(674,y+18)
		var b := Vector2(781,y-5)
		var c := Vector2(881,y+18)
		text_at(a+Vector2(-20,6),id,16)
		text_at(b+Vector2(-20,4),high.to,16,inbound)
		text_at(c+Vector2(-20,6),low.to,16)
		_arrow(a+Vector2(21,-4),b-Vector2(22,0),inbound)
		_arrow(b+Vector2(21,2),c-Vector2(23,4),inbound)
		_arrow(a+Vector2(21,9),c-Vector2(22,-9),outbound)
		text_at(Vector2(742,y+48),"低路直达",13,MUTED)
	text_at(Vector2(658,415),"R30   →   SEA  海岸",18,inbound)
	text_at(Vector2(34,462),"亮底  当前房        着色  已访问        空框  未访问",15,MUTED)
	text_at(Vector2(34,503),"P  切换相位       F2  给予三能力和 K17       F3  清除能力       M / Esc  返回",16)
	text_at(Vector2(665,502),"已访问  %d / 30" % world.visited.size(),17,MUTED)

func _draw() -> void:
	if world == null:
		return
	var data: Dictionary = world.room.data
	if not panel.is_empty():
		draw_rect(Rect2(Vector2.ZERO, size),Color("#102028"))
		if panel == "map":
			_draw_map()
		else:
			text_at(Vector2(52,49),world.room_id+"  "+str(data.name),27)
			text_at(Vector2(53,76),"V0.1 七问   /   %d × %d 格   /   %s" %
				[data["size"][0],data["size"][1],MATS[data.material]],15,MUTED)
			text_at(Vector2(53,504),"滚轮翻阅       Tab / Esc  返回走房",16,MUTED)
		return
	draw_set_transform(Vector2(0,size.y-96 if player_at_top else 0))
	draw_rect(Rect2(0,0,size.x,47),Color("#11232bea"))
	var tint := Color(INKS[int(data.act)-1])
	draw_rect(Rect2(0,0,6,47),tint)
	text_at(Vector2(18,30),("SEA  海岸" if world.ending else world.room_id+"  "+str(data.name)),22)
	text_at(Vector2(245,29),ACTS[int(data.act)-1]+"  /  "+("倒放追逐" if world.reverse else "正向探索"),16,tint)
	var hp: int = world.room.get_node("Player").half_hearts
	text_at(Vector2(884,29),str(hp/2.0).trim_suffix(".0") + "/3 心",15,Color("#f3a39c"))
	var abilities: Array[String] = []
	for i in range(1,world.stage+1):
		abilities.append(world.GIFTS[i])
	text_at(Vector2(448,29),"空手" if abilities.is_empty() else " · ".join(abilities),16)
	text_at(Vector2(714,29),"橘子 %d/9     祭坛 %d/3" % [world.oranges.size(),world.altars.size()],17)
	draw_rect(Rect2(0,47,size.x,25),Color("#10212bdc"))
	var tip: String = bottom_hint if not bottom_hint.is_empty() else world.notice
	text_at(Vector2(17,65),tip,16,Color("#e5cc9c"),920)
	draw_set_transform(Vector2.ZERO)
	draw_rect(Rect2(0,size.y-23,size.x,23),Color("#10212bed"))
	text_at(Vector2(17,size.y-5),"M / Start  全图    Tab  七问    P  相位    C  纹样    J / Back  摇杆模式    G  标尺    R  重置",15,MUTED)

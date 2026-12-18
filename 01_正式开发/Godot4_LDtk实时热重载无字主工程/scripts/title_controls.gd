extends RefCounted

const Keys := preload("res://scripts/gameplay_keys.gd")
const NAMES := [
	["向左","Move left"], ["向右","Move right"], ["向上","Move up"], ["向下","Move down"],
	["跳跃","Jump"], ["互动","Interact"], ["虾炮","Shoot"], ["河豚膨胀","Inflate"],
	["章鱼攀附","Cling"], ["定点瞄准","Aim lock"], ["锁定镜头","Pin camera"], ["地图","Map"],
	["恢复默认","Restore defaults"], ["返回","Back"]]
var active := false
var focus := 0
var capture := false
var conflict := false

func open() -> void:
	active = true
	focus = 0
	capture = false
	conflict = false

func _center(i: int) -> Vector2:
	if i >= 12:
		return Vector2(194 if i == 12 else 446, 281)
	return Vector2(194 if i < 6 else 446, 68+(i%6)*34)

func handle(menu, event: InputEvent, key: int, point: Vector2, click: bool) -> void:
	if capture:
		if key == KEY_ESCAPE or (click and point.y > 265):
			capture = false
		elif event is InputEventKey:
			var next := Keys.keys.duplicate()
			next[focus] = event.physical_keycode if event.physical_keycode else key
			if Keys.apply(next):
				menu.save_preferences()
				capture = false
			else:
				conflict = true
		return
	if key == KEY_ESCAPE:
		active = false
		return
	if point.x >= 0:
		for i in NAMES.size():
			if Rect2(_center(i)-Vector2(112,16),Vector2(224,32)).has_point(point):
				focus = i
				if click:
					_activate(menu)
				return
		return
	var col := int(focus >= 6 and focus != 12)
	var row := 6 if focus >= 12 else focus % 6
	match key:
		KEY_LEFT, KEY_RIGHT, KEY_A, KEY_D: col = 1-col
		KEY_UP, KEY_W: row = posmod(row-1,7)
		KEY_DOWN, KEY_S: row = (row+1)%7
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E, KEY_J:
			_activate(menu)
			return
	focus = 12+col if row == 6 else col*6+row

func _activate(menu) -> void:
	match focus:
		12:
			Keys.apply(Keys.DEFAULTS)
			menu.save_preferences()
		13: active = false
		_:
			capture = true
			conflict = false

func paint(menu) -> void:
	menu._text(menu.local("按键设置","Key Bindings"), Vector2(320,27), 20, menu.PEARL, 4)
	for i in NAMES.size():
		var c := _center(i)
		var chosen := focus == i
		var ink: Color = menu.PEARL if chosen else menu.INK
		if chosen:
			menu._glint(c-Vector2(106,0), 0.95)
		if i < Keys.keys.size():
			menu.draw_rect(Rect2(c-Vector2(98,15),Vector2(202,30)), Color("#3387ac55") if chosen else Color("#19386555"))
			menu._text(NAMES[i][int(menu.english)], c-Vector2(39,0), 14, ink)
			var binding := OS.get_keycode_string(Keys.keys[i] as Key)
			menu._text("..." if capture and chosen else binding, c+Vector2(64,0), 15, menu.ICE)
		else:
			menu._text(NAMES[i][int(menu.english)], c, 16, ink)
	var hint: String = menu.local("选中后按回车修改键位","Select an action and press Enter to rebind")
	if capture:
		hint = menu.local("请按新键   Esc 取消","Press a key   /   Esc to cancel")
		if conflict:
			hint = menu.local("按键已占用或不可用，请换一个   Esc 取消","Key in use or unavailable. Try another key or press Esc.")
	menu._text(hint, Vector2(320,328), 13, Color("#ffcca3") if conflict and capture else menu.INK)

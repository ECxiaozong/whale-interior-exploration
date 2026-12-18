extends CanvasLayer
const GameKeys := preload("res://scripts/gameplay_keys.gd")
## 暂停层复用标题页设置，保留关卡、镜头、谱页和当前存档。
const FONT := preload("res://assets/ui/MenuSerifSC.ttf")
enum Row { RESUME, ALTAR, SETTINGS, MUSIC, EFFECTS, CRT, BOOK, HOME, QUIT }
const ROWS := [
	["PLAY", "继续游戏", "Resume"], ["ALTAR", "回到祭坛", "Return to altar"],
	["GEAR", "设置", "Settings"], ["NOTE", "音乐", "Music"],
	["SPK", "音效", "Effects"], ["CRT", "画面滤镜", "CRT filter"],
	["NOTE", "心脏谱页", "Songbook"], ["HOME", "返回首页", "Main menu"],
	["PWR", "退出游戏", "Quit"]]
const Keycaps := preload("res://scripts/pixel_keycap_fx.gd")
const ICONS := preload("res://assets/ui/hud_icons_sheet.png")

var _main: Node
var _canvas: MenuCanvas
var selected := 0
var in_settings := false
const HeartBook := preload("res://scripts/act4_heart_book.gd")
var book: HeartBook
var reading := false

func has_title_row() -> bool:
	return is_instance_valid(_main) and bool(_main.get("title_enabled"))

func item_count() -> int:
	return Row.BOOK + int(book != null) + int(has_title_row()) + int(not OS.has_feature("web"))

func row_id(i: int) -> int:
	if i < Row.BOOK:
		return i
	if book != null and i == Row.BOOK:
		return Row.BOOK
	if has_title_row() and i == Row.BOOK + int(book != null):
		return Row.HOME
	return Row.QUIT

func _init() -> void:
	name = "PauseMenuFX"
	layer = 30
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS

func setup(main_node: Node) -> void:
	_main = main_node

func _ready() -> void:
	_canvas = MenuCanvas.new()
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_canvas)
	_canvas.resized.connect(_resize_settings)

func _resize_settings() -> void:
	if in_settings:
		_main.title_screen.menu.scale = _canvas.size / Vector2(640,360)

func _close_settings() -> void:
	in_settings = false
	_main.title_screen.menu.close_paused()
	_canvas.queue_redraw()

func is_open() -> bool:
	return visible

func set_open(open: bool) -> void:
	if in_settings:
		_close_settings()
	reading = false
	book = null
	if open and is_instance_valid(_main) and str(_main.current).begins_with("A4_"):
		book = HeartBook.new(_main)
	visible = open
	get_tree().paused = open
	if open:
		selected = 0
		_canvas.queue_redraw()
	if is_instance_valid(_main) and _main.get("picker") != null:
		_main.picker.update_room_tag()

func toggle() -> void:
	set_open(not visible)

func _adjust_volume(is_bgm: bool, delta: float) -> void:
	var audio := get_tree().root.get_node_or_null("AudioManager")
	if audio == null:
		return
	if is_bgm and audio.has_method("set_bgm_volume"):
		audio.set_bgm_volume(float(audio.get("bgm_volume")) + delta)
	elif not is_bgm and audio.has_method("set_sfx_volume"):
		audio.set_sfx_volume(float(audio.get("sfx_volume")) + delta)
		audio.effect("menu_touch")
	_save_audio()

func _save_audio() -> void:
	var menu = _main.title_screen.menu
	if not menu.prefs.is_empty():
		menu.save_preferences()

func _activate_row(idx: int) -> void:
	if not is_instance_valid(_main):
		return
	match row_id(idx):
		Row.RESUME: set_open(false)
		Row.ALTAR:
			set_open(false)
			_main.return_to_altar()
		Row.SETTINGS:
			in_settings = true
			reading = false
			_main.title_screen.menu.open_paused(self)
			_resize_settings()
		Row.MUSIC: _adjust_volume(true, 0.1)
		Row.EFFECTS: _adjust_volume(false, 0.1)
		Row.CRT:
			_main.set_crt_mode((int(_main.get("crt_index")) + 1) % 3)
			if _main.get("picker") != null: _main.picker._sync()
		Row.BOOK: reading = not reading
		Row.HOME:
			set_open(false)
			_main.return_to_title()
		Row.QUIT:
			_main.shutdown()
	_canvas.queue_redraw()

func handle_input(event: InputEvent) -> bool:
	if not visible:
		return false
	if in_settings:
		var menu = _main.title_screen.menu
		menu.handle(event)
		if not menu.settings:
			_close_settings()
		else:
			menu.queue_redraw()
		return true
	if event.is_action_pressed("pause_game"):
		set_open(false)
		return true
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_DOWN: selected = (selected + 1) % item_count()
			JOY_BUTTON_DPAD_UP: selected = posmod(selected-1, item_count())
			JOY_BUTTON_A: _activate_row(selected)
			JOY_BUTTON_B: set_open(false)
		_canvas.queue_redraw()
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_H and has_title_row() and _main.has_method("return_to_title"):
			set_open(false)
			_main.return_to_title()
			return true
		if book != null and GameKeys.matches(event, KEY_J):
			selected = Row.BOOK
			_activate_row(selected)
			return true
		if reading and selected == Row.BOOK and book != null:
			if (kc in [KEY_LEFT, KEY_RIGHT] or GameKeys.matches(event, KEY_A) or GameKeys.matches(event, KEY_D)) and book.can_flip:
				book.remix = not book.remix
				_canvas.queue_redraw()
				return true
			if GameKeys.matches(event, KEY_E) and book.can_replay():
				book.conductor.replay(book.remix)
				set_open(false)
				return true
			if kc == KEY_R and book.can_replay() and book.conductor.replaying:
				book.conductor.stop_replay()
				set_open(false)
				return true
		if (kc == KEY_UP or GameKeys.matches(event, KEY_W)):
			selected = (selected + item_count() - 1) % item_count()
			_canvas.queue_redraw()
			return true
		if (kc == KEY_DOWN or GameKeys.matches(event, KEY_S)):
			selected = (selected + 1) % item_count()
			_canvas.queue_redraw()
			return true
		if (kc == KEY_LEFT or GameKeys.matches(event, KEY_A)) and selected in [Row.MUSIC, Row.EFFECTS]:
			_adjust_volume(selected == Row.MUSIC, -0.1)
			_canvas.queue_redraw()
			return true
		if (kc == KEY_RIGHT or GameKeys.matches(event, KEY_D)) and selected in [Row.MUSIC, Row.EFFECTS]:
			_adjust_volume(selected == Row.MUSIC, 0.1)
			_canvas.queue_redraw()
			return true
		if kc in [KEY_ENTER, KEY_KP_ENTER] or GameKeys.matches(event, KEY_SPACE) or GameKeys.matches(event, KEY_E):
			_activate_row(selected)
			return true
	if event is InputEventMouseMotion:
		var mp := (event as InputEventMouseMotion).position
		for i in _canvas.row_rects.size():
			if (_canvas.row_rects[i] as Rect2).has_point(mp):
				if selected != i:
					selected = i
					_canvas.queue_redraw()
				break
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mp := (event as InputEventMouseButton).position
		for i in _canvas.row_rects.size():
			var rr: Rect2 = _canvas.row_rects[i]
			if rr.has_point(mp):
				selected = i
				if i in [Row.MUSIC, Row.EFFECTS]:
					var bar: Rect2 = _canvas.bar_rects.get(i, Rect2())
					if bar.has_area():
						var ratio := clampf((mp.x - bar.position.x) / bar.size.x, 0.0, 1.0)
						var audio := get_tree().root.get_node_or_null("AudioManager")
						if audio != null:
							if i == Row.MUSIC: audio.set_bgm_volume(ratio)
							else: audio.set_sfx_volume(ratio)
							_save_audio()
						_canvas.queue_redraw()
						return true
				_activate_row(i)
				return true
	return true

class MenuCanvas extends Control:
	var row_rects: Array[Rect2] = []
	var bar_rects := {}

	func _draw() -> void:
		var menu = get_parent()
		row_rects.clear()
		bar_rects.clear()
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.04, 0.09, 0.72))
		if menu.in_settings:
			draw_rect(Rect2(Vector2.ZERO, size), Color("#061636a8"))
			return
		var pw := clampf(floorf(size.x * 0.64), 480.0, 720.0)
		var ph := clampf(floorf(size.y * 0.66), 300.0, 420.0)
		var px := floorf((size.x - pw) * 0.5)
		var py := floorf((size.y - ph) * 0.5)
		var panel := Rect2(px, py, pw, ph)
		draw_rect(panel, Color("#07131ff5"))
		draw_rect(panel, Color("#5ad6e2"), false, 2.0)
		draw_rect(panel.grow(-4), Color("#264f63"), false, 1.0)
		var sc := 2.0 if pw >= 560.0 else 1.5
		# 左侧：常规操作与设置按钮
		var lx := px + 24.0
		var lw := floorf(pw * 0.48)
		var audio := get_tree().root.get_node_or_null("AudioManager")
		var bgm_v: float = float(audio.get("bgm_volume")) if audio != null else 1.0
		var sfx_v: float = float(audio.get("sfx_volume")) if audio != null else 1.0
		var crt_i: int = int(menu._main.get("crt_index")) if is_instance_valid(menu._main) else 1
		var lang := 2 if menu._main.title_screen.menu.english else 1
		var row_h := floorf((ph - 44.0) / menu.item_count())
		var font_size := clampi(int(row_h*0.47), 13, 21)
		for i in menu.item_count():
			var row: Array = ROWS[menu.row_id(i)]
			var rr := Rect2(lx, py + 22.0 + float(i) * row_h, lw, row_h - 6.0)
			row_rects.append(rr)
			var sel: bool = (i == menu.selected)
			draw_rect(rr, Color("#123047") if sel else Color("#0b1c2d"))
			draw_rect(rr, Color("#ffe26d") if sel else Color("#285166"), false, 1.5 if sel else 1.0)
			var color := Color("#ffe26d") if sel else Color("#b8ebfc")
			var cy := rr.get_center().y
			Keycaps.draw_glyph(self, Vector2(rr.position.x+12, cy-2.5*sc), row[0], sc, color)
			var baseline := cy + (FONT.get_ascent(font_size)-FONT.get_descent(font_size))*0.5
			draw_string(FONT, Vector2(rr.position.x+22*sc,baseline).round(),row[lang],HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,color)
			if menu.row_id(i) in [Row.RESUME,Row.HOME]:
				var shortcut := "ESC" if i == Row.RESUME else "H"
				Keycaps.draw_keycap(self, Vector2(rr.end.x-25*sc,cy-4.5*sc), shortcut, sc, color)
			if menu.row_id(i) == Row.BOOK:
				menu.book.draw_progress(self, rr, menu.reading)
			if i in [Row.MUSIC, Row.EFFECTS]:
				var v := bgm_v if i == Row.MUSIC else sfx_v
				var bx := rr.position.x + 68.0 * sc
				var bw := maxf(48.0, rr.end.x - bx - 12.0)
				var bar := Rect2(bx, rr.get_center().y - 5.0, bw, 10.0)
				bar_rects[i] = bar
				draw_rect(bar, Color("#050c16"))
				draw_rect(bar, Color("#37697f"), false, 1.0)
				for seg in 10:
					var sw := (bw - 4.0) / 10.0
					var sr := Rect2(bar.position.x + 2.0 + float(seg) * sw, bar.position.y + 2.0, sw - 2.0, 6.0)
					draw_rect(sr, Color("#6cf5ff") if (float(seg) + 0.5) / 10.0 <= v else Color("#183246"))
			elif i == Row.CRT:
				for p in 3:
					var pr := Rect2(rr.end.x - 52.0 + float(p) * 14.0, rr.get_center().y - 5.0, 10.0, 10.0)
					draw_rect(pr, Color("#ffd36b") if p <= crt_i else Color("#183246"))
					draw_rect(pr, Color("#6cf5ff") if p == crt_i else Color("#2c5870"), false, 1.0)
		# 右侧操作提示随键位与语言同步更新。
		var rx := lx + lw + 20.0
		var guide := Rect2(rx, py + 22.0, panel.end.x - rx - 22.0, ph - 44.0)
		draw_rect(guide, Color("#050f19"))
		draw_rect(guide, Color("#295368"), false, 1.0)
		if menu.reading:
			menu.book.draw_page(self, guide)
			return
		var binds := [
			["WASD", "LEFT", Color("#a5f4ff")],
			["SPACE", "UP", Color("#a5f4ff")],
			["E", "ALTAR", Color("#ffe26d")],
			["J", "shrimp", Color("#6cf5ff")],
			["F", "puffer", Color("#ffd36b")],
			["SHIFT", "octopus", Color("#cf8dff")],
			["M", "CRT", Color("#7fdccb")],
		]
		var actions := [["移动","Move"],["跳跃","Jump"],["互动","Interact"],["虾炮","Shoot"],
			["河豚膨胀","Inflate"],["章鱼攀附","Cling"],["地图","Map"]]
		var gs := minf(sc, 1.8)
		var g_row := floorf((guide.size.y - 20.0) / float(binds.size()))
		for j in binds.size():
			var gy := guide.position.y + 12.0 + float(j) * g_row
			var action: String = actions[j][lang-1]
			var text_size := int(sc*9)
			var baseline := gy + 4.5*gs + (FONT.get_ascent(text_size)-FONT.get_descent(text_size))*0.5
			draw_string(FONT, Vector2(guide.position.x + guide.size.x*0.36, baseline).round(), action, HORIZONTAL_ALIGNMENT_LEFT,-1,text_size,Color("#c6e7f3"))
			var key_size := minf(gs,(guide.size.x*0.36-18)/Keycaps.keycap_size(binds[j][0]).x)
			Keycaps.draw_keycap(self, Vector2(guide.position.x + 14.0, gy+4.5*(gs-key_size)), binds[j][0], key_size, binds[j][2], false, 1.0)
			var ix := guide.end.x - 16.0 * gs - 14.0
			var tgt := String(binds[j][1])
			if tgt == "shrimp":
				draw_texture_rect_region(ICONS, Rect2(ix, gy, 14 * gs, 14 * gs), Rect2(16, 16, 16, 16))
			elif tgt == "puffer":
				draw_texture_rect_region(ICONS, Rect2(ix, gy, 14 * gs, 14 * gs), Rect2(64, 16, 16, 16))
			elif tgt == "octopus":
				draw_texture_rect_region(ICONS, Rect2(ix, gy, 14 * gs, 14 * gs), Rect2(16, 32, 16, 16))
			else:
				Keycaps.draw_glyph(self, Vector2(ix + 2.0, gy + 2.0 * gs), tgt, gs, binds[j][2])

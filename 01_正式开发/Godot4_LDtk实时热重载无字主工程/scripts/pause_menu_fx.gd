extends CanvasLayer
## ESC 纯无字像素暂停与设置菜单（#5）：含继续、回祭坛、BGM/SFX 音量、CRT 滤镜、全按键图鉴与退出。
## 严格遵守纯无字像素铁律（零可见文字控件）。

const Keycaps := preload("res://scripts/pixel_keycap_fx.gd")
const ICONS := preload("res://assets/ui/hud_icons_sheet.png")

var _main: Node
var _canvas: MenuCanvas
var selected := 0
const HeartBook := preload("res://scripts/act4_heart_book.gd")
var book: HeartBook
var reading := false

func has_title_row() -> bool:
	return is_instance_valid(_main) and bool(_main.get("title_enabled"))

func item_count() -> int:
	return (7 if book != null else 6) + (1 if has_title_row() else 0)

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

func is_open() -> bool:
	return visible

func set_open(open: bool) -> void:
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

func _activate_row(idx: int) -> void:
	if not is_instance_valid(_main):
		return
	match idx:
		0: set_open(false)
		1:
			set_open(false)
			_main.return_to_altar()
		2: _adjust_volume(true, 0.1)
		3: _adjust_volume(false, 0.1)
		4:
			_main.set_crt_mode((int(_main.get("crt_index")) + 1) % 3)
			if _main.get("picker") != null: _main.picker._sync()
		5, 6, 7:
			if idx == 5 and book != null:
				reading = not reading
				_canvas.queue_redraw()
				return
			var home_idx := (6 if book != null else 5) if has_title_row() else -1
			if idx == home_idx and _main.has_method("return_to_title"):
				set_open(false)
				_main.return_to_title()
				return
			get_tree().paused = false
			get_tree().quit()
	_canvas.queue_redraw()

func handle_input(event: InputEvent) -> bool:
	if not visible:
		return false
	if event.is_action_pressed("pause_game"):
		set_open(false)
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_H and has_title_row() and _main.has_method("return_to_title"):
			set_open(false)
			_main.return_to_title()
			return true
		if book != null and kc == KEY_J:
			selected = 5
			_activate_row(selected)
			return true
		if reading and selected == 5 and book != null:
			if kc in [KEY_LEFT, KEY_RIGHT, KEY_A, KEY_D] and book.can_flip:
				book.remix = not book.remix
				_canvas.queue_redraw()
				return true
			if kc == KEY_E and book.can_replay():
				book.conductor.replay(book.remix)
				set_open(false)
				return true
			if kc == KEY_R and book.can_replay() and book.conductor.replaying:
				book.conductor.stop_replay()
				set_open(false)
				return true
		if kc in [KEY_UP, KEY_W]:
			selected = (selected + item_count() - 1) % item_count()
			_canvas.queue_redraw()
			return true
		if kc in [KEY_DOWN, KEY_S]:
			selected = (selected + 1) % item_count()
			_canvas.queue_redraw()
			return true
		if kc in [KEY_LEFT, KEY_A] and selected in [2, 3]:
			_adjust_volume(selected == 2, -0.1)
			_canvas.queue_redraw()
			return true
		if kc in [KEY_RIGHT, KEY_D] and selected in [2, 3]:
			_adjust_volume(selected == 2, 0.1)
			_canvas.queue_redraw()
			return true
		if kc in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E]:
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
				if i in [2, 3]:
					var bar: Rect2 = _canvas.bar_rects.get(i, Rect2())
					if bar.has_area():
						var ratio := clampf((mp.x - bar.position.x) / bar.size.x, 0.0, 1.0)
						var audio := get_tree().root.get_node_or_null("AudioManager")
						if audio != null:
							if i == 2: audio.set_bgm_volume(ratio)
							else: audio.set_sfx_volume(ratio)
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
		var rows := [
			["PLAY", "ESC"], ["ALTAR", "E"],
			["NOTE", "BGM"], ["SPK", "SFX"], ["CRT", "C"], ["PWR", "Q"]
		]
		if menu.book != null:
			rows.insert(5, ["NOTE", "J"])
		if menu.has_title_row():
			rows.insert(rows.size() - 1, ["HOME", "H"])
		var row_h := floorf((ph - 44.0) / float(rows.size()))
		for i in rows.size():
			var rr := Rect2(lx, py + 22.0 + float(i) * row_h, lw, row_h - 6.0)
			row_rects.append(rr)
			var sel: bool = (i == menu.selected)
			draw_rect(rr, Color("#123047") if sel else Color("#0b1c2d"))
			draw_rect(rr, Color("#ffe26d") if sel else Color("#285166"), false, 1.5 if sel else 1.0)
			var cy := rr.position.y + (rr.size.y - 11.0 * sc) * 0.5
			Keycaps.draw_glyph(self, Vector2(rr.position.x + 10.0, cy + 2.0 * sc), rows[i][0], sc,
				Color("#ffe26d") if sel else Color("#80d8e8"))
			Keycaps.draw_keycap(self, Vector2(rr.position.x + 28.0 * sc, cy), rows[i][1], sc * 0.9,
				Color("#ffe26d") if sel else Color("#7bf4ff"), false, 1.0)
			if menu.book != null and i == 5:
				menu.book.draw_progress(self, rr, menu.reading)
			if i in [2, 3]:
				var v := bgm_v if i == 2 else sfx_v
				var bx := rr.position.x + 76.0 * sc
				var bw := maxf(48.0, rr.end.x - bx - 12.0)
				var bar := Rect2(bx, rr.get_center().y - 5.0, bw, 10.0)
				bar_rects[i] = bar
				draw_rect(bar, Color("#050c16"))
				draw_rect(bar, Color("#37697f"), false, 1.0)
				for seg in 10:
					var sw := (bw - 4.0) / 10.0
					var sr := Rect2(bar.position.x + 2.0 + float(seg) * sw, bar.position.y + 2.0, sw - 2.0, 6.0)
					draw_rect(sr, Color("#6cf5ff") if (float(seg) + 0.5) / 10.0 <= v else Color("#183246"))
			elif i == 4:
				for p in 3:
					var pr := Rect2(rr.end.x - 52.0 + float(p) * 14.0, rr.get_center().y - 5.0, 10.0, 10.0)
					draw_rect(pr, Color("#ffd36b") if p <= crt_i else Color("#183246"))
					draw_rect(pr, Color("#6cf5ff") if p == crt_i else Color("#2c5870"), false, 1.0)
		# 右侧：完整像素键位图鉴卡（零文本纯图标+键帽）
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
			["K", "puffer", Color("#ffd36b")],
			["SHIFT", "octopus", Color("#cf8dff")],
			["M", "CRT", Color("#7fdccb")],
		]
		var gs := minf(sc, 1.8)
		var g_row := floorf((guide.size.y - 20.0) / float(binds.size()))
		for j in binds.size():
			var gy := guide.position.y + 12.0 + float(j) * g_row
			Keycaps.draw_keycap(self, Vector2(guide.position.x + 14.0, gy), binds[j][0], gs, binds[j][2], false, 1.0)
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

extends Node2D
## 所有菜单文字和鼠标热区使用同一套 640×360 坐标。
const FONT := preload("res://assets/ui/MenuSerifSC.ttf")
const Keys := preload("res://scripts/gameplay_keys.gd")
const ITEMS := [["新游戏","New Game"], ["继续游戏","Continue"], ["鉴赏厅","Gallery"], ["设置","Settings"], ["退出游戏","Quit"]]
const OPTIONS := [["音乐音量","Music"], ["音效音量","Effects"], ["全屏显示","Fullscreen"], ["按键设置","Key Bindings"], ["语言设置","Language"], ["返回","Back"]]
const ICE := Color("#91edff")
const PEARL := Color("#ecfcff")
const INK := Color("#b9dcf7")
const DIM := Color("#708bad")
const COLUMN := 504.0
const VOLUME_OFFSET := 5.0
const VOLUME_WIDTH := 87.0
var screen
var selected := 0
var settings := false
var from_pause := false
var english := false
var prefs := ""
var controls := preload("res://scripts/title_controls.gd").new()
var gallery := preload("res://scripts/title_gallery.gd").new()

func reset() -> void:
	settings = false
	selected = 1 if enabled(1) else 0
	load_preferences()

func load_preferences() -> void:
	if prefs.is_empty():
		var base: String = screen._main._slot_base_override
		prefs = "user://title_audio.cfg" if base.is_empty() else base + ".audio.cfg"
		var cfg := ConfigFile.new()
		if FileAccess.file_exists(prefs) and cfg.load(prefs) == OK:
			var audio = screen._audio()
			audio.set_bgm_volume(float(cfg.get_value("audio", "music", 1.0)))
			audio.set_sfx_volume(float(cfg.get_value("audio", "effects", 1.0)))
			english = cfg.get_value("menu","language","zh") == "en"
		var saved: Variant = cfg.get_value("menu","keys",Keys.DEFAULTS)
		if not saved is Array or not Keys.apply(saved):
			Keys.apply(Keys.DEFAULTS)

func save_preferences() -> void:
	var cfg := ConfigFile.new()
	var audio = screen._audio()
	cfg.set_value("audio", "music", audio.bgm_volume)
	cfg.set_value("audio", "effects", audio.sfx_volume)
	cfg.set_value("menu", "language", "en" if english else "zh")
	cfg.set_value("menu", "keys", Keys.keys)
	if cfg.save(prefs) != OK:
		push_warning("设置仅在本次运行生效")

func local(cn: String, en: String) -> String:
	return en if english else cn

func enabled(row: int) -> bool:
	return settings or row >= 2 or screen.first_slot(row == 0) >= 0

func _rows() -> int:
	if settings:
		return OPTIONS.size()
	return ITEMS.size() - int(OS.has_feature("web"))

func _navigate(direction: int) -> void:
	for i in _rows():
		selected = posmod(selected + direction, _rows())
		if enabled(selected):
			break
	screen._sfx("menu_touch", -6.0)

func _back() -> void:
	settings = false
	selected = 3
	screen._sfx("menu_touch", -5.0)

func _volume(row: int, value: float) -> void:
	var audio = screen._audio()
	value = clampf(snappedf(value, 0.1), 0.0, 1.0)
	if row == 0:
		audio.set_bgm_volume(value)
	else:
		audio.set_sfx_volume(value)
	screen._sfx("menu_touch", -4.0)
	save_preferences()

func _adjust(direction: int) -> void:
	if selected < 2:
		var audio = screen._audio()
		var value: float = audio.bgm_volume if selected == 0 else audio.sfx_volume
		_volume(selected, value + 0.1 * direction)
	elif selected == 2:
		screen._main._toggle_fullscreen()
	elif selected == 4:
		english = not english
		save_preferences()

func _activate() -> void:
	if not enabled(selected):
		return
	if settings:
		match selected:
			2, 4: _adjust(1)
			3: controls.open()
			5: _back()
		return
	match selected:
		0, 1: screen.open_slots(selected == 0)
		2: gallery.open(self)
		3:
			settings = true
			selected = 0
			screen._sfx("menu_touch", -4.0)
		4: screen._main.shutdown()

func open_paused(parent: CanvasLayer) -> void:
	load_preferences()
	from_pause = true
	settings = true
	selected = 0
	reparent(parent, false)
	show()
	queue_redraw()

func close_paused() -> void:
	hide()
	reparent(screen, false)
	from_pause = false
	settings = false
	controls.active = false
	controls.capture = false

func _column() -> float:
	return 320.0 if from_pause else COLUMN

func _start_y() -> int:
	return 86 if settings else (115 if OS.has_feature("web") else 96)

func _step() -> int:
	return 40 if settings else 44

func handle(event: InputEvent) -> void:
	var key := KEY_NONE
	var p := Vector2(-1,-1)
	var click := false
	if event is InputEventKey and event.pressed and not event.echo:
		key = event.keycode
	elif from_pause and event.is_action_pressed("pause_game"):
		key = KEY_ESCAPE
	elif event is InputEventJoypadButton and event.pressed:
		key = {JOY_BUTTON_DPAD_UP: KEY_UP, JOY_BUTTON_DPAD_DOWN: KEY_DOWN,
			JOY_BUTTON_DPAD_LEFT: KEY_LEFT, JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT,
			JOY_BUTTON_A: KEY_ENTER, JOY_BUTTON_START: KEY_ENTER,
			JOY_BUTTON_B: KEY_ESCAPE}.get(event.button_index, KEY_NONE)
	elif event is InputEventMouseMotion or event is InputEventMouseButton:
		p = event.position * Vector2(640, 360) / get_viewport_rect().size
		click = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	else:
		return
	if controls.active:
		controls.handle(self, event, key, p, click)
		return
	if gallery.active:
		gallery.handle(self, key, p, click)
		return
	if p.x >= 0:
		var row := roundi((p.y - _start_y()) / _step())
		if row < 0 or row >= _rows() or absf(p.x - _column()) > (111 if settings else 86) or not enabled(row):
			return
		if selected != row:
			selected = row
			screen._sfx("menu_touch", -8.0)
		if click:
			if settings and row < 2:
				if p.x >= (_column() + VOLUME_OFFSET) - 6:
					_volume(row, (p.x - (_column() + VOLUME_OFFSET)) / VOLUME_WIDTH)
			else:
				_activate()
		return
	match key:
		KEY_UP, KEY_W: _navigate(-1)
		KEY_DOWN, KEY_S: _navigate(1)
		KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D:
			var direction := -1 if key in [KEY_LEFT, KEY_A] else 1
			if settings:
				_adjust(direction)
			else:
				_navigate(direction)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E, KEY_J: _activate()
		KEY_ESCAPE:
			if settings:
				_back()
			elif _rows() == 5:
				selected = 4

func _text(caption: String, center: Vector2, pixels: int, color: Color, spacing := 0) -> void:
	var spread := spacing > 0 and not english
	var width: float = (caption.length()-1)*(pixels+spacing)+pixels if spread else FONT.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
	var origin := (center + Vector2(-width*0.5, (FONT.get_ascent(pixels)-FONT.get_descent(pixels))*0.5)).round()
	for i in (caption.length() if spread else 1):
		var part := caption[i] if spread else caption
		draw_string(FONT, origin + Vector2(0,1), part, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, Color("#05142aba"))
		draw_string(FONT, origin, part, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)
		origin.x += pixels + spacing

func _glint(at: Vector2, pulse: float) -> void:
	for i in range(-7, 8):
		var half := 0.5 + 4.0 * pow(1.0 - absf(i) / 7.0, 4)
		draw_rect(Rect2(at.x - half, at.y + i, half * 2, 1), Color(ICE, pulse))
	draw_rect(Rect2(at - Vector2(1, 1), Vector2(2, 3)), PEARL)

func _draw() -> void:
	if screen.phase == screen.Phase.SLOTS:
		var heading := local("选择空位","Choose an empty slot") if screen.new_slot else local("选择存档","Load Game")
		_text(heading, Vector2(320, 39), 18, PEARL, 3)
		for i in screen.slots.size():
			var slot: Dictionary = screen.slots[i]
			var caption := local("空位","Empty")
			if slot.exists:
				caption = local("已通关","Complete") if slot.get("completed",false) else local("已有存档","Saved")
			elif slot.get("blocked",false):
				caption = local("无法读取","Unreadable")
			_text(caption, Vector2(140+i*180,340), 13, PEARL if screen.slot_allowed(i) else DIM)
		return
	if screen.phase != screen.Phase.TITLE and not from_pause:
		return
	if controls.active:
		controls.paint(self)
		return
	if gallery.active:
		gallery.paint(self)
		return
	var pulse := 0.8 + 0.2 * sin(screen.time_sec * 2.4)
	if settings:
		_text(local("设置","Settings"), Vector2(_column(),38), 21, PEARL, 5)
	for i in _rows():
		var center := Vector2(_column(), _start_y() + _step()*i)
		var active := i == selected
		var ink := PEARL if active else (INK if enabled(i) else DIM)
		var caption: String = (OPTIONS if settings else ITEMS)[i][int(english)]
		if settings and i in [0,1,2,4]:
			_text(caption, center-Vector2(54,0), 15, ink, 1)
			if i < 2:
				var audio = screen._audio()
				var value: float = audio.bgm_volume if i == 0 else audio.sfx_volume
				for j in 10:
					draw_rect(Rect2((_column() + VOLUME_OFFSET)+j*9,center.y-3,7,6), ICE if j < roundi(value*10) else Color("#325379"))
			else:
				var full := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
				var value := local("简体中文","English") if i == 4 else (local("开启","On") if full else local("关闭","Off"))
				_text(value, center+Vector2(49,0), 15, ICE)
			if active:
				_glint(center-Vector2(108,0), pulse)
		else:
			var size_px := (18 if active else 16) if settings else (22 if active else 19)
			_text(caption, center, size_px, ink, 4 if caption.length()>2 else 8)
			if active:
				var gap: float = (FONT.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x*0.5 if english else caption.length()*13) + 16
				for side in [-1,1]:
					_glint(center + Vector2(side*gap,0), pulse)
					for j in 22:
						draw_rect(Rect2(center.x+side*(gap+5+j),center.y,1,1), Color(ICE,pulse*(22-j)/34.0))
	if settings and selected in [0,1,4]:
		_text(local("左右调节","Left / Right to change"), Vector2(_column(),332), 12, INK)
	elif not settings and not enabled(0):
		_text(local("存档已满","All slots full"), Vector2(_column(),320), 13, INK)

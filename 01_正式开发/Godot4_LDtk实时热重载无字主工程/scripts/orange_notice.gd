extends Node2D
## 只展示已经结算的奖励，确认时不再写入存档。
const Lore := preload("res://scripts/orange_lore.gd")
const Art := preload("res://scripts/special_orange_art.gd")
const Hud := preload("res://scripts/wordless_hud.gd")
const FONT := preload("res://assets/ui/CitrusSC.ttf")
const WICK_FONT := preload("res://assets/ui/CitrusWickFallback.ttf")
const Keycaps := preload("res://scripts/pixel_keycap_fx.gd")
const TITLE_SIZE := 24
const BODY_SIZE := 12
const PAPER := Color("#fff7db")
const MIST := Color("#b6cce1")
const BUTTON := Rect2(-42,87,84,34)
const FILL := 0.36
const FILLED := 0.72
const WATER_Y := -37

# 无窗口的路线回放不等待人工输入。界面验收显式开启。
var enabled := DisplayServer.get_name() != "headless"
var current := 0
var count := 0
var gained := false
var capped := false
var elapsed := 0.0
var _english := false
var _paused_before := false
var _hover := false
var _pending: Array[Dictionary] = []
var _caption: Array
var _game
var _keys
var _shade: ImageTexture
var _glow: ImageTexture
static var title_font := _spaced_font(2)
static var body_font := _spaced_font(1)
static var compact_body_font := _spaced_font(0)

static func _spaced_font(gap: int) -> FontVariation:
	var variant := FontVariation.new()
	variant.base_font = FONT
	variant.fallbacks = [WICK_FONT]
	variant.spacing_glyph = gap
	return variant

func setup(game) -> void:
	_game = game
	# 键帽和确认共用同一套可选改键配置。
	_keys = game.get_script().get_script_constant_map().get("GameKeys")
	var overlay := CanvasLayer.new()
	overlay.name = "OrangeCollection"
	overlay.layer = 55
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	game.add_child(overlay)
	overlay.add_child(self)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	position = (get_viewport_rect().size / 2).round()
	clear_notice()

func clear_notice() -> void:
	if current != 0:
		get_tree().paused = _paused_before
	current = 0
	_pending.clear()
	hide()
	set_process(false)
	set_process_input(false)

func collect(id: int, total: int, increased: bool, maxed: bool) -> void:
	if not enabled:
		return
	_pending.append({"id":id, "total":total, "increased":increased, "maxed":maxed})
	if current == 0:
		_paused_before = get_tree().paused
		get_tree().paused = true
		_begin()

func _begin() -> void:
	var entry: Dictionary = _pending.pop_front()
	current = entry.id
	count = entry.total
	gained = entry.increased
	capped = entry.maxed and not gained
	var menu = _game.title_screen.get("menu") if _game.title_screen != null else null
	_english = menu != null and menu.english
	_caption = Lore.caption(current, _english)
	if _shade == null:
		_shade = _make_shade()
		_glow = _make_glow()
	elapsed = 0.0
	modulate.a = 0.0
	_hover = BUTTON.has_point(get_local_mouse_position())
	show()
	set_process(true)
	set_process_input(true)

func can_confirm() -> bool:
	return elapsed >= (0.25 if capped else FILLED)

func _input(event: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	var confirm := false
	if event is InputEventMouse:
		_hover = BUTTON.has_point(to_local(event.position))
		confirm = _hover and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		var interact: int = _keys.code(KEY_E) if _keys != null else KEY_E
		confirm = key == interact or event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
	elif event is InputEventJoypadButton:
		confirm = event.pressed and event.button_index == JOY_BUTTON_A
	elif event is InputEventScreenTouch:
		confirm = event.pressed and BUTTON.has_point(to_local(event.position))
	if not confirm or not can_confirm():
		return
	if _pending.is_empty():
		clear_notice()
	else:
		_begin()

func _process(dt: float) -> void:
	elapsed += dt
	modulate.a = smoothstep(0, 0.16, elapsed)
	queue_redraw()

# 同一层薄雾用于各幕，中央较深，保留房间边缘及原有光源。
static func _make_shade() -> ImageTexture:
	var img := Image.create(160,90,false,Image.FORMAT_RGBA8)
	for y in 90:
		for x in 160:
			var d := Vector2((x-79.5)/68.0,(y-44.5)/53.0).length()
			img.set_pixel(x,y,Color(0.012,0.027,0.075,lerpf(0.94,0.42,smoothstep(0.14,1.12,d))))
	return ImageTexture.create_from_image(img)

static func _make_glow() -> ImageTexture:
	var img := Image.create(40,40,false,Image.FORMAT_RGBA8)
	for y in 40:
		for x in 40:
			var distance := Vector2(x-19.5,y-19.5).length()
			img.set_pixel(x,y,Color(1,1,1,pow(maxf(0,1-distance/20.0),2)))
	return ImageTexture.create_from_image(img)

static func text_font(line: String, px: int) -> Font:
	if px == TITLE_SIZE:
		return title_font
	if body_font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > 298:
		return compact_body_font
	return body_font

func _text(line: String, y: int, px: int, ink: Color, x := 0) -> void:
	var font := text_font(line, px)
	var w := font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var at := Vector2(x-roundf(w/2),y)
	draw_string(font,at+Vector2(0,px/12),line,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color("#030717",ink.a))
	draw_string(font,at,line,HORIZONTAL_ALIGNMENT_LEFT,-1,px,ink)

func _draw() -> void:
	if current == 0:
		return
	draw_texture_rect(_shade,Rect2(-position,get_viewport_rect().size),false)
	_draw_fruit()
	var fade := smoothstep(0.10,0.30,elapsed)
	_text(_caption[0],11,TITLE_SIZE,Color(PAPER,fade))
	_text(_caption[1],35,BODY_SIZE,Color(MIST,fade))
	if capped:
		_text(("Collected %d" if _english else "已收藏 %d 枚") % count,67,BODY_SIZE,Color(MIST,fade))
	else:
		_draw_progress()
	if can_confirm():
		_draw_button()

func _draw_fruit() -> void:
	var fruit := Art.texture_for(current)
	var tint := Art.glow_color(current)
	var t := 1.0-pow(1.0-clampf(elapsed/0.32,0,1),3)
	var size := 16*(2+roundi(2*t))
	var top := WATER_Y-roundi(size*t)-roundi((5+sin(elapsed*2.7)*2)*t)
	var visible_rows := mini(size,WATER_Y-top)
	draw_texture_rect(_glow,Rect2(-80,WATER_Y-116,160,160),false,Color(tint,0.30*t))
	if visible_rows > 0:
		draw_texture_rect_region(fruit,Rect2(-size/2,top,size,visible_rows),Rect2(0,0,16,16.0*visible_rows/size))
	# 果实浮出水面，下方只留一小段被水纹打散的倒影。
	for row in 8:
		var dx := roundf(sin(row*2.4+elapsed*3.0)*(row+1))
		var src := Rect2(0,15-row,16,1)
		draw_texture_rect_region(fruit,Rect2(dx-size/2,WATER_Y+row*2+1,size,2),src,Color(0.65,0.91,1.0,(8-row)*0.055*t))
	for i in 22:
		var phase := fposmod(elapsed*0.37+i*0.618,1.0)
		var side := 1 if i%2 else -1
		var x := roundi((i*11%32+phase*48)*side)
		var y := WATER_Y+(i*7%5)*2
		var w := 4+i*13%17
		draw_rect(Rect2(x-w/2,y,w,1),Color(tint,sin(phase*PI)*(0.52 if y == WATER_Y else 0.21)))
	for i in 11:
		var phase := fposmod(elapsed*(0.24+i*0.009)+i*0.38,1.0)
		var x := (36+i*23%40)*(1 if i%2 else -1)+roundi(3*sin(i+phase*9))
		var pos := Vector2(x,WATER_Y-roundi(phase*(48+i*7%40)))
		var alpha := sin(phase*PI)
		if i%3 == 0:
			draw_rect(Rect2(pos+Vector2(0,1),Vector2(5,3)),Color(tint,alpha*0.45))
			draw_rect(Rect2(pos+Vector2(1,0),Vector2(3,5)),Color(tint,alpha*0.35))
			draw_rect(Rect2(pos+Vector2.ONE,Vector2(3,3)),Color("#07172c",alpha))
			draw_rect(Rect2(pos+Vector2.ONE,Vector2.ONE),Color(PAPER,alpha))
		else:
			draw_rect(Rect2(pos,Vector2(2,2)),Color(tint,alpha*0.7))

func _draw_progress() -> void:
	var slots: int = _game.SPECIAL_ORANGES_PER_HEART
	var last := (count-1)%slots
	var fill := smoothstep(FILL,FILLED-0.14,elapsed)
	var pulse := sin(PI*clampf((elapsed-FILLED)*2.6,0,1))
	var extra := 12 if gained else 0
	for i in slots:
		var p := Vector2(-34+12*i-extra,59)
		var amount := 1.0 if i < last else (fill if i == last else 0.0)
		draw_rect(Rect2(p-Vector2.ONE,Vector2(10,10)),Color("#060c1a"))
		draw_rect(Rect2(p,Vector2(8,8)),Color("#36506a"))
		draw_rect(Rect2(p+Vector2(1,1),Vector2(6,6)),Color("#15273d"))
		var h := roundi(8*amount)
		if h > 0:
			draw_rect(Rect2(p+Vector2(0,8-h),Vector2(8,h)),Color("#ff9f41"))
			draw_rect(Rect2(p+Vector2(0,8-h),Vector2(8,2)),Color("#ffdf83"))
			if i == last and fill < 1.0:
				draw_rect(Rect2(p+Vector2(-1,7-h),Vector2(10,2)),PAPER)
	# 将这一次的进度直接映在空心上，第四格填满时整颗心跳动一次。
	var scale_px := 3 if gained and pulse > 0.48 else 2
	var r := Rect2(26-extra-roundi(4.5*scale_px),63-4*scale_px,9*scale_px,8*scale_px)
	draw_texture_rect(Hud._get_heart(0),r,false)
	draw_texture_rect(Hud._get_heart(2),r,false,Color(1,1,1,0.32))
	# 9×8 的心形贴图首尾是描边，按内部可见的 6 行计算亮度。
	var to_heart := smoothstep(FILLED-0.18,FILLED,elapsed)
	var rows := 1+roundi(6*(last+to_heart)/slots)
	if rows > 1:
		var from_y := 8-rows
		var filled := r.grow_individual(0,-from_y*scale_px,0,0)
		draw_texture_rect_region(Hud._get_heart(2),filled,Rect2(0,from_y,9,rows))
	if gained:
		_text("+1",68,BODY_SIZE,Color(PAPER,to_heart),36)

func _draw_button() -> void:
	var a := 1.0 if _hover else 0.78+0.12*sin(elapsed*3.2)
	var size := Keycaps.keycap_size("E",2)
	var at := BUTTON.get_center()-Vector2(16,0)-(size/2).round()
	Keycaps.draw_keycap(self,at,"E",2,PAPER if _hover else MIST,_hover,a)
	_text("OK" if _english else "确认",109,BODY_SIZE,Color(PAPER,a),14)

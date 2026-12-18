extends Node2D
const GameKeys := preload("res://scripts/gameplay_keys.gd")
const RELIEF := preload("res://scripts/act3_jelly_relief.gdshader")
const CORE_A := "A3_12:perm_lung_core_a"
const CORE_B := "A3_11:perm_lung_core_b"
const CHANNEL := "perm_jelly_votive"
const FIGURE := [
	"...........hhh....",
	"..........hjjjh...",
	".........hjjjssb..",
	".........hjsbbjb..",
	".........jsbbbgb..",
	"........hjsbbjb..g",
	".......hjssjb...g.",
	"......hjhhsg...jg.",
	"......jssshj..jj..",
	".....hjsbsjhgjj...",
	".....jjsbsbbhj....",
	"....hjsbgsb..b....",
	"....jssbgsb.......",
	"...hjsbsssb.......",
	"...jssbsshhhb.....",
	"..hjssshjjjjjb....",
	"..jssjjssbbbsb....",
	".hjsjssbbjjjsb....",
	"gsssjhhhhggggb....",
	"bbbbbbbbbbbbbb...."]
const INK := {"b": Color("#0a172a"), "j": Color("#9ac0c3"), "w": Color("#f6efd5"),
	"s": Color("#51637c"), "h": Color("#b3e7cd"), "g": Color("#e7b872"), "m": Color("#936346")}
var plate: ColorRect
var gaze := Vector2.ZERO
var candles: Array[Area2D] = []
var e_held := false
var fires := 0
var rise := 0.0
var t := 0.0
var eye: Vector2

# 沿用紫烛的距离判定和频道记录。未布置仪式的水母房仍然直接开战。
static func mount(boss: Node2D, flags: Dictionary) -> Node2D:
	var wicks: Array[Area2D] = []
	var awakened: bool = flags.has(str(boss.room.level.identifier) + ":" + CHANNEL) or boss.state == boss.State.DEFEATED
	for candle: Area2D in boss.room.by_kind.get("PurpleCandle", []):
		if candle.get_meta("fields").get("channel", "") != CHANNEL:
			continue
		wicks.append(candle)
		# 上游风核与潮核保留各自的解锁用途，房内只检查三烛是否齐亮。
		candle.show()
		candle.set_meta("ignition_locked", awakened)
		var stand := Votive.new()
		stand.name = "JellyVotive"
		stand.room = boss.room
		candle.add_child(stand)
	if wicks.is_empty() or awakened:
		return null
	var ritual := new()
	ritual.candles = wicks
	ritual.eye = boss.center + Vector2(0, 18)
	boss.add_child(ritual)
	return ritual

func _ready() -> void:
	e_held = GameKeys.held(KEY_E)
	z_index = -2
	var pigment := CanvasItemMaterial.new()
	pigment.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = pigment
	plate = ColorRect.new()
	plate.size = Vector2(276, 208)
	plate.position = eye.round() - Vector2(138, 68)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.material = ShaderMaterial.new()
	plate.material.shader = RELIEF
	add_child(plate)

func step(delta: float, target: Vector2) -> void:
	t += delta
	var v := (target - eye) / Vector2(105, 96)
	gaze = gaze.lerp(v.limit_length(), 1.0 - exp(-delta * 11.0))
	var down := GameKeys.held(KEY_E)
	if down and not e_held:
		for candle in candles:
			var stand := candle.get_node("JellyVotive") as Votive
			if stand.can_light():
				stand.room.light_candle(candle)
				break
	e_held = down
	fires = 0
	for candle in candles:
		if candle.get_meta("lit", false):
			fires += 1
	if fires == candles.size():
		rise = minf(1.0, rise + delta / 1.7)
	plate.material.set_shader_parameter("gaze", gaze)
	plate.material.set_shader_parameter("tick", t)
	plate.material.set_shader_parameter("fires", float(fires))
	plate.material.set_shader_parameter("rise", rise)
	var blink := maxf(0.0, 1.0 - absf(fposmod(t, 5.2) - 3.6) * 9.0)
	if rise > 0.0:
		blink = maxf(blink, 1.0 - absf(rise - 0.11) * 10.0)
	plate.material.set_shader_parameter("blink", blink)
	modulate.a = 1.0 - smoothstep(0.66, 1.0, rise)
	queue_redraw()

func _glyph(lines: Array, pos: Vector2, flip: int, lit: bool, shade: Color) -> void:
	for row in lines.size():
		for x in lines[row].length():
			var code: String = lines[row][x]
			if code == ".":
				continue
			var ink: Color = INK.get(code, Color("#fc8bff") if lit else Color("#0d0d22"))
			draw_rect(Rect2(pos+Vector2(flip*x, row), Vector2.ONE), ink*shade)

func _draw() -> void:
	var c := eye.round()
	# 两列跪拜者朝向壁画中央。
	for side: int in [-1, 1]:
		for i in 3:
			var base := c+Vector2(side*(38+25*i), 87+3*i)
			_glyph(FIGURE, base, -side, false, Color(.61, .70, .74, 1.))
			draw_rect(Rect2(base+Vector2(-side*8-10, 20), Vector2(21, 1)), Color("#527383"))
			draw_rect(Rect2(base+Vector2(-side*8-7, 22), Vector2(15, 1)), Color("#274356"))
	if rise > 0.0:
		for i in 70:
			var dir := Vector2.from_angle(i*2.4)
			var q := fposmod(i*.23+rise*1.75, 1.)
			var a := c+dir*(1.-q)*100
			draw_rect(Rect2(a.round(), Vector2(2, 2)), Color(.71, .95, 1., sin(PI*q)))

# 造型和交互都跟随原有烛台实体，战斗显形移除壁画后仍然保留。
class Votive extends Node2D:
	const Keycaps := preload("res://scripts/pixel_keycap_fx.gd")
	const BELL := [
		".......bbgggbb.......",
		".....bgghhhhhggb.....",
		"...bgwhhcccccchhgb...",
		"..bwhccsshhhscccchb..",
		".bhccsbbgggggbbscchb.",
		".bhcsbghhxxxhhgbsccb.",
		"bhcssbbhhxxxhhbbssccb",
		"bssccssbbgggbbssccssb",
		"bggbbhhcsbbbscchbbggb",
		".bb..bgggbbbgggb..bb.",
	]
	const INK := {"b": Color("#101329"), "g": Color("#e8aa57"), "w": Color("#fffad8"),
		"h": Color("#9bfff0"), "c": Color("#39b6cb"), "s": Color("#365482"), "x": Color("#14142e")}
	const FIRE := {"g": Color("#ffc96f"), "c": Color("#bd72ff"), "s": Color("#703db1"),
		"h": Color("#ffe3ff"), "x": Color("#fffaff")}
	var candle: Area2D
	var room: Node2D
	var phase := 0.0

	func _ready() -> void:
		candle = get_parent()
		position.y = roundf(candle.get_meta("size").y * 0.5)
		z_index = 3
		var pigment := CanvasItemMaterial.new()
		pigment.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = pigment
		candle.get_node("Art").hide()
		candle.get_node("Glow").position.y = position.y - 26

	func can_light() -> bool:
		if candle.get_meta("lit", false) or candle.get_meta("ignition_locked", false):
			return false
		var hero: Node2D = room.player
		return hero.is_physics_processing() and hero.body_rect().get_center().distance_to(candle.global_position) <= hero.tile * room.CANDLE_RADIUS_TILES

	func _process(delta: float) -> void:
		phase += delta
		queue_redraw()

	func _draw() -> void:
		var lit: bool = candle.get_meta("lit", false)
		var accent: Color = FIRE.c if lit else INK.c
		# 石座、弯曲的腕足与发光的伞缘。
		draw_rect(Rect2(-8,-3,17,3), INK.b)
		draw_rect(Rect2(-7,-2,15,1), INK.g)
		draw_rect(Rect2(-5,-3,11,1), INK.s)
		for arm in range(-2,3):
			for i in 6:
				var dx := roundi(sin(phase * 2.1 + arm * 1.4 + i * 0.9))
				var x := arm * 4 + dx
				draw_rect(Rect2(x-1,-10+i,3,1), INK.b)
				draw_rect(Rect2(x,-10+i,1,1), INK.h if i == 5 else accent)
		for y in BELL.size():
			for x in BELL[y].length():
				var ch: String = BELL[y][x]
				if ch != ".":
					draw_rect(Rect2(x-10,y-18,1,1), FIRE.get(ch,INK[ch]) if lit else INK[ch])
		# 伞冠上方的金色烛托、蜡泪和灯芯。
		draw_rect(Rect2(-4,-21,9,4), INK.b)
		draw_rect(Rect2(-4,-20,9,2), INK.g)
		draw_rect(Rect2(-3,-29,7,10), INK.b)
		draw_rect(Rect2(-2,-28,5,9), Color("#f4aa92"))
		draw_rect(Rect2(-2,-28,3,9), INK.w)
		draw_rect(Rect2(-3,-28,7,2), INK.w)
		draw_rect(Rect2(2,-27,1,5), INK.w)
		draw_rect(Rect2(0,-30,1,2), INK.g)
		if lit:
			for y in 10:
				var w := roundi(3.3*sin(pow(y/10.0,0.67)*PI))
				var dx := roundi(2.0*sin(phase*8.0-y*0.32)*(1.0-y/10.0))
				draw_rect(Rect2(dx-w,y-39,2*w+1,1), Color("#bd55ff"))
				if w >= 2:
					draw_rect(Rect2(dx-w+1,y-39,2*w-1,1), Color("#ffbfff"))
					draw_rect(Rect2(dx-1,y-39,3,1), Color("#fffaf2"))
		else:
			draw_rect(Rect2(-1,-31,3,2), Color("#ee92ff"))
			if can_light():
				var sz := Keycaps.keycap_size("E")
				Keycaps.draw_keycap(self, Vector2(-roundf(sz.x/2), -46 + roundf(sin(phase*5))), "E", 1.0, INK.g)

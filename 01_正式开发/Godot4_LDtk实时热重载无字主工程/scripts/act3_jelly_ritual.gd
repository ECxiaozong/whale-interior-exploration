extends Node2D
const RELIEF := preload("res://scripts/act3_jelly_relief.gdshader")
const CORE_A := "A3_12:perm_lung_core_a"
const CORE_B := "A3_11:perm_lung_core_b"
const CHANNEL := "perm_jelly_votive"
# 伞缘、触手和独眼借用壁画的轮廓，三盏烛的眼在各自点燃时变紫。
const VOTIVE := [
	"......bgggb......",
	"....bwwwjjjsb....",
	"...bwhhhjjjjjb...",
	"..bhhjbbgbbjjsb..",
	".bhjbbhhxhhbbjsb.",
	"bhbbhhwwxwhhhhbsb",
	"bssjbbhhxhhbbjssb",
	"bgggssbbgbbssgggb",
	".bbsgggggggggsbb.",
	"..sh..b.h.b..hs..",
	".bh..h..s..h..hb.",
	".jg..g..g..g..gj.",
	"...b.........b...",
	"..bgggggggggggb..",
	".bbbbbbbbbbbbbbb.",
]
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
var unlocked := false
var fires := 0
var rise := 0.0
var t := 0.0
var eye: Vector2

# 沿用紫烛的距离判定和频道记录。未布置仪式的水母房仍然直接开战。
static func mount(boss: Node2D, flags: Dictionary) -> Node2D:
	var wicks: Array[Area2D] = []
	var ready_to_light := flags.has(CORE_A) and flags.has(CORE_B)
	var awakened: bool = flags.has(str(boss.room.level.identifier) + ":" + CHANNEL) or boss.state == boss.State.DEFEATED
	for candle: Area2D in boss.room.by_kind.get("PurpleCandle", []):
		if candle.get_meta("fields").get("channel", "") != CHANNEL:
			continue
		wicks.append(candle)
		candle.hide()
		candle.set_meta("ignition_locked", awakened or not ready_to_light)
	if wicks.is_empty() or awakened:
		return null
	var ritual := new()
	ritual.candles = wicks
	ritual.unlocked = ready_to_light
	ritual.eye = boss.center + Vector2(0, 18)
	boss.add_child(ritual)
	return ritual

func _ready() -> void:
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
	fires = 0
	for candle in candles:
		if candle.get_meta("lit", false):
			fires += 1
	if unlocked and fires == candles.size():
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
	for candle in candles:
		var foot := candle.position + Vector2(0, candle.get_meta("size").y * 0.5)
		_draw_candle(foot.round(), candle.get_meta("lit", false))
	if rise > 0.0:
		for i in 70:
			var dir := Vector2.from_angle(i*2.4)
			var q := fposmod(i*.23+rise*1.75, 1.)
			var a := c+dir*(1.-q)*100
			draw_rect(Rect2(a.round(), Vector2(2, 2)), Color(.71, .95, 1., sin(PI*q)))

func _draw_candle(p: Vector2, lit: bool) -> void:
	if not unlocked:
		draw_rect(Rect2(p-Vector2(8, 5), Vector2(16, 5)), Color("#0c1525"))
		draw_rect(Rect2(p-Vector2(7, 4), Vector2(14, 3)), Color("#3f536c"))
		draw_rect(Rect2(p-Vector2(6, 5), Vector2(12, 1)), Color("#9daebb"))
		draw_rect(Rect2(p-Vector2(3, 5), Vector2(6, 2)), Color("#0d1429"))
		for sign_x in [-1, 1]:
			draw_rect(Rect2(p+Vector2(sign_x*6-1, -6), Vector2(2, 4)), Color("#b19765"))
		return
	_glyph(VOTIVE, p-Vector2(8, 15), 1, lit, Color.WHITE)
	draw_rect(Rect2(p-Vector2(3, 25), Vector2(7, 11)), Color("#573469"))
	draw_rect(Rect2(p-Vector2(2, 25), Vector2(5, 10)), Color("#c89de6"))
	draw_rect(Rect2(p-Vector2(2, 24), Vector2(1, 13)), Color("#fff0e1"))
	draw_rect(Rect2(p-Vector2(3, 25), Vector2(7, 2)), Color("#fff0e1"))
	draw_rect(Rect2(p-Vector2(0, 28), Vector2(1, 3)), Color("#ed9f66"))
	if lit:
		for y in 11:
			var w := roundi(3.6*sin(pow(y/11., .69)*PI))
			var dx := roundi(2.*sin(9*t-y*.3)*(1.-y/10.))
			draw_rect(Rect2(p+Vector2(dx-w, y-37), Vector2(2*w+1, 1)), Color("#c655ff"))
			if w >= 2:
				draw_rect(Rect2(p+Vector2(dx-w+2, y-37), Vector2(2*w-3, 1)), Color("#fff0ff"))
	else:
		draw_rect(Rect2(p+Vector2(-1, -29), Vector2(3, 2)), Color("#d882ff"))

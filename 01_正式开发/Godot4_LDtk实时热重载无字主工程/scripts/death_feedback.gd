extends Node2D
## 贴在底部 HUD 上。死亡照常回档，不冻结场景，也不吞掉复活后的第一次操作。
const WARNING_SECONDS := 10.0
const NOTICE_SECONDS := 2.4
const INK := Color("#081126")
const FOAM := Color("#bdffff")
const WATER := Color("#47c7ed")
const HEART := [
	".hhh...hhh.", "hwwhh.hhhhd", "hwhhh.hhhhd", "hhhh.hhhhhd",
	".hh.hhhhhd.", "..hh.hhid..", "...h.hhd...", "....hid....", ".....d....."
]
const HIPPO := [
	"..dd..dd.......", ".dhhddhhd......", ".dhhhhhhddd....", ".dhxhxhhhhhdd..",
	".dhhxhhiwwwwwd.", ".dhxhxhwxdwxdwd", "..dhhhiwwwwwwwd", "...diihiiiiidd."
]
const BUBBLE := [".hhh.", "hwwih", "h...h", "i...i", ".iii."]
const SPIKES := ["..h...h...h..","..h...h...h..",".whi.whi.whi.",".whi.whi.whi.",".whi.whi.whi.","whhhihhhihhhi","iiiiiiiiiiiii"]
const BOLT := [".....hhh","....whh.","...whh..","..whh...","..hhhhhh","....hhi.","...hhi..","..hi....",".h......"]
const DROPLET := ["....h....","...whh...","...whh...","..whhhh..",".whhhhhi.","hwhhhhhhi","hwhhhhhhi",".hhhhhii.","..iiii..."]
const PULSE := ["....h........","....h........","...wh...h....","...hh..wh....","hhh.hi.h.hhhh",".....hh......",".....hh......",".....i......."]
const CRUSH := ["hhhhhhhhhhh","iiiiiiiiiii","....hhh....",".....h.....","...........",".....h.....","....hhh....","hhhhhhhhhhh","iiiiiiiiiii"]
const SHARD := [".....w.....","....whh....","...wh.hh...","..wh.hhhh..",".whhh.hhhh.","whhh.hhhhhi",".hhh.hhhhi.","..hhh.hhi..","...hh.hi...","....h.i....",".....i....."]

var _hero
var cause := ""
var waiting_for_input := false
var _left := 0.0
var _warning := 0.0
var _clock := 0.0

func bind_player(hero) -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_hero = hero
	hero.observed.connect(_observe)
	position = Vector2(160, 161)
	hide()

func _observe(event: String, data: Dictionary) -> void:
	if event != "health_change" or data.after != 0 or data.before <= 0:
		return
	cause = data.cause
	waiting_for_input = cause == "drowning"
	_left = NOTICE_SECONDS
	_clock = 0.0
	_warning = 0.0
	show()
	queue_redraw()

func clear_notice() -> void:
	cause = ""
	waiting_for_input = false
	_left = 0.0
	_warning = 0.0
	hide()

func _input(event: InputEvent) -> void:
	if not waiting_for_input or event.is_echo():
		return
	if (event is InputEventAction or event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) and event.is_pressed():
		waiting_for_input = false
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.6:
		waiting_for_input = false

func _process(dt: float) -> void:
	if _left > 0.0 and not waiting_for_input:
		_left -= dt
		if _left <= 0.0:
			clear_notice()
	_warning = maxf(0.0, _hero.submerged_seconds - (_hero.DROWN_SECONDS - WARNING_SECONDS))
	visible = _left > 0.0 or _warning > 0.0
	if visible:
		modulate.a = minf(1.0, _left / 0.45) if _left > 0 else 1.0
		_clock += dt
		queue_redraw()

func _stamp(rows: Array, x: int, y: int, tint: Color) -> void:
	var colors := {"h":tint, "w":FOAM, "i":tint.darkened(0.32), "d":tint.darkened(0.6), "x":INK}
	for j in rows.size():
		for i in rows[j].length():
			var key: String = rows[j][i]
			if key != ".":
				draw_rect(Rect2(x + i, y + j, 1, 1), colors[key])

func _waves(x: int, y: int, tint: Color) -> void:
	for i in 19:
		var crest := int((i + int(_clock * 5)) % 7 < 3)
		draw_rect(Rect2(x+i, y+crest, 1, 1), tint)
		draw_rect(Rect2(x+i, y+2+crest, 1, 1), tint.darkened(0.45))

func _draw() -> void:
	if _left <= 0.0:
		var air := ceili(3.0 * (1.0 - _warning / WARNING_SECONDS))
		for i in air:
			var y := roundi(sin(_clock * 4 + i))
			_stamp(BUBBLE, -10 + i*8, y, WATER if air > 1 else Color("#ff956c"))
		_waves(-9, 7, WATER)
		return
	draw_set_transform(Vector2(0, roundi((1.0-modulate.a)*4)))
	# 短小的缺口边框使图案在明亮的水面前也清晰。
	draw_rect(Rect2(-23,-11,46,22), INK)
	draw_rect(Rect2(-25,-9,50,18), INK)
	draw_rect(Rect2(-21,-11,42,1), Color("#395071"))
	draw_rect(Rect2(-21,10,42,1), Color("#263556"))
	_stamp(HEART, 6, -4, Color("#ff5277"))
	match cause:
		"drowning":
			_stamp(HIPPO, -18, -3, Color("#82b3e4"))
			_stamp(BUBBLE, -6, -8 + roundi(sin(_clock*4)), WATER)
			_waves(-20, 3, WATER)
		"acid":
			_stamp(DROPLET, -15, -7, Color("#bbf753"))
			_waves(-20, 3, Color("#83dc33"))
		"electric_jelly", "electric_jelly_shot", "jelly_discharge":
			_stamp(BOLT, -15, -4, Color("#ffda69"))
		"crush":
			_stamp(CRUSH, -16, -4, Color("#bbc1d3"))
		"pulse":
			_stamp(PULSE, -17, -4, Color("#ff867f"))
		"mirror_axis":
			_stamp(SHARD, -16, -5, WATER)
		"spike", "urchin", "urchin_bomb":
			_stamp(SPIKES, -17, -3, Color("#d6ddf0"))
		_:
			_stamp(HIPPO, -18, -4, Color("#82b3e4"))

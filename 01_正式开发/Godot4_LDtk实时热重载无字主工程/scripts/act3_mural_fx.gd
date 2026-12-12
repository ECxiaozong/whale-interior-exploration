extends Node2D

# Coordinates are chisel marks on a 108 × 54 tablet. A blank in the whale
# leaves the darker carving underneath visible between the flukes and flipper.
const WHALE := [
	"    bb               bbbbbbbbbbbbbbb      ",
	"     bbb         bbbblllllllllllllllb     ",
	"bb    bbb     bbblllllllbbbbbblllllllb    ",
	" bbb  bbbb  bbllllllllbbbbbbbbbbllllllbb  ",
	"  bbbbbbbbbbbllllllllbbbbbbbbbbbbbbbllleb ",
	"    bbbbbbbbbllllllllbbbbbbbbbbbbbbbbbbbb ",
	"      bbb  bblllllllllbbbbbbbbbbllllllbbb ",
	"            bbllllllllllbbbllllllllllbbb  ",
	"              bbbllbbllllllssssssssbbb    ",
	"                 bbb bbllbbsssssbbb       ",
	"                      bllb                ",
	"                       bb                 ",
]
const STONE := Color("#233840")
const PATINA := Color("#39595d")
const BONE := Color("#72a2a0")
const BELLY := Color("#a2b2a0")
var pixel_scale := 1

# A carved tide chart. Candlelight brings the whale and its song out of the stone.
class SongGallery extends Node2D:
	var illuminated := false
	var layer := Node2D.new()
	const JADE := Color("#70b1b5")
	const AMBER := Color("#f6c582")
	const SLATE := Color("#244354")

	func _init() -> void:
		z_index = 2
		var pigment := CanvasItemMaterial.new()
		pigment.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = pigment
		layer.use_parent_material = true
		layer.draw.connect(_paint_song)
		layer.modulate.a = 0.0
		add_child(layer)

	var earlier_candles := 0

	func set_bubbles(count: int) -> void:
		earlier_candles = count
		if count > 0:
			layer.modulate.a = 1.0
		layer.queue_redraw()

	func reveal() -> void:
		illuminated = true
		layer.queue_redraw()
		layer.create_tween().tween_property(layer, "modulate:a", 1.0, 1.4).set_trans(Tween.TRANS_SINE)

	func _draw() -> void:
		draw_rect(Rect2(-151,-62,302,124), Color("#101e31"))
		for i in 460:
			var x := (i * 67) % 286 - 143
			var y := (i * 113 + i * i) % 106 - 53
			draw_rect(Rect2(x,y,1+i%4,1),Color("#192d43"))
		for inset in [0,4]:
			draw_rect(Rect2(-150+inset,-61+inset,300-2*inset,122-2*inset), SLATE, false, 1)
		for x in range(-140,141,10):
			for y in [-57,57]:
				draw_rect(Rect2(x-2,y-1,4,2), Color("#466574"))
		for x in [-125,-95,-66,66,95,125]:
			var h := 25 + absi(x) % 23
			draw_rect(Rect2(x-6,46-h,12,h), SLATE)
			draw_rect(Rect2(x-9,42-h,18,4), Color("#365c6b"))
			draw_rect(Rect2(x-2,51-h,4,h-8), Color("#142b40"))
		for radius in [28,34,41,49]:
			draw_circle(Vector2.ZERO,radius,SLATE,false,1.0)
		for i in 3:
			for x in range(-142,142,2):
				var y := roundf(39 + i*6 + sin(x*0.1+i)*2)
				draw_rect(Rect2(x,y,2,1),Color("#427285"))

	func _paint_song() -> void:
		var inks := {"b":JADE,"l":Color("#397592"),"s":Color("#e0ebca"),"e":AMBER}
		for y in WHALE.size():
			for x in WHALE[y].length():
				var c: String = WHALE[y][x]
				if inks.has(c):
					layer.draw_rect(Rect2(x*4-84,y*4-21,4,4),inks[c])
		var lit := earlier_candles + int(illuminated)
		for i in maxi(3,lit):
			var p := Vector2(-124 + (i%24)*10, -32 - (i%3)*3 - (i/24)*10)
			var ink := AMBER if i < lit else SLATE
			for row in [" xx ","x  x","x  x"," xx "].size():
				var pattern: String = [" xx ","x  x","x  x"," xx "][row]
				for col in pattern.length():
					if pattern[col]=="x":
						layer.draw_rect(Rect2(p+Vector2(col,row)*2,Vector2(2,2)),ink)


# A small fragment of the sacrificial tablet, before the whale fell silent.
class BreathRelief extends Node2D:
	func _draw() -> void:
		var inks := {"b": Color("#84ced2"), "l": Color("#47828e"),
			"s": Color("#cce1c9"), "e": Color("#ffce86")}
		for y in WHALE.size():
			for x in WHALE[y].length():
				var symbol: String = WHALE[y][x]
				if inks.has(symbol):
					draw_rect(Rect2(x - 21, y - 3, 1, 1), inks[symbol])
		for point: Vector2 in [Vector2(7, -6), Vector2(4, -10), Vector2(9, -15)]:
			draw_circle(point, 1.5, Color("#9be3e3"), false, 1.0)
		draw_rect(Rect2(8, -16, 2, 2), Color("#eab1ff"))
		for x in [-17, -6, 6]:
			draw_rect(Rect2(x, 11, 8, 1), BONE)
			draw_rect(Rect2(x + 2, 13, 4, 1), PATINA)


static func build(size: Vector2) -> Node2D:
	var mural := new()
	mural.pixel_scale = maxi(1, floori(minf(size.x / 108.0, size.y / 54.0)))
	mural.z_index = -1
	return mural

func mark(x: int, y: int, w: int, h: int, ink: Color) -> void:
	draw_rect(Rect2((Vector2(x, y) - Vector2(54, 27)) * pixel_scale,
		Vector2(w, h) * pixel_scale), ink)

func _draw() -> void:
	# 上层密集的眼睛与下层跪拜者留出尺度差。
	for y in range(2,31):
		var span := mini(27, 6+int(y*1.6))-maxi(0,y-22)
		mark(54-span,y,2*span,1,STONE)
	for side in [-1,1]:
		for arm in 4:
			for j in range(19):
				var bend := roundi(sin(arm*1.7+j*0.25)*5)
				mark(54+side*(10+8*arm+bend+int(j*0.4)),16+arm*2+j,5-j/5,1,PATINA)
	for eye in [Vector3i(54,14,9),Vector3i(45,8,4),Vector3i(63,8,4),Vector3i(39,17,4),Vector3i(69,17,4),Vector3i(47,23,5),Vector3i(61,23,5),Vector3i(54,5,3)]:
		for j in range(-eye.z/2,eye.z/2+1):
			var span := maxi(1,eye.z-2*absi(j))
			mark(eye.x-span,eye.y+j,2*span,1,BONE)
		mark(eye.x-1,eye.y-eye.z/2,2,eye.z,Color("#122335"))
		mark(eye.x,eye.y-1,1,1,Color("#ffc076"))
	for row in 2:
		for i in 7-row:
			var x := 12+14*i+row*7
			var y := 38+row*8
			var side := 1 if x<54 else -1
			mark(x+side*2,y,3,3,BELLY)
			mark(x,y+3,3,2,BONE)
			mark(x-side,y+4,3,2,PATINA)
			mark(x-2,y+6,7,1,PATINA)
			mark(x+side*4,y+4,2,1,BONE)

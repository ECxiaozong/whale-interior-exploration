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
	# A whale hangs below the single eye of a much larger abyssal creature.
	for y in range(1, 26):
		var span := mini(48, 13 + y * 3)
		mark(54-span,y,span*2,1,STONE)
	for y in range(-3,4):
		var span := 12-absi(y)*3
		mark(54-span,10+y,span*2,1,BONE)
	mark(53,7,3,7,STONE)
	for side: int in [-1,1]:
		for limb in 2:
			for y in range(23,44-limb*5):
				var bend := roundi(sin((y-23)*0.16)*8)
				mark(54+side*(24+limb*12+bend),y,maxi(1,6-(y-23)/4),1,PATINA)
	for row in WHALE.size():
		var band: String = WHALE[row]
		for col in band.length():
			match band[col]:
				"b": mark(33 + col, 32 + row, 1, 1, BONE)
				"l": mark(33 + col, 32 + row, 1, 1, PATINA)
				"s": mark(33 + col, 32 + row, 1, 1, BELLY)
				"e": mark(33 + col, 32 + row, 1, 1, Color("#eed49d"))

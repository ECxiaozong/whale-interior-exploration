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

static func build(size: Vector2) -> Node2D:
	var mural := new()
	mural.pixel_scale = maxi(1, floori(minf(size.x / 108.0, size.y / 54.0)))
	mural.z_index = -1
	return mural

func mark(x: int, y: int, w: int, h: int, ink: Color) -> void:
	draw_rect(Rect2((Vector2(x, y) - Vector2(54, 27)) * pixel_scale,
		Vector2(w, h) * pixel_scale), ink)

func _draw() -> void:
	# Incomplete incised arch, worn away at the two lower corners.
	for y in range(2, 50):
		var inset := maxi(0, 12 - y)
		mark(3 + inset, y, 102 - 2 * inset, 1, Color("#152631"))
		if y % 8 != 0:
			mark(4 + inset, y, 1, 1, PATINA)
			mark(102 - inset, y, 1, 1, PATINA)
	for i in 105:
		var x := 12 + (i * 37) % 84
		var y := 4 + (i * 29) % 44
		mark(x, y, 1 + i % 3, 1, STONE)
	# Deep relief: hooded idol, high shoulders, ridges converging on one eye.
	for y in range(3, 43):
		var width := mini(31, 4 + y / 2 + maxi(0, y - 16))
		mark(54 - width, y, width * 2, 1, STONE)
		if y % 4 < 2:
			mark(54 - width, y, 2, 1, PATINA)
			mark(52 + width, y, 2, 1, PATINA)
	for i in 14:
		mark(41 + i, 10 - mini(i, 13 - i) / 2, 1, 1, BONE)
		mark(54 + i, 10 + mini(i, 13 - i) / 2, 1, 1, PATINA)
	for y in range(-2, 3):
		var width := 8 - absi(y) * 2
		mark(54 - width, 12 + y, width * 2, 1, Color("#618280"))
	mark(53, 9, 2, 6, Color("#203440"))
	mark(52, 11, 1, 1, Color("#c5c995"))
	# Two suspension cords descend from the lintel to the whale's back.
	for x: int in [39, 66]:
		for y in range(4, 24):
			mark(x + y % 2, y, 1, 1, PATINA)
	for row in WHALE.size():
		var band: String = WHALE[row]
		for col in band.length():
			match band[col]:
				"b": mark(33 + col, 18 + row, 1, 1, BONE)
				"l": mark(33 + col, 18 + row, 1, 1, PATINA)
				"s": mark(33 + col, 18 + row, 1, 1, BELLY)
				"e": mark(33 + col, 18 + row, 1, 1, Color("#eed49d"))
	for x: int in [29, 44, 59, 74]:
		mark(x - 2, 31, 8, 2, BONE)
		mark(x, 33, 4, 9, PATINA)
		for y in range(34, 41, 3):
			mark(x + (y % 2), y, 2, 1, BONE)
		mark(x - 2, 42, 8, 2, BONE)
	# Each procession kneels inward, foreheads and arms above bent knees.
	for x: int in [17, 24, 35, 45, 62, 72, 82, 89]:
		var face := 1 if x < 54 else -1
		mark(x + face, 44, 2, 2, BELLY)
		mark(x, 46, 2, 2, PATINA)
		mark(x + face * 2, 47, 2, 1, BONE)
		mark(x - 1, 48, 4, 1, PATINA)
		mark(x - 2 * face, 49, 3, 1, BONE)

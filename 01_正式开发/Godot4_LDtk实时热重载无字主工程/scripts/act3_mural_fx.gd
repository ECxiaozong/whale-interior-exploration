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
	const SLATE := Color("#244354")

	func _init() -> void:
		z_index = 2
		var pigment := CanvasItemMaterial.new()
		pigment.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = pigment
		layer.use_parent_material = true
		layer.draw.connect(_paint_song)
		layer.modulate.a = 1.0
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
		# 画幅比原稿四周外扩 2px：石框外沿直接压住背后的长卷框，消掉发丝缝。
		draw_rect(Rect2(-153,-64,306,128), Color("#101e31"))
		for i in 460:
			var x := (i * 67) % 290 - 145
			var y := (i * 113 + i * i) % 110 - 55
			draw_rect(Rect2(x,y,1+i%4,1),Color("#192d43"))
		for inset in [0,4]:
			draw_rect(Rect2(-152+inset,-63+inset,304-2*inset,126-2*inset), SLATE, false, 1)
		for x in range(-142,143,10):
			for y in [-59,59]:
				draw_rect(Rect2(x-2,y-1,4,2), Color("#466574"))
		for x in [-127,-96,-67,67,96,127]:
			var h := 25 + absi(x) % 23
			draw_rect(Rect2(x-6,48-h,12,h), SLATE)
			draw_rect(Rect2(x-9,44-h,18,4), Color("#365c6b"))
			draw_rect(Rect2(x-2,53-h,4,h-8), Color("#142b40"))
			draw_rect(Rect2(x-6,48-h,2,h),Color("#427586"))
			draw_rect(Rect2(x-8,45-h,16,1),Color("#a48463"))
			for j in 3:
				draw_rect(Rect2(x-6,51-h+j*4,12,1),Color("#3c6272"))
		for radius in [34, 46, 49]:
			for x in range(-radius, radius+1):
				var y := roundi(sqrt(radius * radius - x * x))
				for side in [-1,1]:
					draw_rect(Rect2(x, side*y, 1, 1), SLATE)
					draw_rect(Rect2(side*y, x, 1, 1), SLATE)
		for i in 72:
			var u := Vector2.from_angle(i * TAU / 72.0)
			for j in (5 if i % 6 == 0 else 2):
				draw_rect(Rect2((u*(51+j)).round(),Vector2.ONE),Color("#af8867") if i % 6 == 0 else SLATE)
		for side in [-1,1]:
			for i in range(-140,141,7):
				var h := 1 + posmod(i, 3)
				draw_rect(Rect2(i, side*56-h, 3, 2*h), Color("#385064"))
				draw_rect(Rect2(i, side*56-h, 2, 1), Color("#8d775e"))
			for x in [-146, 145]:
				for j in range(-5,6):
					draw_rect(Rect2(x-5+absi(j),side*56+j,11-2*absi(j),1),Color("#70574f"))
				draw_rect(Rect2(x-1,side*56-1,3,3),Color("#f4cf87"))
		for i in 3:
			for x in range(-144,144,2):
				var y := roundf(41 + i*6 + sin(x*0.1+i)*2)
				draw_rect(Rect2(x,y,2,1),Color("#427285"))

	# 大长卷按原生像素逐列刻出背脊、腹褶和尾鳍；小石刻仍用紧凑的符号版。
	# 每个节点依次给出横坐标、轮廓上缘和下缘。
	const BACK := [
		Vector3(-85,0,3), Vector3(-82,-5,7), Vector3(-67,-10,13),
		Vector3(-46,-16,18), Vector3(-22,-20,20), Vector3(-9,-20,19),
		Vector3(12,-17,14), Vector3(26,-14,9), Vector3(35,-18,6),
		Vector3(38,-12,5), Vector3(54,-7,1), Vector3(64,-10,-3),
		Vector3(71,-17,-9), Vector3(73,-16,-14)]
	const FLUKE := [
		Vector3(48,-31,-30), Vector3(55,-30,-24), Vector3(64,-26,-16),
		Vector3(70,-19,-12), Vector3(75,-18,-10), Vector3(86,-23,-15),
		Vector3(92,-25,-24)]
	const FIN := [
		Vector3(-35,6,8), Vector3(-30,4,14), Vector3(-21,7,20),
		Vector3(-7,15,26), Vector3(9,24,30), Vector3(19,29,30)]

	func _carve(contour: Array, body: bool) -> void:
		var deep := Color("#15324c")
		var lapis := Color("#285775")
		var pearl := Color("#fae9b3") if illuminated else Color("#afe0d2")
		for i in range(1, contour.size()):
			var a: Vector3 = contour[i-1]
			var b: Vector3 = contour[i]
			for x in range(int(a.x), int(b.x)):
				var v := a.lerp(b, (x-a.x)/(b.x-a.x))
				var top := roundi(v.y)
				var bottom := roundi(v.z)
				var h := bottom - top
				var ridge := floori(h * (0.27 + 0.06 * sin(x * 0.17)))
				var jaw := roundi(h * (0.62 + 0.05 * cos(x * 0.14)))
				layer.draw_rect(Rect2(x, top-1, 1, h+4), Color("#09172b"))
				layer.draw_rect(Rect2(x, top, 1, h+1), lapis)
				layer.draw_rect(Rect2(x, top, 1, ridge), JADE.darkened(0.2))
				layer.draw_rect(Rect2(x, top, 1, 1), pearl)
				layer.draw_rect(Rect2(x, bottom, 1, 1), JADE)
				if body and x < 24:
					var cut := top + jaw
					var plate := bottom - cut
					layer.draw_rect(Rect2(x, cut, 1, plate), JADE)
					if x < -28:
						layer.draw_rect(Rect2(x, cut, 1, 2), deep)
						layer.draw_rect(Rect2(x, cut+2, 1, maxi(1, plate-3)), pearl)
						if posmod(x, 5) == 0:
							for j in range(3, plate):
								layer.draw_rect(Rect2(x + floori(j*j*0.024), cut+j, 1, 1), JADE.darkened(0.2))
				elif h > 6:
					layer.draw_rect(Rect2(x, top + ridge + 1, 1, 1), deep)
				if h > 12 and posmod(x * 71, 17) < 3:
					layer.draw_rect(Rect2(x, top + 2 + posmod(x * 3, 7), 1, 1), pearl)

	func _paint_song() -> void:
		_carve(FLUKE, false)
		_carve(BACK, true)
		_carve(FIN, false)
		# 眼眶的金边和三个独立泡印保持分离。
		layer.draw_rect(Rect2(-51,-1,10,4), Color("#12273e"))
		layer.draw_rect(Rect2(-49,-2,6,6), Color("#12273e"))
		layer.draw_rect(Rect2(-48,-1,4,4), Color("#fdb977"))
		layer.draw_rect(Rect2(-47,-1,2,3), Color("#142039"))
		layer.draw_rect(Rect2(-48,-1,2,1), Color.WHITE)
		for i in 5:
			var x := 5 + i * 8
			var y := -6 + roundi(sin(i * 0.44) * 3)
			layer.draw_rect(Rect2(x, y, 2, 1), Color("#e8bb89"))
		for i in 3:
			var p := Vector2(-108-i*15, -25-i*11)
			var ink := Color("#c293ff") if i < earlier_candles else Color("#503f69")
			var pattern := [" xx ","x  x","x  x"," xx "]
			for row in pattern.size():
				for col in pattern[row].length():
					if pattern[row][col] == "x":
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

extends RefCounted
## 先按向下的齿床拼合牙槽，再整体旋转。牙根向墙内多嵌 5px，尖端与 Tiled 碰撞面齐平。
const ROOT := 5
const LONG_WIDTH := 13
const SHORT_WIDTH := 11
const INK := Color("#0a1024")
const COLORS := {
	"#": INK, "b": Color("#203051"), "s": Color("#416082"), "i": Color("#77a5b2"),
	"d": Color("#4e203e"), "r": Color("#932147"), "c": Color("#db405c"),
	"p": Color("#f7796f"), "w": Color("#ffb986"), "h": Color("#fff1c9"),
	"t": Color("#76e1cf")
}
const HOOK := [
	"....#bbb#....",
	"..##bsisb##..",
	".#bsibbbsib#.",
	".#ibdrrrdbs#.",
	"#sbdrcpcrdbs#",
	"#bdrccpccrdb#",
	".#drphwppcr#.",
	".#rcphwpcrd#.",
	".#cwhwpcrd#..",
	".#pwhwpcr#...",
	"..#whwpcd#...",
	"..#chhwcr#...",
	"...#phwcr#...",
	"...#cphwp#...",
	"....#cphwc#..",
	".....#rpwh#..",
	".......#cpw#.",
	".........#ch#",
]
const FANG := [
	"....#bbb#....",
	"...#bsisb#...",
	"..#sibbbis#..",
	".#ibdrrrdbi#.",
	".#bdrcpcrdb#.",
	".#drccwppcr#.",
	".#rcphwppcr#.",
	"..#cwhwpcr#..",
	"..#pwhwpcr#..",
	"..#cwhwpcr#..",
	"...#phwcr#...",
	"...#phwcr#...",
	"...#cwhpr#...",
	"....#phc#....",
	"....#phc#....",
	".....ch#.....",
	".....#h#.....",
	"......h......",
]
const SHARD := [
	"....#bbb#....",
	"..##bsisb##..",
	".#bsibbbsib#.",
	".#ibbsssbbs#.",
	"#sbbssssbbbs#",
	"#bbisbbssiib#",
	".#sib#bbitb#.",
	".#ib#..#bs#..",
	"..#.....#i#..",
	".........#...",
]
static var _cache := {}

static func texture(size: Vector2i, direction: Vector2, broken: bool) -> ImageTexture:
	var key := Vector4i(size.x, size.y, int(direction.x), int(broken))
	if _cache.has(key):
		return _cache[key]
	var width := size.x if direction.y else size.y
	var height := (size.y if direction.y else size.x) + ROOT
	var img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(0, 2, width, 6), INK)
	img.fill_rect(Rect2i(0, 3, width, 3), COLORS.b)
	img.fill_rect(Rect2i(1, 4, width-2, 3), COLORS.s if broken else COLORS.d)
	img.fill_rect(Rect2i(1, 6, width-2, 1), COLORS.i if broken else COLORS.r)
	# 窄齿床只保留两枚弯牙和中央直齿，完整和破碎状态共用同一组牙位。
	var compact := width < 3 * LONG_WIDTH + 2 * SHORT_WIDTH
	var slots := [0, 2, 4] if compact else [0, 1, 2, 3, 4]
	for i: int in [1, 3, 0, 4, 2]:
		var slot := slots.find(i)
		if slot < 0:
			continue
		var motif := FANG if i == 2 else HOOK
		if broken:
			motif = SHARD
		var short := i % 2 == 1
		var span := SHORT_WIDTH if short else LONG_WIDTH
		var rows := mini(height, 10-i%3) if broken else height - (4 if short else 0)
		var left := roundi((slot + 0.5) * width / slots.size() - span * 0.5)
		for y in rows:
			var line: String = motif[roundi(y*(motif.size()-1.0)/(rows-1.0))]
			for x in span:
				var src := roundi(x*12.0/(span-1.0))
				var pixel := line[12-src if i>2 else src]
				if pixel != "." and left+x>=0 and left+x<width:
					img.set_pixel(left+x, y, COLORS[pixel])
	if direction.x:
		img.rotate_90(CLOCKWISE if direction.x > 0 else COUNTERCLOCKWISE)
	_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]

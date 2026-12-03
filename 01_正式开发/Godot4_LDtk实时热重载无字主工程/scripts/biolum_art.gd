extends RefCounted
## 深海生态光源程序化 16x16 像素艺术：发光电水母（2 帧游动+电弧态）与垂吊鮟鱇鱼诱饵光球。

const JELLY_PAL := {
	".": Color(0, 0, 0, 0),
	"o": Color("#132042"), # 深海靛蓝描边
	"d": Color("#3267ad"), # 伞盖暗部
	"m": Color("#54c8f2"), # 电光青主色
	"l": Color("#b3f6ff"), # 亮青边缘
	"h": Color("#ffffff"), # 核心白光
	"v": Color("#9f78ff"), # 紫蓝触须荧光
	"e": Color("#fff282"), # 电弧高光
}

const JELLY_FRAME_0 := [ # 伞盖舒展
	"....oooooooo....",
	"..oodmllllmdoo..",
	".odmllhhhhllmdo.",
	".odmlhllllhlmdo.",
	".odmmmmmmmmmdoo.",
	".oddmvmmmmvmdoo.",
	"..ooovvvvvvooo..",
	"...ov.ovvo.vo...",
	"...ov..ov..vo...",
	"..ov...ov...vo..",
	"..ov..ov....vo..",
	"...v..ov...vo...",
	"...v...v...v....",
	".......v........",
	"................",
	"................"
]

const JELLY_FRAME_1 := [ # 伞盖收缩推进
	".....oooooo.....",
	"...oodllllmoo...",
	"..odmlhhhhllmo..",
	"..odmlhllhlmmo..",
	"..odmmmmmmmmmo..",
	"..odmvmmmmvmdo..",
	"...oovvvvvvoo...",
	"....ov.ov.vo....",
	"...ov..ov..vo...",
	"...ov..ov..vo...",
	"....v..ov..v....",
	"...ov...v..ov...",
	"...v....v...v...",
	"........v.......",
	"................",
	"................"
]

const JELLY_ZAP := [ # 放电闪烁帧（触须泛电弧黄白）
	"....oooooooo....",
	"..oodmllllmdoo..",
	".odmllhhhhllmdo.",
	".odmlheeeehlmdo.",
	".odmmeemmeemmdo.",
	".oddmvmmmmvmdoo.",
	"..oooevvvveooo..",
	"..eov.ovvo.voe..",
	"...ev..ev..ve...",
	"..ov..eov...vo..",
	"..ev..ov...evo..",
	"...e..ov...e....",
	"...v...e...v....",
	".......e........",
	"................",
	"................"
]

const LURE_PAL := {
	".": Color(0, 0, 0, 0),
	"o": Color("#142b30"),
	"d": Color("#2a827d"),
	"m": Color("#5ef0d5"),
	"l": Color("#b8fff0"),
	"h": Color("#ffffff"),
	"w": Color("#ffe896"),
}

const LURE_BULB := [ # 12x12 发光鮟鱇诱饵肉球（居中在 16x16）
	"................",
	"................",
	"......oooo......",
	".....odmmdo.....",
	"....odmllmmo....",
	"...odmlhhllmo...",
	"...odmlhwhlmo...",
	"...odmllllmmo...",
	"....odmmmmmo....",
	".....odmmmo.....",
	"......oooo......",
	".......oo.......",
	"................",
	"................",
	"................",
	"................"
]

static var _cache := {}

static func _render(key: String, rows: Array, pal: Dictionary) -> ImageTexture:
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in mini(16, rows.size()):
		var row: String = rows[y]
		for x in mini(16, row.length()):
			var ch := row[x]
			if pal.has(ch):
				img.set_pixel(x, y, pal[ch])
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

static func jelly_texture(frame_idx: int) -> ImageTexture:
	match frame_idx:
		1:
			return _render("jelly_1", JELLY_FRAME_1, JELLY_PAL)
		2:
			return _render("jelly_zap", JELLY_ZAP, JELLY_PAL)
		_:
			return _render("jelly_0", JELLY_FRAME_0, JELLY_PAL)

static func lure_texture() -> ImageTexture:
	return _render("lure_bulb", LURE_BULB, LURE_PAL)

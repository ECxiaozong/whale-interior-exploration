extends RefCounted
## 可扩展奇异橘子（16x16 锐利像素艺术 + 专属强光晕色，程序化生成零外部贴图冲突）。

const META := [
	{"id": 1, "slug": "pearl", "name": "潮汐珍珠橘", "act": 1, "glow": Color(0.56, 0.96, 0.94, 0.72),
		"pal": {".": Color(0,0,0,0), "o": Color("#142a36"), "d": Color("#38788a"), "m": Color("#86d6de"), "l": Color("#cff8fa"), "h": Color("#ffffff"), "s": Color("#5be8bc"), "a": Color("#ffcce6")}},
	{"id": 2, "slug": "coral", "name": "珊瑚礁橘", "act": 1, "glow": Color(1.0, 0.48, 0.46, 0.72),
		"pal": {".": Color(0,0,0,0), "o": Color("#38121e"), "d": Color("#a82c48"), "m": Color("#ed5c68"), "l": Color("#ff9c8c"), "h": Color("#ffdbc7"), "s": Color("#ff789a"), "a": Color("#ffe49e")}},
	{"id": 3, "slug": "acid", "name": "胃酸荧光橘", "act": 2, "glow": Color(0.64, 1.0, 0.28, 0.76),
		"pal": {".": Color(0,0,0,0), "o": Color("#132b18"), "d": Color("#347a27"), "m": Color("#78d132"), "l": Color("#c8fa52"), "h": Color("#f2ffb0"), "s": Color("#9cff66"), "a": Color("#3ee396")}},
	{"id": 4, "slug": "salt", "name": "晶盐方橘", "act": 2, "glow": Color(0.52, 0.78, 1.0, 0.74),
		"pal": {".": Color(0,0,0,0), "o": Color("#152340"), "d": Color("#345999"), "m": Color("#6fa2e6"), "l": Color("#c4e4ff"), "h": Color("#ffffff"), "s": Color("#7ef2ff"), "a": Color("#3f72bf")}},
	{"id": 5, "slug": "puffer", "name": "气泡河豚橘", "act": 3, "glow": Color(1.0, 0.80, 0.34, 0.72),
		"pal": {".": Color(0,0,0,0), "o": Color("#381e0e"), "d": Color("#b5641f"), "m": Color("#f2a438"), "l": Color("#ffdc73"), "h": Color("#fff7c7"), "s": Color("#5ad1e3"), "a": Color("#ffea9e")}},
	{"id": 6, "slug": "twin", "name": "肋骨双生橘", "act": 3, "glow": Color(1.0, 0.56, 0.28, 0.72),
		"pal": {".": Color(0,0,0,0), "o": Color("#361314"), "d": Color("#ad3420"), "m": Color("#f26b30"), "l": Color("#ffac52"), "h": Color("#ffe29c"), "s": Color("#54c76c"), "a": Color("#99f089")}},
	{"id": 7, "slug": "candle", "name": "紫烛幽灵橘", "act": 4, "glow": Color(0.76, 0.48, 1.0, 0.78),
		"pal": {".": Color(0,0,0,0), "o": Color("#1d0f36"), "d": Color("#592e99"), "m": Color("#9a5ee6"), "l": Color("#d4a1ff"), "h": Color("#fff4c2"), "s": Color("#ffba66"), "a": Color("#f3d9ff")}},
	{"id": 8, "slug": "anchor", "name": "沉船锚印橘", "act": 4, "glow": Color(1.0, 0.68, 0.30, 0.74),
		"pal": {".": Color(0,0,0,0), "o": Color("#361408"), "d": Color("#a84c18"), "m": Color("#eb8d2f"), "l": Color("#ffd070"), "h": Color("#fff3bd"), "s": Color("#d4e6f2"), "a": Color("#52210d")}},
	{"id": 9, "slug": "crystal", "name": "镜面水晶橘", "act": 5, "glow": Color(0.40, 0.94, 1.0, 0.78),
		"pal": {".": Color(0,0,0,0), "o": Color("#132542"), "d": Color("#2d6f9c"), "m": Color("#58c7db"), "l": Color("#b8f9ff"), "h": Color("#ffffff"), "s": Color("#ff8ce0"), "a": Color("#c99eff")}},
	{"id": 10, "slug": "eye", "name": "巨眼瞳纹橘", "act": 5, "glow": Color(1.0, 0.30, 0.44, 0.78),
		"pal": {".": Color(0,0,0,0), "o": Color("#210610"), "d": Color("#6e1129"), "m": Color("#c42444"), "l": Color("#fa6176"), "h": Color("#fff0c4"), "s": Color("#ffbe4f"), "a": Color("#14040a")}},
	{"id": 11, "slug": "fossil", "name": "鲸骨化石橘", "act": 6, "glow": Color(0.98, 0.91, 0.70, 0.72),
		"pal": {".": Color(0,0,0,0), "o": Color("#2b251e"), "d": Color("#85755c"), "m": Color("#ccc0a1"), "l": Color("#f2ead1"), "h": Color("#fffdf2"), "s": Color("#595043"), "a": Color("#a3947b")}},
	{"id": 12, "slug": "sunrise", "name": "破晓金橘", "act": 6, "glow": Color(1.0, 0.88, 0.36, 0.82),
		"pal": {".": Color(0,0,0,0), "o": Color("#471d0a"), "d": Color("#cc6618"), "m": Color("#fab528"), "l": Color("#ffe66b"), "h": Color("#fffed6"), "s": Color("#ff6e52"), "a": Color("#ffffff")}},
	{"id": 13, "slug": "bean", "name": "跳豆芽橘", "act": 2, "glow": Color("#ffb678bb"),
		"pal": {".": Color.TRANSPARENT, "o": Color("#432329"), "d": Color("#b9583e"), "m": Color("#ed8a52"), "l": Color("#ffc286"), "h": Color("#fff1bf"), "s": Color("#71c78a"), "a": Color("#ffd9a7")}}
]

const PATTERNS := {
	1: [ # 潮汐珍珠橘：柔光圆珠 + 贝浪绿叶（垂直居中）
		"................",
		".......oo.......",
		"......osso......",
		".....osssso.....",
		"....oooosooo....",
		"...olhllmmlmo...",
		"..olhhllllmmmo..",
		"..olhllmmammmo..",
		"..olllmmmammdo..",
		"..ommmmmaammdo..",
		"..ommmmmmmmddo..",
		"..odmmmmmmdddo..",
		"...odmmmmdddo...",
		"...ooddddddoo...",
		"....oooooooo....",
		"................"
	],
	2: [ # 珊瑚礁橘：顶部长出分叉珊瑚枝
		"................",
		"...oo......oo...",
		"..osso....osso..",
		"...osoo..ooso...",
		"....ossoosso....",
		"...ooossssooo...",
		"..olhllmmmllmo..",
		"..olhllmmmmmdo..",
		"..ollammmmmmdo..",
		"..ommmammamddo..",
		"..ommmmmmmmddo..",
		"..odmmmmmmdddo..",
		"...odmmmmdddo...",
		"...ooddddddoo...",
		"....oooooooo....",
		"................"
	],
	3: [ # 胃酸荧光橘：顶部飘起两颗酸液气泡
		"................",
		".....oo.........",
		"....ohso...oo...",
		".....oo...ohso..",
		".....oooo..oo...",
		"...oolllloo.....",
		"..olhhllllmmo...",
		"..olhllmmammo...",
		"..ollmmmmammdo..",
		"..ommmmammmmdo..",
		"..ommmmmmmdddo..",
		"..odmmammmdddo..",
		"...odmmmmdddo...",
		"...ooddddddoo...",
		"....oooooooo....",
		"................"
	],
	4: [ # 晶盐方橘：硬朗斜切盐晶方块 + 深蓝棱面（与 #01 圆珠彻底拉开轮廓与色阶）
		"................",
		"......oooo......",
		".....ohssho.....",
		"..oooooooooooo..",
		"..ohhhlllmmddo..",
		"..ohhllllmmddo..",
		"..ohllssmmaddo..",
		"..ollssmmmaado..",
		"..olllmmmaaado..",
		"..olmmmmmaaado..",
		"..ommmmmaaaddo..",
		"..odmmmaaadddo..",
		"..odddaaaddddo..",
		"..oooooooooooo..",
		"................",
		"................"
	],
	5: [ # 气泡河豚橘：醒目长棘刺海胆轮廓 + 水蓝鳍叶
		".......oo.......",
		".o....osso....o.",
		"..oo.oossoo.oo..",
		"..oaolhllmloao..",
		"...olhhllmmmo...",
		"ooolhllmmmmmmool",
		".oaollmmmmmmmao.",
		"..oommmmmmmmmoo.",
		".oaommmmmmmmdao.",
		"ooommmmmmmmddooo",
		"...odmmmmmddo...",
		"..oaodmmmddoao..",
		"..oo.ooddoo.oo..",
		".o....oooo....o.",
		".......oo.......",
		"................"
	],
	6: [ # 肋骨双生橘：连体双小橘共享绿梗（垂直严格居中）
		"................",
		"................",
		"......oooo......",
		".....osssso.....",
		"....osaooaso....",
		"..ooosooooosoo..",
		".olhlmo..olhlmo.",
		".olhlmmooolhlmo.",
		".ollmmmooollmmo.",
		".ommmmdooommmdo.",
		".ommmmdooommmdo.",
		".odmmddooodmddo.",
		"..odddoo..odddo.",
		"...oooo....oooo.",
		"................",
		"................"
	],
	7: [ # 紫烛幽灵橘：顶端跃动温暖烛火
		"................",
		".......oo.......",
		"......ohho......",
		"......ohso......",
		"......osso......",
		"....ooossooo....",
		"...olhllmmlmo...",
		"..olhhllllmmmo..",
		"..olhllmmammmo..",
		"..olllmmmmmmdo..",
		"..ommmmammmmdo..",
		"..odmmmmmmdddo..",
		"...odmmmmdddo...",
		"...ooddddddoo...",
		"....oooooooo....",
		"................"
	],
	8: [ # 沉船锚印橘：高对比亮铜橙果 + 银铁顶环 + 极简船锚徽记
		"................",
		".....oooooo.....",
		"....oss..sso....",
		".....oooooo.....",
		"...oolhllmloo...",
		"..olhhlllllmmo..",
		"..olhllmmmmmmo..",
		"..olllmammmdmo..",
		"..ommmaaaammdo..",
		"..ommmmammmdmo..",
		"..odmmdaaadddo..",
		"...odmmmmdddo...",
		"...ooddddddoo...",
		"....oooooooo....",
		"................",
		"................"
	],
	9: [ # 镜面水晶橘：锐利菱形棱镜 + 品红折射
		"................",
		".......oo.......",
		"......ohho......",
		".....olhlmo.....",
		"....olhllmmo....",
		"...olhllsmmmo...",
		"..olhhllssmmmo..",
		"..olhllassmmdo..",
		"..ollllaammmdo..",
		"...ommmmaamdo...",
		"....ommmmmddo...",
		".....odmmddo....",
		"......odddo.....",
		".......ooo......",
		"................",
		"................"
	],
	10: [ # 巨眼瞳纹橘：正中睁开金瞳竖眼
		"................",
		".......oo.......",
		"......osso......",
		"....oooooooo....",
		"...olllmmllmo...",
		"..olllmmmmmmmo..",
		"..ollohhhholmo..",
		"..olohhsahholo..",
		"..olohhsahholo..",
		"..olmohhhhomdo..",
		"..ommmmooommdo..",
		"..odmmmmmmdddo..",
		"...odmmmmdddo...",
		"...ooddddddoo...",
		"....oooooooo....",
		"................"
	],
	11: [ # 鲸骨化石橘：象牙肋骨螺旋纹
		"................",
		".......oo.......",
		"......osso......",
		"....oooooooo....",
		"...olhllmmlmo...",
		"..olhlsssmmmmo..",
		"..olhsmmmmmmdo..",
		"..olsmmsssmdmo..",
		"..olsmmsmammdo..",
		"..omsmmmdmmmdo..",
		"..omdsmmmmmddo..",
		"..odmmssssdddo..",
		"...odmmmmdddo...",
		"...ooddddddoo...",
		"....oooooooo....",
		"................"
	],
	12: [ # 破晓金橘：三尖王者小皇冠 + 耀斑光晕
		"................",
		"....o..oo..o....",
		"....ohohhoho....",
		"....ohllllho....",
		"....oooooooo....",
		"...olhllmmlmo...",
		"..olhhllllmmmo..",
		"..olhllmmammmo..",
		"..olllmmmammdo..",
		"..ommmmsmmmdmo..",
		"..ommmmmmmmddo..",
		"..odmmmmmmdddo..",
		"...odmmmmdddo...",
		"...ooddddddoo...",
		"....oooooooo....",
		"................"
	],
	13: [ # 跳豆芽橘：暖杏色，歪向一边的嫩芽，双色亮斑。
		"................",
		".........osoo...",
		".......osssso...",
		"......osssoo....",
		".....ooosoo.....",
		"....olhlllmo....",
		"...olhhllllmo...",
		"..olhllmlmmddo..",
		"..ollmmammdddo..",
		"..olmmmammdddo..",
		"..ommmamdadddo..",
		"...ommddddddo...",
		"....ooddddoo....",
		"......oooo......",
		"................",
		"................"
	]
}

static var _cache := {}

static func variant_id(variant: int) -> int:
	return maxi(1, variant)

static func info(variant: int) -> Dictionary:
	var idx := variant_id(variant)
	if idx <= META.size():
		return META[idx - 1]
	# Art is a presentation choice, not the collectible's identity.
	var template: Dictionary = META[(idx - 1) % META.size()]
	var shift := fposmod(float(idx % 1009) * 0.6180339887, 1.0)
	var pal: Dictionary = {}
	for key in template.pal:
		var c: Color = template.pal[key]
		pal[key] = Color.from_hsv(fposmod(c.h + shift, 1.0), c.s, c.v, c.a)
	var glow: Color = template.glow
	return {"id": idx, "slug": "orange_%d" % idx, "pal": pal,
		"glow": Color.from_hsv(fposmod(glow.h + shift, 1.0), glow.s, glow.v, glow.a)}

static func glow_color(variant: int) -> Color:
	return info(variant).glow

static func texture_for(variant: int) -> ImageTexture:
	var idx := variant_id(variant)
	if _cache.has(idx):
		return _cache[idx]
	var pal: Dictionary = info(idx).pal
	var rows: Array = PATTERNS[(idx - 1) % META.size() + 1]
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in mini(16, rows.size()):
		var row: String = rows[y]
		for x in mini(16, row.length()):
			var ch := row[x]
			if pal.has(ch):
				img.set_pixel(x, y, pal[ch])
	var tex := ImageTexture.create_from_image(img)
	_cache[idx] = tex
	return tex

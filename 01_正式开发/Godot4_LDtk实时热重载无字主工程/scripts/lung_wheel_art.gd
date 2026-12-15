extends RefCounted
## 祭坛主扇和九叶阵共用的像素转轮。四叶每转过直角便重复一帧。
const INK := Color("#0b1124")
const RIM := Color("#527284")
const GOLD := Color("#f2c581")
const BRASS := Color("#b87349")
const SHADE := Color("#623b3a")
const PEARL := Color("#ebfff1")
const JADE := Color("#69dbca")
static var frames := {}

static func wheel(radius: int, angle: float, lit: bool) -> Texture2D:
	var steps := 16 if radius > 12 else 8
	var phase := posmod(roundi(angle * steps / (PI * 0.5)), steps)
	var key := Vector3i(radius, phase, int(lit))
	if not frames.has(key):
		frames[key] = bake(radius, phase * PI * 0.5 / steps, lit)
	return frames[key]

static func bake(r: int, spin: float, lit: bool) -> ImageTexture:
	var img := Image.create(r * 2, r * 2, false, Image.FORMAT_RGBA8)
	var large := r > 12
	var edge := GOLD if lit else RIM
	var glow := JADE if lit else Color("#819eb6")
	for y in range(-r, r):
		for x in range(-r, r):
			var v := Vector2(x + 0.5, y + 0.5)
			var d := v.length() / r
			if d >= 1.0:
				continue
			var a := v.angle()
			var bevel := 0.54 - 0.36 * sin(a + 0.63)
			var ink := INK
			if d > 0.95:
				ink = INK
			elif d > 0.89:
				ink = SHADE.lerp(edge, bevel) if lit else INK.lerp(edge, bevel)
			elif d > 0.75:
				var notch := fposmod(a * 8.0 / TAU + 0.5, 1.0)
				ink = Color("#253649") if not lit else Color("#533a38")
				if large and d < 0.79:
					ink = BRASS
				elif absf(notch - 0.5) < 0.07:
					ink = PEARL if lit and d > 0.82 else edge
				elif large and absf(d - 0.83) < 0.025 and absf(notch - 0.5) > 0.22:
					ink = JADE.darkened(0.24)
			elif d < 0.17:
				ink = PEARL if d < 0.085 and lit else SHADE.lerp(edge, bevel)
			elif d > 0.21 and d < 0.70:
				# 卷曲的骨叶，两侧分别是叶脊高光和背光面。
				var blade := fposmod((a - spin - d * 0.85) / (PI * 0.5), 1.0)
				if blade < 0.48 and d + blade * 0.23 < 0.71:
					ink = glow.darkened(0.22 if blade < 0.30 else 0.52)
					if blade < 0.09 or d + blade * 0.23 > 0.65:
						ink = PEARL if lit else glow
					elif large and absf(blade - 0.30) < 0.03:
						ink = GOLD
				elif lit and d > 0.64:
					ink = Color("#224456")
			img.set_pixel(x + r, y + r, ink)
	return ImageTexture.create_from_image(img)

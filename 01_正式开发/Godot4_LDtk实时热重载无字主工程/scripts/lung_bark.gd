extends RefCounted
## 按场景原生像素生成枝条。一个格子 16 像素，树皮、秤梁与机关共用色阶。
const MAPLE := [Color("23142a"),Color("3e1d31"),Color("632635"),Color("90373a"),
	Color("b84738"),Color("dc7041"),Color("ffb65b"),Color("ffe396")]
const SILVER := [Color("1c152a"),Color("352037"),Color("523049"),Color("78506a"),
	Color("a97787"),Color("d6a79e"),Color("f1d1a5"),Color("fff1c2")]

# 仅缓存不变的条纹，前后景和碰撞均由房间重新装配。
static var _beam: Texture2D

static func beam() -> Texture2D:
	if _beam == null:
		var img := Image.create(64,8,false,Image.FORMAT_RGBA8)
		for x in 64:
			for y in 8:
				var tone: int = [7,5,4,3,4,3,2,0][y]
				if y in [2,3,4,5] and sin(x*TAU/32 + y*1.1) > 0.55:
					tone -= 1
				if x % 16 == 0 and y > 2:
					tone = 1
				img.set_pixel(x,y,MAPLE[tone])
		_beam = ImageTexture.create_from_image(img)
	return _beam

# 用连续的纹路跨越相邻格，只有暴露的上表面有一像素的亮边。
static func paint(img: Image, origin: Vector2i, warm: bool, top: bool, bottom: bool, left: bool, right: bool) -> void:
	var pal := MAPLE if warm else SILVER
	if not (top or bottom or left or right):
		return
	var phase := origin.y * 0.619
	for u in 16:
		var x := origin.x + u
		var ridge := 1.4*sin(x*0.135 + phase) + 0.7*sin(x*0.29) + 1.2*sin(x*0.039 - phase)
		var section := floori((x + origin.y*5) / 39.0)
		var motif := posmod(section*section*13 + section*31 + origin.y*7, 127)
		var knot := posmod(x+origin.y*5,39) - 8 - motif%22
		for v in 16:
			var y := origin.y + v
			var edge := mini(u if left else 16, 15-u if right else 16)
			var grain := sin(x*0.41 + y*1.7) + sin(x*0.12 - y*0.76)
			var shade := 0
			if top:
				var depth := float(v) + ridge * minf(1.0,v*0.28)
				var seam := absf(knot + sin(depth*0.48+motif)*1.9 + depth * (0.44 if motif%2 else -0.42))
				if v == 0:
					shade = 7 if grain > 0.2 else 6
				elif v == 1:
					shade = 5 if grain > -0.45 else 4
				elif depth < 11:
					shade = clampi(roundi(5.3-depth*0.37 + grain*0.59),1,5)
					if depth > (2 + motif%5) and seam < (1.0 + motif%3 * 0.5):
						shade = 1
					elif absf(seam-2.0) < 0.65 and depth < 6.0 and motif%3:
						shade = 5
				else:
					shade = 1 if depth < 14 and grain > -0.85 else 0
			elif bottom:
				var rise := 15 - v
				if rise < 7 + ridge:
					shade = clampi(roundi(2.8 - rise*0.35 + grain*0.54),0,3)
			if edge < 11 and (not top or v > 4):
				var curve := edge + 1.65*sin(y*0.135+x*0.042) + 0.65*grain
				var side := clampi(roundi(3.7-curve*0.41),0,4)
				var scar := posmod(y+roundi(edge*0.51+4.0*sin(y*0.13+origin.x))+origin.x,23)
				if edge > 0 and scar < 2:
					side = maxi(0,side-2)
				elif scar == 2 and edge < 4:
					side += 1
				shade = maxi(shade,side)
			if shade > 0:
				img.set_pixel(x,y,pal[shade])

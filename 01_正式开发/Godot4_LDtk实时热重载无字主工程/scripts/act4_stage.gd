extends Node2D
## 心室里的三个记忆场景。静态绘制列表仅建一次，依照房间的真实格子描出可走的台口、叶缘、海堤。
var side: int
var grid
var rng := RandomNumberGenerator.new()
var width: int
const SHADOW := Color("#0d0c20")

func bar(x: float,y: float,w: float,h: float,c: Color) -> void:
	if w > 0 and h > 0:
		draw_rect(Rect2(roundf(x),roundf(y),roundf(w),roundf(h)),c)

func stroke(a: Vector2,b: Vector2,c: Color,w := 1) -> void:
	var steps := maxi(1,ceili((b-a).abs()[(b-a).abs().max_axis_index()]))
	for i in steps+1:
		var p := a.lerp(b,float(i)/steps).round()
		bar(p.x,p.y,w,w,c)

func oval(x: float,y: float,w: float,h: int,c: Color) -> void:
	for j in range(-h,h+1):
		var r := roundi(w*sqrt(maxf(0.0,1.0-pow(float(j)/h,2))))
		bar(x-r,y+j,2*r+1,1,c)

func gradient(y: int,end: int,a: Color,b: Color) -> void:
	for j in range(y,end,3):
		bar(0,j,width,3,a.lerp(b,float(j-y)/(end-y)))

func _draw() -> void:
	rng.seed = 12170+side
	width = grid._terrain_w*16
	match side:
		0: _street()
		1: _grove()
		2: _bay()
	_edges()
	if side==1:
		for i in 50:
			var x := rng.randi_range(0,width)
			var y := rng.randi_range(253,288)
			leaf(x,y,rng.randi_range(-43,43),-rng.randi_range(13,36),rng.randi_range(3,12),Color("#492649"),Color("#311f41"))
		for i in 36:
			var x := rng.randi_range(0,width)
			leaf(x,288,rng.randi_range(-36,36),-rng.randi_range(18,44),rng.randi_range(5,14),Color("#271e38"),Color("#170d27"))
	elif side==2:
		for i in 86:
			var x := rng.randi_range(0,1024)
			var y := rng.randi_range(267,292)
			oval(x,y,15,9,Color("#122b40"))
			for j in 3:
				stroke(Vector2(x,y),Vector2(x+4+j*3,y-rng.randi_range(5,19)),Color("#153145"),2)

func _lamp(x: int,y: int,r: int,light: Color) -> void:
	for j in range(12,0,-1):
		oval(x,y,r*j/10.0,maxi(1,r*j/12),Color(light,.025+.005*(12-j)))
	oval(x,y,r*.13,2,Color("#fffada"))

func _street() -> void:
	# 消失点两侧是砖仓和散场的旧影院。所有亮面都在湿路上有倒影。
	gradient(0,143,Color("#050e24"),Color("#5182a3"))
	gradient(143,270,Color("#427499"),Color("#090d23"))
	for i in 24:
		var x := rng.randi_range(95,400)
		var y := rng.randi_range(78,132)
		bar(x,y,22,144-y,Color("#294264"))
		for j in 4:
			bar(x+4*j,y+5,2,4,Color("#bfc59461"))
	for i in 23:
		oval(238,134,159-i*6,85-i*3,Color("#77d9ff0b"))
	for d in [-1,1]:
		var brick := Color("#30182b") if d<0 else Color("#15213a")
		for i in 6:
			var w := (i+1)*16
			var bx: int = 238+d*(51+i*(i+1)*8)
			var left: int = bx if d>0 else bx-w
			var base := 149+3*i*i
			var top := 116-6*i*i
			var c := brick.lerp(Color("#5382a7"),.69-i*.13)
			bar(left,top,w,base-top,c)
			bar(left,top,w,3,SHADOW)
			for j in range(top+4,base,5):
				bar(left,j,w,1,Color("#04082330"))
				for k in range(left+(j%2)*6,left+w,12):
					bar(k,j,1,5,Color("#07092330"))
			for j in range(2,w-6,12):
				bar(left+j,top+8,10,19,SHADOW)
				for row in 3:
					bar(left+j+1,top+9+row*6,8,5,Color("#9d5344") if rng.randf()<.23 else Color("#24304a"))
				bar(left+j+5,top+8,1,18,SHADOW)
			bar(bx,top,2,base-top,Color("#6998b6"))
			bar(left+3,base-i*9-12,w-6,i*9+11,Color("#060f21ab"))
			for j in i*2:
				bar(left+4,base-6-j*4,w-7,1,Color("#6497bd36"))
		if d>0:
			bar(287,113,2,38,Color("#142642"))
			bar(284,116,9,2,Color("#142642"))
			for j in 2:
				stroke(Vector2(288,118+j*3),Vector2(446,j*14-14),Color("#172841"))
		for i in 4:
			var x: int = 238+d*(36+i*i*14)
			var y := 128-i*i*10
			var tip: int = x-d*(6+i*5)
			bar(x,y,1+i,150+i*i*4-y,Color("#09182b"))
			stroke(Vector2(x,y),Vector2(tip,y),Color("#09182b"),2)
			stroke(Vector2(x,y+12),Vector2(tip,y),Color("#09182b"))
			_lamp(tip,y+2,8+i*7,Color("#85daff"))
			for k in 8+i*7:
				var dx := rng.randi_range(-7,7)
				bar(tip+dx,149+rng.randi_range(0,37+i*10),rng.randi_range(2,9),1,Color("#90d7f350"))
	# 左侧灯箱和一排暖灯，给蓝雾留一个对比色。
	bar(0,55,114,39,Color("#130c22"))
	for j in 3:
		bar(0,59+5*j,112,2,Color("#ef4539"))
		bar(0,60+5*j,112,1,Color("#ff9972"))
	for i in 5:
		var a := Vector2.from_angle(i*TAU/5-PI*.5)
		var b := Vector2.from_angle((i+2)*TAU/5-PI*.5)
		stroke(Vector2(60,42)+a*17,Vector2(60,42)+b*17,Color("#ff5952"),2)
	for j in 17:
		bar(2+j*7,87,3,2,Color("#ffe3ac"))
	_lamp(69,83,48,Color("#f34030"))
	for j in 64:
		bar(rng.randi_range(44,120),rng.randi_range(178,221),rng.randi_range(2,15),1,Color("#fa493b55"))
	for j in 320:
		bar(rng.randi_range(90,431),rng.randi_range(144,242),rng.randi_range(2,19),1,Color("#c0e6ff1f"))
	for d in [-1,1]:
		stroke(Vector2(238+8*d,148),Vector2(238+72*d,246),Color("#a7d0dc6c"),2)
	# 井道只保留冷色管线，与街面区分。
	bar(0,228,512,60,Color("#091024"))
	for j in 2:
		bar(62,234+11*j,322,5,Color("#152440"))
		bar(62,234+11*j,322,1,Color("#385474"))

func leaf(x: float,y: float,dx: float,dy: float,w: float,light: Color,shade: Color) -> void:
	var a := Vector2(x,y)
	var v := Vector2(dx,dy)
	var h := v.normalized().orthogonal()
	for i in 25:
		var u := i/24.0
		var p := a+v*u+Vector2.UP*sin(PI*u)*w*.7
		var width_at := w*sin(PI*u)
		stroke(p,p+h*width_at,shade,2)
		stroke(p,p-h*width_at,light,2)
		if i%5==2:
			stroke(p,p-h*width_at*.75+v*.05,shade)
		bar(p.x,p.y,2,1,light.lightened(.12))

# 两处不规则的色面按原生像素采样一次，切回房间时复用纹理。
static var washes := {}
func _wash(sky: bool) -> void:
	if not washes.has(sky):
		var h := 171 if sky else 240
		var img := Image.create(width,h,false,Image.FORMAT_RGB8)
		var cloud := FastNoiseLite.new()
		cloud.seed = 419
		cloud.frequency = .021 if sky else .014
		cloud.fractal_octaves = 5
		var paper := Color("#fff5d9")
		var rose := Color("#c31955")
		var gold := Color("#ffcc32")
		var blue := Color("#5552a0")
		var white := Color("#fffef9")
		var shadow := Color("#76a7e2")
		for y in h:
			var row := Color("#1142b0").lerp(Color("#52b9f6"),smoothstep(-16,147,y))
			row = row.lerp(Color("#d6faff"),smoothstep(109,174,y))
			for x in width:
				var v := cloud.get_noise_2d(x,y)
				var color := row
				if sky:
					# 高耸积云、海平线碎云和横向高空薄云各自占一层。
					var dx := fposmod(x+95,427)-213
					var top := 139.0-126*exp(-dx*dx/3160)-43*exp(-pow(dx-65,2)/990)
					var f := (y-top)*.029+v*1.42
					if f>0:
						var lum := clampf(.98-.30*f+v*.73+cloud.get_noise_2d(x-9,y+6)*.34,.0,1)
						color = shadow.lerp(white,snappedf(lum,.1))
					elif cloud.get_noise_2d(x*.34,y*3.6+x*.48)>.48:
						color = row.lerp(white,.36)
					if y>153+v*12:
						color = color.lerp(white,.66)
				else:
					var bleed := cloud.get_noise_2d(x*1.1+246,y-435)
					var pigment := clampf(.34+v*.98+bleed*.2,.0,1)
					var dye := gold.lerp(rose,smoothstep(-.16,.18,bleed))
					dye = dye.lerp(blue,smoothstep(.29,.56,absf(bleed)))
					color = paper.lerp(dye,pigment*.75)
					if pigment>.35 and pigment<.39:
						color = color.lerp(dye,.26)
					color = color.lightened(rng.randf_range(-.033,.04))
				img.set_pixel(x,y,color)
		washes[sky] = ImageTexture.create_from_image(img)
	draw_texture(washes[sky],Vector2.ZERO)

func _grove() -> void:
	_wash(false)
	for j in 27:
		var x := rng.randi_range(30,472)
		var y := rng.randi_range(4,213)
		var ink: Color = [Color("#de2455"),Color("#2c4685"),Color("#ff9e32")][j%3]
		for k in 6:
			oval(x+rng.randi_range(-14,14),y+rng.randi_range(-13,13),rng.randi_range(1,4),rng.randi_range(1,3),Color(ink,.55))
	# 主茎从根部卷过两道侧叶，沿着可走路线托起花冠。
	for i in 188:
		var x := 210+sin(i*.028)*53
		var w := 21-i*.084
		for j in 7:
			var off := (j-3)*w*.30
			bar(x+off,241-i,w*.33+1,1,[Color("#40263d"),Color("#7e2343"),Color("#af3357"),Color("#dc4a56"),Color("#982446"),Color("#6b213d"),Color("#391730")][j])
		if i%31==6:
			var d := 1 if i%62==6 else -1
			leaf(x,241-i,45*d,-15,9,Color("#46945c"),Color("#19604a"))
	for j in 14:
		var x := rng.randi_range(0,500)
		var y := rng.randi_range(222,267)
		leaf(x,y,rng.randi_range(-44,44),-rng.randi_range(17,59),9,Color("#ba3254"),Color("#652446"))

func _bay() -> void:
	_wash(true)
	# 航迹、远岬和海面之间留出整片夏空。
	stroke(Vector2(159,116),Vector2(646,6),Color("#ffffffa6"),2)
	stroke(Vector2(180,116),Vector2(644,7),Color("#ffffff88"))
	gradient(171,229,Color("#1e60bc"),Color("#76e6df"))
	gradient(229,288,Color("#76e6df"),Color("#234781"))
	for x in range(0,width,2):
		var h := maxf(0,21*sin(x*.013+2)+6*sin(x*.06)+3*sin(x*.172)-5)
		if h>0:
			bar(x,172-h,2,h+1,Color("#639cd2"))
			bar(x,174-h*.69,2,h*.69,Color("#427eaf"))
	for j in 410:
		var x := rng.randi_range(0,1024)
		var y := rng.randi_range(174,222)
		bar(x,y,rng.randi_range(1,9),1,Color("#f7ffffb8") if j%3 else Color("#143aa866"))
	# 从民居旁的小路走到空旷的防波堤，电线在半途结束。
	for i in 8:
		var x := i*39-10
		var y := 145+i*5+rng.randi_range(-9,9)
		bar(x,y,48,79,Color("#fff2c8") if i%2 else Color("#d4dce0"))
		bar(x,y,48,5,Color("#8296b1"))
		for j in 12:
			bar(x-5+j,y-j,58-2*j,1,Color("#354573") if j%3 else Color("#5e7393"))
		for j in 3:
			bar(x+5+12*j,y+10,10,15,Color("#346493"))
			bar(x+6+12*j,y+11,8,6,Color("#7eb4dc"))
			bar(x+9+12*j,y+10,1,15,Color("#eef5e4"))
	var poles := [33,206,350,449,511]
	for i in poles.size():
		var x: int = poles[i]
		var y := 28+i*32
		bar(x,y,5-i,224-y,Color("#37416b"))
		bar(x,y,1,224-y,Color("#c1c6de"))
		for j in 2:
			bar(x-14+i*2,y+6+j*10,32-4*i,2,Color("#404768"))
			for d in [-1,1]:
				bar(x+d*(10-i)+1,y+3+j*10,2,3,Color("#313857"))
		if i==4:
			continue
		var w: int = poles[i+1]-x
		for j in w:
			var t := j/float(w)
			var h := y+32*t+sin(t*PI)*w*.10
			for k in [0,9,13]:
				bar(x+j,h+4+k,1,1,Color("#384268"))
	for x in range(5,1024,5):
		if x>342 and x<947:
			continue
		var y := 218+rng.randi_range(-6,8)-9*sin(x*.064)-maxf(0,(x-950)*.9)
		if x>950:
			bar(x,y+10,5,232-y,Color("#245463"))
		oval(x,y+16,16,19,Color("#245463"))
		oval(x,y+3,11,10,Color("#348052"))
		for j in 7:
			var u := x+rng.randi_range(-7,9)
			var v := y+rng.randi_range(-9,6)
			oval(u,v,4,3,Color("#86ba47") if j%2 else Color("#5ba448"))
			bar(u,v-2,3,2,Color("#c0d357"))
	for x in range(329,990,32):
		var y := 188 if x>=461 and x<654 else 219
		bar(x,y-15,3,20,Color("#576b86"))
		bar(x,y-15,1,20,Color("#ffeac2"))
		bar(x,y-13,32,3,Color("#fef4d0"))
		bar(x,y-10,32,1,Color("#475e83"))


func terrain(x: int,y: int) -> int:
	if x<0 or x>=grid._terrain_w or y<0 or y>=18:
		return 1
	return grid._terrain_raw[y*grid._terrain_w+x]

func _edges() -> void:
	var rim: Color = [Color("#99d1ed"),Color("#ffcc6c"),Color("#fce4a1")][side]
	var stone: Color = [Color("#151832"),Color("#301939"),Color("#364776")][side]
	for x in grid._terrain_w:
		var roof := true
		for y in 18:
			var u: int = x*16
			var v := y*16
			var kind := terrain(x,y)
			if kind==0:
				roof = false
				continue
			if kind==5:
				_plank(u,v,rim,stone)
				continue
			if roof:
				if terrain(x,y+1)!=1 or y==17:
					_canopy(u,v+16)
				continue
			bar(u,v,16,16,stone)
			if side==0:
				bar(u,v,16,16,Color("#0d1626"))
				if x%3==0:
					bar(u,v,7,16,Color("#070d1f"))
					bar(u+1,v,1,16,Color("#283550"))
			elif side==1:
				for j in 4:
					bar(u+j*4,v,2,16,Color("#271933") if j%3 else Color("#522341"))
			else:
				var block := Color("#405889") if (x+y)%2 else Color("#4d6694")
				for j in 2:
					bar(u,v+8*j,16,7,block)
					bar(u+j*8,v+8*j,1,7,stone)
			if terrain(x,y-1)==0:
				bar(u,v,16,8,stone.darkened(.43))
				bar(u,v,16,2,rim)
				bar(u,v+4,15,1,rim.darkened(.46))
				bar(u+1,v+7,2,2,rim.darkened(.36))
				if side>0:
					for i in 6:
						bar(u+rng.randi_range(0,15),v-rng.randi_range(1,4),2,3,Color("#71a267"))
			if terrain(x-1,y)==0:
				bar(u,v,1,16,rim.darkened(.55))
			if terrain(x+1,y)==0:
				bar(u+15,v,1,16,rim.darkened(.55))

func _plank(u: int,v: int,rim: Color,stone: Color) -> void:
	if side==1:
		bar(u,v,16,6,Color("#302234"))
		bar(u,v,16,2,rim)
		for i in 4:
			bar(u+4*i,v+2,2,3,Color("#b24d48"))
	else:
		bar(u,v,16,5,stone)
		bar(u,v,15,2,rim)
		bar(u+2,v+1,1,1,SHADOW)
		bar(u+3,v+5,3,6,stone)
		if side==2 and v>150:
			bar(u+4,v+4,4,24,Color("#15314b"))
			stroke(Vector2(u+4,v+19),Vector2(u+16,v+5),Color("#19334b"),2)

func _canopy(x: int,bottom: int) -> void:
	if side==0:
		if x<80 or x>=464 or bottom>=135:
			bar(x,0,16,bottom,Color("#080d1b9a"))
			bar(x,bottom-3,16,3,Color("#354568"))
		return
	if side==2:
		if x>=96 and x<960:
			# 高空碰撞线由微亮的水汽勾出，保留云层的纵深。
			bar(x,bottom-1,16,1,Color("#ffffff1b"))
			return
		var extent := minf(bottom-8,139-minf(x,width-x-16)*1.38)
		for i in range(-8,int(extent)+5,8):
			var px := x+rng.randi_range(2,14)
			oval(px,i,15,13,Color("#144763"))
			for j in 6:
				var dx := rng.randi_range(-12,12)
				var tone := Color("#438648") if j%2==0 else Color("#236959")
				oval(px+dx,i+rng.randi_range(-7,7),5,4,tone)
				bar(px+dx,i+4,4,2,Color("#93b754"))
		return
	if x>101 and x<396 and bottom<96:
		return
	# 纸边浸色，避免色斑和可以触发的花朵混淆。
	for j in 7:
		var u := x+rng.randi_range(-6,22)
		var y := rng.randi_range(0,bottom)
		var tone: Color = [Color("#b32055"),Color("#df3053"),Color("#493266"),Color("#e88046")][j%4]
		oval(u,y,rng.randi_range(4,16),rng.randi_range(4,18),Color(tone,.19))
		oval(u-4,y+7,2,2,Color(tone,.35))

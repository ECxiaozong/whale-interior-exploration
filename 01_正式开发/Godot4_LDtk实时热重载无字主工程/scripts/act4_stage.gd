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
		0: _opera()
		1: _grove()
		2: _bay()
	_edges()
	if side==1:
		for i in 50:
			var x := rng.randi_range(0,width)
			var y := rng.randi_range(253,288)
			leaf(x,y,rng.randi_range(-43,43),-rng.randi_range(13,36),rng.randi_range(3,12),Color("#17463f"),Color("#09262c"))
		for i in 36:
			var x := rng.randi_range(0,width)
			leaf(x,288,rng.randi_range(-36,36),-rng.randi_range(18,44),rng.randi_range(5,14),Color("#103333"),Color("#071d26"))
	elif side==0:
		for i in 46:
			var x := rng.randi_range(0,511)
			var h := rng.randi_range(4,20)
			oval(x,288-h,9,6,SHADOW)
			bar(x-9,288-h,19,h,SHADOW)
	elif side==2:
		for i in 86:
			var x := rng.randi_range(0,1024)
			var y := rng.randi_range(267,292)
			oval(x,y,15,9,Color("#122b40"))
			for j in 3:
				stroke(Vector2(x,y),Vector2(x+4+j*3,y-rng.randi_range(5,19)),Color("#153145"),2)

func _opera() -> void:
	gradient(0,160,Color("#151635"),Color("#b45779"))
	gradient(160,288,Color("#b45779"),SHADOW)
	for i in 108:
		var x := rng.randi_range(50,453)
		var y := rng.randi_range(24,146)
		bar(x,y,2 if i%4==0 else 1,1,Color("#ffdbbd"))
	# 月光穿过残缺的钟盘，外圈十二枚黄铜刻度。
	for j in range(52,23,-4):
		oval(220,82,j,j,Color("#ffab7520"))
	oval(220,82,25,25,Color("#ffbf88"))
	oval(220,81,23,23,Color("#fff0c2"))
	for i in 60:
		var d := Vector2.from_angle(i*TAU/60)
		var p := Vector2(220,82)
		stroke(p+d*31,p+d*(36 if i%5==0 else 32),Color("#f9b179"),2 if i%5==0 else 1)
	for layer in 2:
		var color := Color("#6f365c") if layer==0 else Color("#3b254b")
		for i in 27:
			var x := rng.randi_range(54,433)
			var y := rng.randi_range(101,148)+layer*29
			var w := rng.randi_range(5,15)
			bar(x-w,y,w*2,246-y,color)
			for k in 18:
				var r := (1.0-k/18.0)*w
				bar(x-r,y-k,2*r+1,1,color)
			bar(x,y-24,1,7,color)
			for k in 3:
				bar(x-1,y+5+k*9,2,5,Color("#cb7065") if rng.randf()<0.3 else Color("#532a4a"))
	for i in 19:
		var x := 48+i*24
		var y := 177-i*2
		oval(x,y,12,9,Color("#221738"))
		bar(x-12,y,24,88,Color("#221738"))
		oval(x,y+9,8,11,Color("#54294c"))
		bar(x-8,y+9,17,67,Color("#54294c"))
		bar(x-10,y,3,61,Color("#34203f"))
	# 两幅垂幕向中间挑起，露出下方的舞池。
	for d in [-1,1]:
		for k in 213:
			var x: int = 255+d*(k+41)
			var depth := 10+pow(k/213.0,2.4)*160+9*sin(k*.046)
			var fold := 0.5+0.5*cos(k*.27+sin(k*.12))
			bar(x,0,1,depth,Color("#2b0e29").lerp(Color("#972243"),fold))
			bar(x,depth,1,3,Color("#e78659"))
			bar(x,depth-6,1,1,Color("#c05046"))
		for i in 4:
			var x: int = 238+d*(131+i*20)
			var y := 72+i*21
			bar(x-7,0,14,y,Color("#21132d"))
			bar(x-5,0,3,y,Color("#5d2043"))
			bar(x-8,y,16,3,Color("#b65a51"))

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

func _grove() -> void:
	gradient(0,155,Color("#144344"),Color("#469180"))
	gradient(155,288,Color("#469180"),Color("#102639"))
	# 斜穿过中庭的晨光，后层枝杈在雾中隐去。
	for j in 15:
		var x := rng.randi_range(124,426)
		var w := rng.randi_range(4,32)
		for y in range(0,240,2):
			bar(x-.49*y,y,w,2,Color("#e1fca709"))
	for j in 20:
		var h := rng.randi_range(110,242)
		var x := rng.randi_range(0,512)
		var c := Color("#327469") if j%3 else Color("#286662")
		for k in range(0,h,3):
			var pos := x+8*sin(k*.045+j)
			bar(pos,270-k,3,3,c)
			if k%48==0:
				leaf(pos,270-k,25 if k%96==0 else -29,-12,6,c.darkened(.08),c)
	# 主茎从根部卷过两道侧叶，沿着可走路线托起花冠。
	for i in 188:
		var x := 210+sin(i*.028)*53
		var w := 21-i*.084
		for j in 7:
			var off := (j-3)*w*.30
			bar(x+off,241-i,w*.33+1,1,[Color("#113839"),Color("#1e5443"),Color("#356951"),Color("#417a52"),Color("#225748"),Color("#143d39"),Color("#102f32")][j])
		if i%31==6:
			var d := 1 if i%62==6 else -1
			leaf(x,241-i,45*d,-15,9,Color("#46945c"),Color("#19604a"))
	for j in 28:
		var x := rng.randi_range(0,500)
		var y := rng.randi_range(189,267)
		leaf(x,y,rng.randi_range(-44,44),-rng.randi_range(17,59),9,Color("#186355"),Color("#13443e"))
	for i in 12:
		var x := rng.randi_range(0,504)
		var depth := rng.randi_range(36,104)
		for y in depth:
			var u := x+4*sin(y*.092+i)
			bar(u,y,2,1,Color("#193e3b"))
			if y%13==0:
				leaf(u,y,10 if y%26==0 else -10,6,3,Color("#29735b"),Color("#174b45"))

func cloud(x: int,y: int,w: int) -> void:
	var c := Color("#9ccfdf")
	for j in 8:
		var a := x+rng.randi_range(-w,w)
		var h := rng.randi_range(5,26)
		oval(a,y-h,roundi(h*1.53),h,c)
		oval(a-3,y-h-4,roundi(h*1.39),h,Color("#fff6dc"))
	bar(x-w-23,y-8,2*w+46,8,c)
	bar(x-w-30,y,2*w+60,3,Color("#bde9eb"))

func _bay() -> void:
	gradient(0,150,Color("#256caa"),Color("#c9eee1"))
	for i in 7:
		cloud(80+i*156,111-i%3*9,42)
	for j in 2:
		for x in range(0,width,2):
			var h := 19.0+12*sin(x*.019+j*4)+6*sin(x*.054)+2*sin(x*.143)
			if j==1:
				h = maxf(h-14,0)
			bar(x,145-h,2,h+1,Color("#669ab0") if j==0 else Color("#386e86"))
	gradient(145,230,Color("#1965a0"),Color("#3ccdb7"))
	gradient(230,288,Color("#3ccdb7"),Color("#122e44"))
	for i in 552:
		var x := rng.randi_range(0,1022)
		var y := rng.randi_range(145,227)
		bar(x,y,rng.randi_range(2,13),1,Color("#81d7dd") if i%3 else Color("#35799f"))
	for i in [178,499,820]:
		bar(i,147,1,16,SHADOW)
		for j in 12:
			bar(i-j*.68,149+j,1+j*.68,1,Color("#fff4c9"))
		bar(i-10,163,18,2,Color("#244364"))
		bar(i-8,165,14,1,Color("#264865"))
	# 东岬的灯塔、红瓦值班室和低矮的礁石。
	for j in 42:
		bar(890-j*1.6,117+j,6+3*j,1,Color("#2a5062"))
	for j in 43:
		var size := 5+j*.06
		bar(890-size,78+j,2*size,1,Color("#bb4948") if j/9%2 else Color("#fff0ce"))
		bar(890+size-3,78+j,3,1,Color("#405b74"))
		if j%12<4:
			bar(889,78+j,2,1,Color("#243955"))
	bar(883,72,14,6,SHADOW)
	bar(885,73,9,4,Color("#ffde80"))
	bar(882,70,16,3,Color("#ac4844"))
	bar(889,61,1,9,SHADOW)
	for j in 6:
		bar(890-j,65+j,2*j,1,Color("#a64843"))
	bar(899,109,15,15,Color("#f4deb1"))
	bar(897,106,19,5,Color("#ae5242"))
	for x in [52,263,438,692,958]:
		bar(x,114,3,113,Color("#28405a"))
		bar(x-7,120,18,2,Color("#314459"))
		for d in [-4,5]:
			bar(x+d,117,2,4,Color("#314459"))
	var poles := [52,263,438,692,958]
	for i in 4:
		for x in range(poles[i],poles[i+1]):
			var sag := sin(PI*(x-poles[i])/(poles[i+1]-poles[i]))
			bar(x,117+16*sag,1,1,Color("#294963"))
			bar(x,123+21*sag,1,1,Color("#355573"))

func terrain(x: int,y: int) -> int:
	if x<0 or x>=grid._terrain_w or y<0 or y>=18:
		return 1
	return grid._terrain_raw[y*grid._terrain_w+x]

func _edges() -> void:
	var rim: Color = [Color("#d98368"),Color("#a3cf76"),Color("#fce4a1")][side]
	var stone: Color = [Color("#281630"),Color("#103335"),Color("#1b364c")][side]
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
					_canopy(u,v+16,stone)
				continue
			bar(u,v,16,16,stone)
			if side==0:
				bar(u,v,16,16,Color("#211328"))
				if x%3==0:
					bar(u,v,7,16,Color("#160e20"))
					bar(u+1,v,1,16,Color("#593042"))
			elif side==1:
				for j in 4:
					bar(u+j*4,v,2,16,Color("#112e31") if j%3 else Color("#1b443d"))
			else:
				var block := Color("#223e55") if (x+y)%2 else Color("#25445b")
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
		bar(u,v,16,6,Color("#276548"))
		bar(u,v,16,2,rim)
		for i in 4:
			bar(u+4*i,v+2,2,3,Color("#5d914b"))
	else:
		bar(u,v,16,5,stone)
		bar(u,v,15,2,rim)
		bar(u+2,v+1,1,1,SHADOW)
		bar(u+3,v+5,3,6,stone)
		if side==2 and v>150:
			bar(u+4,v+4,4,24,Color("#15314b"))
			stroke(Vector2(u+4,v+19),Vector2(u+16,v+5),Color("#19334b"),2)

func _canopy(x: int,bottom: int,stone: Color) -> void:
	if side==0:
		# 幕布保留中间镂空的黄铜钟盘。
		if x>=176 and x<288:
			return
		for k in 16:
			var u := x+k
			var h := bottom+int(3*sin(u*.16))
			var fold := .5+.5*cos(u*.29+.55*sin(u*.1))
			bar(u,0,1,h,Color("#220e27").lerp(Color("#751b3c"),fold))
			bar(u,h-5,1,1,Color("#c17351"))
			bar(u,h-1,1,2,Color("#ec9165"))
			if k==6:
				bar(u,h,1,6,Color("#eb9b65"))
				bar(u-1,h+5,3,3,Color("#ffd394"))
		return
	var grove := side==1
	var depth := 0.96 if grove else 0.81
	# 近处树荫以连片叶簇结束，用稀疏透光孔透出后景。
	bar(x,0,16,bottom-10,Color(stone,depth))
	for k in range(0,bottom-6,11):
		var px := x+rng.randi_range(-4,16)
		var c := Color("#0b272d") if grove else Color("#143751")
		oval(px,k,14,10,Color(c,.88))
		if rng.randf()<.44:
			leaf(px,k,16,-5,5,c.lightened(.04),c.darkened(.1))
	for j in 4:
		var light := Color("#277151") if grove else Color("#286568")
		var u := x+4*j
		var h := bottom-6+rng.randi_range(-4,3)
		oval(u,h-1,8,8,stone)
		leaf(u-4,h,10+rng.randi_range(-1,6),rng.randi_range(4,10),4,light,light.darkened(.32))
		if j==2 and rng.randf()<.55:
			var n := rng.randi_range(5,20)
			bar(u,h+4,1,n,light)
			for k in range(4,n,5):
				bar(u-2,h+k,4,2,light)
		if rng.randf()<.4:
			bar(u,h,2,1,Color("#7fb56c"))

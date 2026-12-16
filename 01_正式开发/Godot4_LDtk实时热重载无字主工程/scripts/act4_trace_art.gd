extends Node2D
## 根据地形锚点绘制乐手和动作提示。静态场景由 act4_stage 绘制。
const WindowArt := preload("res://scripts/act4_record_window.gd")
const Album := preload("res://scripts/act4_tide_record.gd")
const Recital := preload("res://scripts/act4_recital.gd")
const CREAM := Color("#fff5cb")
const INK := Color("#17132b")
const LEAF := Color("#7decaa")
const SUN := Color("#ffcd4e")
const RED := Color("#ff5477")
@onready var s = get_parent()

func bar(x: float,y: float,w: float,h: float,col: Color) -> void:
	draw_rect(Rect2(roundf(x),roundf(y),roundf(w),roundf(h)),col)

func dot(x: float,y: float,r: int,col: Color) -> void:
	for j in range(-r,r+1):
		var span := floori(sqrt(r*r-j*j))
		bar(x-span,y+j,span*2+1,1,col)

func badge(x: float,y: float) -> void:
	var c: Color = Recital.COLORS[s.side]
	dot(x,y,12,INK)
	dot(x,y,11,c)
	dot(x,y,10,INK)
	for j in 11:
		for i in 13:
			var v := int(Album.LABELS[s.side][j][i])
			if v:
				bar(x+i-6,y+j-5,1,1,[INK,CREAM,c,SUN][v])

func _draw() -> void:
	var t: float = s.beat
	if s.hint:
		badge(-8 if s.side==0 else 8,-5+sin(t*PI))
		return
	match s.side:
		0: night(t)
		1: glasshouse(t)
		2: shore(t)
	var foot: Vector2 = s.room.player.position
	if s.won:
		var center := foot-Vector2(0,36)
		badge(center.x,center.y+sin(t*PI)*2)
		for i in 14:
			var p := center+Vector2.from_angle(i*2.4+t*.58)*(16+fposmod(4*t+i*7,11))
			bar(p.x,p.y,2,2,CREAM)
	if s.error > 0:
		for i in 11:
			bar(foot.x-5+i,foot.y-32+i,2,2,RED)
			bar(foot.x+5-i,foot.y-32+i,2,2,RED)

func star(x: float,y: float,r: int,col: Color) -> void:
	bar(x-r,y,2*r+1,1,col)
	bar(x,y-r,1,2*r+1,col)
	bar(x-1,y-1,3,3,col)

func dancer(x: float,y: float,t: float,lit: bool,dir: int) -> void:
	# 肩、膝和两片胸鳍在同一帧停住。第四拍全队收脚。
	var phase := fposmod(t,4.0)
	var step := 0.0 if phase>=3 else sin(t*PI)
	var lock := 1.0 if phase>=3 else pow(1-fposmod(t,1),3)
	var lunge := dir*(step*5+lock*3)
	var h := y-34+lock*3-absf(step)*2
	var coat := Color("#ec383d") if lit else Color("#35476b")
	var rim := Color("#ff9f68") if lit else Color("#93e7ee")
	for d in [-1,1]:
		var heel: float = x+d*(5+step*4)
		var fy := y-maxf(0,d*step)*5
		bar(heel-3,fy-12,6,12,INK)
		bar(heel-2,fy-4,4,3,CREAM)
		bar(heel-4,fy-2,9,2,INK)
		bar(heel-4,fy,9,1,rim)
		var elbow: float = x+lunge+d*12
		var ey: float = h+16-d*step*5-lock*5
		bar(elbow-3,ey,6,6,INK)
		bar(elbow-2,ey+1,4,4,coat)
		for j in 9:
			var k := j/8.0
			bar(x+lunge+d*(4+j)-2,lerpf(h+16,ey,k),5,4,coat)
			bar(elbow+d*j-1,ey-j*lock+j*step*d,4,3,rim if j>5 else coat)
		bar(elbow+d*8-1,ey-8*lock+8*step*d,2,6,Color("#97bea6"))
	for j in 11:
		var mid := x+lunge*(1-j*.085)
		bar(mid-8,h+13+j,16,1,INK)
		bar(mid-6,h+13+j,13,1,coat)
		bar(mid-4,h+13+j,3,1,rim)
		bar(mid+1,h+13+j,2,1,INK)
	var colors := [Color.TRANSPARENT,Color("#80ab98"),Color("#395864"),INK,CREAM]
	for row in 9:
		for k in 11:
			var v := int(WindowArt.FISH[row][k])
			if v:
				bar(x+lunge+(k-5)*2*dir,h-1+row*2,2,2,colors[v])
	bar(x+lunge+dir*3,h+5,3,2,Color("#ffef9c"))
	bar(x+lunge-6,h+1,11,1,rim)

func night(t: float) -> void:
	# 逆光中的伴舞从两侧汇入街道，低音进场后跟随玩家一起打停拍。
	var phase := fposmod(t,4.0)
	for i in 8:
		var d := 1 if i%2 else -1
		var k := floori(i*.5)
		var x := 228.0+d*(12+k*25+46*(1-smoothstep(.3,4,t)))
		var y := 145+k*5
		var bend := d*(3 if phase>=3 else roundi(3*sin(t*PI)))
		var c := Color("#162138").lerp(Color("#5496b9"),.53-.12*k)
		dot(x+bend,y-20,4,c)
		bar(x+bend-7,y-21,4,3,c)
		bar(x+bend-4,y-16,9,10,c)
		for j in [-1,1]:
			bar(x+j*3-1,y-8,3,8,c)
			bar(x+j*4-1,y,4,1,c)
			for u in 6:
				bar(x+bend+j*(3+u),y-15+u*(.9 if phase<3 else -.65),2,2,c)
			bar(x+bend+9*j,y-15+(5 if phase<3 else -4),1,4,c)
		if s.progress>k:
			bar(x+bend-3,y-13,7,2,RED)
	if s.won:
		var u := smoothstep(0,2,t-s.finale_at)
		for j in 18:
			var x := 125+j*13
			var y := 45-24*sin(j*PI/18)+13*sin(j*3.8)
			if u*19>j:
				star(x,y,roundi(2+sin(t*PI+j)),SUN if j%2 else CREAM)
	for i in 3:
		var pos: Vector2 = s.SPOTS[i]*16
		var x := pos.x
		var y := pos.y
		var live: bool = i==s.progress
		var up: bool = i<s.progress
		var col := RED if s.freeze else Color("#ffe19c")
		if live:
			var width := 21.0*(1.0-smoothstep(1.0,3.0,phase))
			for j in 42:
				var half := 4+j*.54
				bar(x-half,y-84+2*j,half*2,2,Color(col,0.18))
			bar(x-22,y-3,44,3,col)
			for d in [-1,1]:
				bar(x+d*width-2,y-7,5,2,CREAM)
			for j in 4:
				dot(x-12+8*j,y-28,3,INK)
				dot(x-12+8*j,y-28,2,(RED if j==3 else CREAM) if j<=floori(t)%4 else INK)
		var dir := -1 if i==0 else 1
		var dx := x-28*dir
		dancer(dx,y-3,t,live or up,dir)
		if up:
			bar(x-7,y-2,14,2,LEAF)

func blossom(x: float,y: float,r: float,phase: float,c: Color) -> void:
	dot(x,y,ceili(r*1.23)+1,INK)
	for j in 12:
		var d := Vector2.from_angle(j*TAU/12+phase)
		for k in 9:
			var p := d*r*(.34+k*.1)
			dot(x+p.x,y+p.y,roundi(sin(k*.39)*r*.21),c.darkened(.04*(8-k)))
	dot(x,y,roundi(.53*r),Color("#683240"))
	for j in 11:
		var p := Vector2.from_angle(j*2.4)*sqrt(float(j))*r*.135
		bar(x+p.x,y+p.y,2,2,SUN)

func hanabi(origin: Vector2,t: float,color: Color) -> void:
	# 花粉升空，散开后只剩一小阵金雨。
	if t<0 or t>2.6:
		return
	var lift := 35.0 if origin.y>88 else 18.0
	var c := origin-Vector2(0,lift*minf(t*2,1.0))
	if t<.5:
		bar(c.x,c.y,2,6,SUN)
		return
	var a := (t-.5)/2.1
	for j in 21:
		var d := Vector2.from_angle(j*TAU/21)
		for k in 3:
			var b := maxf(a-k*.04,0)
			var p := c+d*(22+9*(j%2))*(1-pow(1-b,4))+Vector2(4*b,27*b*b)
			bar(p.x,p.y,2,2,Color(CREAM if k==0 else color,(1-b)*(1-.28*k)))

func glasshouse(t: float) -> void:
	for i in 3:
		var foot: Vector2 = s.BEDS[i]*16
		var x := foot.x
		var h := 42 if s.planted[i] else 34
		var y := foot.y-h
		var c: Color = [Color("#ff5567"),SUN,Color("#73f5ed")][i]
		var sway := roundf(3*sin(t*PI*.5+i))
		for j in h:
			bar(x-2+sway*j/h,foot.y-j,4,1,Color("#287453"))
			bar(x-2+sway*j/h,foot.y-j,1,1,LEAF)
		for d in [-1,1]:
			for k in 13:
				var size := 3*sin(k*PI/13)
				bar(x+d*k,y+19+d*4-k*.4-size,2,2*size+1,Color("#89bc54"))
		blossom(x+sway,y,(13 if s.planted[i] else 8)+s.blink[i]*10,t*.14,c)
		bar(x-20,foot.y-2,40,2,c)
		if s.won:
			hanabi(Vector2(x,y),fposmod(t-s.finale_at,8)-[1.0,0.0,2.0][i],c)
		if s.awake and not s.won:
			for j in range(-4,5):
				bar(x+j-1,foot.y-21+absi(j),3,4,INK)
			for j in range(-4,5):
				bar(x+j,foot.y-20+absi(j),1,2,CREAM)
		if s.cue == i:
			var a := x+22+sin(t*PI)*4
			var b := y-11+sin(t*TAU)*3
			for d in [-1,1]:
				dot(a+5*d,b-5+sin(t*TAU*4)*2,5,INK)
				dot(a+5*d,b-5+sin(t*TAU*4)*2,4,CREAM)
			bar(a-5,b-2,12,8,INK)
			for j in 3:
				bar(a+j*4-4,b-1,2,6,SUN)
			bar(a-7,b,2,2,INK)
	for j in 48:
		var x := 82+fposmod(t*5+31*j,334)
		var y := 225-fposmod(t*6+19*j,188)
		bar(x,y,2,2,Color(CREAM,.5+.38*sin(j+t)))
	if not s.won:
		var count: int = s.CALLS[s.progress].size()
		for i in count:
			var x := 262+(2*i-count+1)*8
			dot(x,64,5,INK)
			dot(x,64,3,LEAF if i<s.combo else (CREAM if s.awake else SUN))

func gull(x: float,y: float,t: float) -> void:
	for j in range(-9,10):
		bar(x+j,y-absf(j)*sin(t*2.42)*0.54,1,2,INK)

func puppet(t: float) -> void:
	# 无线布偶在海堤后方模仿走路。末段静拍时坐下，避免泄露答案。
	var foot: Vector2 = s.room.player.position
	var quiet: bool = s.progress==2 and s.takeoff>=0
	var x := clampf(foot.x-27,48,934)
	var y := 222.0-32*smoothstep(495,538,x)*(1.0-smoothstep(650,678,x))
	var stride := 0.0 if quiet else sin(t*PI*2)
	y -= absf(stride)*3
	bar(x-8,y+1,16,2,Color("#21698c"))
	for d in [-1,1]:
		bar(x+stride*d*4-2,y-3,4,4,INK)
		bar(x+6*d-1,y-10+stride*d*3,3,5,INK)
	bar(x-5,y-11,11,8,INK)
	bar(x-4,y-10,9,5,Color("#e1894c"))
	dot(x,y-17,7,INK)
	dot(x,y-17,6,Color("#fff0ba"))
	for d in [-1,1]:
		bar(x+d*3,y-18,2,1 if quiet else 3,INK)
	bar(x-6,y-12,13,3,RED)
	for j in 11:
		bar(x-j-4,y-12+sin(t*3+j*.32)*2,1,3,RED)

func shore(t: float) -> void:
	puppet(t)
	for j in 82:
		var x := fposmod(37*j+t*(2+j%4),1000)
		var y := 175+j*17%44
		bar(x,y,3+j%6,1,Color("#b3fded"))
	for i in 3:
		gull(627+i*42+sin(t*.39+i)*19,86+i*19%35,t+i)
	for i in 4:
		var mark: Vector2 = s.PIERS[i]*16
		var active: bool = s.progress+int(s.takeoff>=0)==i
		var col := CREAM if active else Color("#a2bcb8")
		bar(mark.x-22,mark.y-3,44,3,INK)
		bar(mark.x-22,mark.y-3,44,2,col)
		if i>0:
			var pole := mark.x+19
			bar(pole,mark.y-44,2,44,INK)
			for j in 14:
				bar(pole+2+j,mark.y-43+sin(t*2.3+j*.2)*2+j*.3,1,10-j*.6,RED if active else Color("#447396"))
	if s.won:
		return
	var wait: int = s.FLIGHTS[s.progress]
	var air: bool = s.takeoff>=0
	var u: float = clampf((t-s.takeoff)/wait,0,1) if air else 0.0
	var start: Vector2 = s.PIERS[s.progress]*16
	var end: Vector2 = s.PIERS[s.progress+1]*16
	var p := start.lerp(end,u)
	p.y -= 36+72*sin(u*PI)+2*sin(t*PI)
	if not air or s.progress==0 or (s.progress==1 and u<0.5) or u<0.23:
		for i in 16:
			var width := mini(i,15-i)
			bar(p.x+i-8-width*.5-2,p.y+6-i,width+5,3,INK)
		for i in 16:
			var width := mini(i,15-i)
			bar(p.x+i-8-width*.5,p.y+7-i,width+1,1,CREAM)
			if i in [4,7,10]:
				bar(p.x+i-7,p.y+7-i,3,1,Color("#83c0da"))
		bar(p.x-8,p.y+8,2,2,INK)
	if not air:
		var foot: Vector2 = s.room.player.position
		if absf(foot.x-start.x)>55:
			var d := signf(start.x-foot.x)
			for j in range(-4,5):
				bar(foot.x+d*(21-absf(j)+sin(t*PI)*2),foot.y-21+j,2,1,INK)
		for j in range(-5,6):
			bar(start.x+j-1,start.y-23+absi(j),3,4,CREAM)
		for j in range(-5,6):
			bar(start.x+j,start.y-22+absi(j),1,2,INK)
	for j in wait:
		var x := start.x+(2*j-wait+1)*6
		dot(x,start.y-60,5,CREAM)
		dot(x,start.y-60,4,INK)
		dot(x,start.y-60,2,SUN if not air or (s.progress==0 and j<u*wait) else CREAM)

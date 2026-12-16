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

func fish(x: float, y: float, lean: float, face: int, sleeping: bool) -> void:
	var colors := [Color.TRANSPARENT,LEAF,Color("#39957c"),INK,CREAM]
	var sway := 0.0 if sleeping else lean
	for foot in [-1,1]:
		var py := y+20-maxf(0,foot*sway*5)
		bar(x+foot*6-1,y+12,3,py-y-10,INK)
		bar(x+foot*6-3,py,8,2,CREAM)
	for row in 8:
		for k in 11:
			var v := int(WindowArt.FISH[row][k])
			if v:
				bar(x+(k-5)*3*face+(row-5)*sway,y+row*2,3,2,colors[v])
	bar(x-4-4*sway,y-3,13,4,INK)
	bar(x-8-4*sway,y,20,2,INK)
	bar(x-4-4*sway,y-1,12,1,RED)
	if sleeping:
		bar(x+5*face-1,y+6,5,1,RED)

func star(x: float,y: float,r: int,c: Color) -> void:
	bar(x-r,y,2*r+1,1,c)
	bar(x,y-r,1,2*r+1,c)
	bar(x-1,y-1,3,3,c)

func night(t: float) -> void:
	# 铰链声只在四小节的开头。门扇第一次打开就不再关上。
	var cover := roundi(24*(1.0-smoothstep(0,1.6,t)))
	if cover>0:
		for d in [-1,1]:
			for j in cover:
				var h := roundi(sqrt(625.0-pow(24-j,2)))
				var x: int = 220+d*(24-j)
				bar(x,81-h,1,h*2+1,Color("#461934") if j%6 else INK)
				bar(x,81-h,1,1,SUN)
			dot(220+d*(27-cover),81,2,SUN)
	if s.won:
		# Starlight。仍用同一条低音循环，钟面露出星空。
		var u := smoothstep(0,2,t-s.finale_at)
		dot(220,81,roundi(23*u),Color("#372652"))
		star(220,81,roundi(12*u),CREAM)
		for j in 20:
			var x := 108+j*15
			var y := 89-45*sin(j*PI/20)+14*sin(j*3.8)
			if u*21>j:
				star(x,y,roundi(2+sin(t*PI+j)),SUN if j%2 else CREAM)

	for i in 3:
		var pos: Vector2 = s.SPOTS[i]*16
		var x := pos.x
		var y := pos.y
		var live: bool = i==s.progress
		var up: bool = i<s.progress
		var col := RED if s.freeze else Color("#ffe19c")
		if live:
			var width := 21.0*(1.0-smoothstep(1.0,3.0,fposmod(t,4)))
			for j in 42:
				var half := 4+j*.54
				bar(x-half,y-84+2*j,half*2,2,Color(col,0.18))
			bar(x-22,y-3,44,3,col)
			for d in [-1,1]:
				bar(x+d*width-2,y-7,5,2,CREAM)
			for j in 4:
				dot(x-12+8*j,y-28,2,(RED if j==3 else CREAM) if j<=floori(t)%4 else INK)
		var lean := sin(t*PI-i*.5)
		var slide := 0.0
		if s.won:
			lean = sin(t*PI)
			slide = 12*cos(t*PI*.5)
		elif live and s.error>0:
			slide = 14*sin(PI*s.error/0.42)
			bar(x+slide*1.65,y-39,9,3,CREAM)
		var fy := y-45-14*smoothstep(0,2,t-i*.5)
		if up:
			fy -= 7+absf(lean)*4
		fish(x+slide,fy,lean,1 if s.won or s.room.player.position.x>x else -1,s.freeze and not up)
		var grave := x-33 if i!=0 else x+19
		dot(grave,y-21,7,INK)
		bar(grave-7,y-21,15,21,INK)
		bar(grave-5,y-21,11,1,Color("#794560"))
		bar(grave-4,y-18,9,1,Color("#794560"))
		if up:
			bar(x-7,y-2,14,2,LEAF)
	for j in 26:
		bar(fposmod(j*31+t*3,368)+70,156-fposmod(29*j+t*4,105),1,2,Color("#ffbe8788"))

func blossom(x: float,y: float,r: float,phase: float,c: Color) -> void:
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
		var c: Color = [Color("#fb9470"),SUN,Color("#fff2a9")][i]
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
				bar(x+j,foot.y-20+absi(j),1,2,CREAM)
		if s.cue == i:
			var a := x+22+sin(t*PI)*4
			var b := y-11+sin(t*TAU)*3
			for d in [-1,1]:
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
		var y := 148+j*17%70
		bar(x,y,3+j%6,1,Color("#b3fded"))
	for i in 8:
		gull(125*i+55+sin(t*.45+i)*29,92+i*19%35,t+i)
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
			bar(p.x+i-8-width*.5-1,p.y+7-i,width+3,1,INK)
			bar(p.x+i-8-width*.5,p.y+7-i,width+1,1,CREAM)
		bar(p.x-8,p.y+8,2,2,INK)
	if not air:
		var foot: Vector2 = s.room.player.position
		if absf(foot.x-start.x)>55:
			var d := signf(start.x-foot.x)
			for j in range(-4,5):
				bar(foot.x+d*(21-absf(j)+sin(t*PI)*2),foot.y-21+j,2,1,INK)
		for j in range(-5,6):
			bar(start.x+j,start.y-22+absi(j),1,2,INK)
	for j in wait:
		var x := start.x+(2*j-wait+1)*6
		dot(x,start.y-60,4,INK)
		dot(x,start.y-60,2,SUN if not air or (s.progress==0 and j<u*wait) else CREAM)

extends Node2D
## 画在中景与实体之间，借实墙分割三联窗。玩家和平台始终在最前。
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
	if s.won:
		badge(256,(188 if s.side==0 else 138)+sin(t*PI)*2)
		for i in 24:
			var p := Vector2.from_angle(i*2.4+t*0.32)*(20+fposmod(5*t+i*8,33))
			bar(256+p.x,(188 if s.side==0 else 138)+p.y,2,2,CREAM)
	if s.error > 0:
		for i in 11:
			bar(251+i,174+i,2,2,RED)
			bar(251+i,184-i,2,2,RED)

func sky(top: Color,bottom: Color) -> void:
	for j in 32:
		bar(0,j*6+32,512,6,top.lerp(bottom,j/31.0))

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

func night(t: float) -> void:
	sky(Color("#181131"),Color("#a33768") if not s.freeze else Color("#ec4347"))
	dot(256,103,19,Color("#ef8a82"))
	dot(256,103,17,CREAM)
	for i in 44:
		bar((i*137)%460+22,38+i*19%94,1,2,CREAM)
	for i in 24:
		var h := 16+i*31%47
		bar(21*i,212-h,22,h,Color("#452244"))
		bar(21*i+7,204-h,3,9,Color("#452244"))
		for j in i%4:
			bar(i*21+3+j*5,217-h,2,4,Color("#f77872"))
	bar(0,209,512,15,INK)
	for i in 3:
		var x: int = s.SPOTS[i]
		var live: bool = i==s.progress
		var up: bool = i<s.progress
		var col := RED if s.freeze else LEAF
		if live:
			var width := 23.0*(1.0-smoothstep(1.0,3.0,fposmod(t,4)))
			for j in 26:
				var half := 4+j
				bar(x-half,119+j*4,half*2,4,Color(col,0.26))
			bar(x-24,220,48,3,col)
			for d in [-1,1]:
				bar(x+d*width-2,213,5,2,CREAM)
				bar(x+d*width,211,2,3,CREAM)
			for j in 4:
				bar(x-18+10*j,188,7,4,(RED if j==3 else CREAM) if j<=floori(t)%4 else INK)
		var lean := sin(t*PI-i*0.42)
		var y := 184.0-26*smoothstep(0.0,2.0,t-i*0.55)
		if up:
			y = 120+3*lean
		# 谢幕时三条鱼一起后滑。失误时鞋底先飞出去，鱼才追上来。
		var slide := 0.0
		if s.won:
			lean = sin(t*PI)
			slide = 18-9*fposmod(t,4.0)
		elif live and s.error>0:
			slide = 16*sin(PI*s.error/0.42)
			bar(x+slide*1.65,y+17,9,3,CREAM)
		fish(x+slide,y,lean,1 if s.won or s.room.player.position.x>x else -1,s.freeze and not up)
		for pos in [-34,34]:
			dot(x+pos,199,8,INK)
			bar(x+pos-8,199,17,24,INK)
			bar(x+pos-6,201,13,1,Color("#704069"))
			bar(x+pos-4,205,9,1,Color("#704069"))
		if up:
			bar(x-7,214,14,3,LEAF)

func flower(x: float, y: float, r: int, phase: float, col: Color) -> void:
	for j in 10:
		var p := Vector2.from_angle(j*TAU/10+phase)*r
		dot(x+p.x,y+p.y,maxi(2,r/3),col)
	dot(x,y,roundi(r*0.72),Color("#662f36"))
	for j in 5:
		var p := Vector2.from_angle(j*TAU/5)*r*0.38
		bar(x+p.x,y+p.y,2,2,Color("#ed8644"))

func glasshouse(t: float) -> void:
	sky(Color("#57254d"),Color("#ffad66"))
	dot(256,106,23,Color("#ed8963"))
	dot(256,106,20,Color("#ffde8c"))
	for j in 23:
		bar(j*23,40,2,185,Color("33264046"))
	for j in 62:
		var x := j*8+5
		var y: float = 205-j*13%25-s.progress*(j*19%26)
		bar(x,y,2,224-y,Color("#275453"))
		flower(x,y,4,t*0.16+j,Color("#e77850") if j%2 else Color("#ffbb57"))
	bar(0,160,512,52,Color("#38143a77"))
	bar(0,210,512,14,Color("#163a47"))
	for i in 3:
		var x: int = s.BEDS[i]
		var sway := roundf(4*sin(t*PI*0.5+i))
		var y := 178 if s.planted[i] else 196
		var c: Color = [Color("#ff9496"),SUN,Color("#bcfaff")][i]
		for j in 224-y:
			bar(x-2+sway*j/(224.0-y),223-j,4,1,Color("#277359"))
		for d in [-1,1]:
			bar(x+d*6-5,y+12+d*4,11,4,LEAF)
			bar(x+d*11-2,y+9+d*4,5,4,LEAF)
		flower(x+sway,y,9+int(s.blink[i]*12),t*0.13,c)
		bar(x-24,221,48,3,c)
		if s.awake and not s.won:
			for j in range(-5,6):
				bar(x+j,204+absi(j),1,2,CREAM)
		if s.cue == i:
			var h := 113+sin(t*TAU)*4
			for j in 4:
				bar(x-1,h+11+j*6,3,3,CREAM)
			dot(x,h,13,Color("#512842"))
			for d in [-1,1]:
				dot(x+6*d,h-4+sin(t*TAU*4)*2,4,CREAM)
			bar(x-5,h,11,6,INK)
			for j in 3:
				bar(x+j*4-4,h,2,5,SUN)
	for j in 28:
		bar(fposmod(t*4+17*j,452)+30,188-fposmod(t*6+31*j,126),2,2,CREAM)
	if not s.won:
		var count: int = s.CALLS[s.progress].size()
		for i in count:
			var x := 256+(2*i-count+1)*10
			dot(x,134,6,INK)
			dot(x,134,4,LEAF if i<s.combo else (CREAM if s.awake else SUN))

func gull(x: float,y: float,t: float) -> void:
	for j in range(-9,10):
		bar(x+j,y-absf(j)*sin(t*PI)*0.54,1,2,INK)

func shore(t: float) -> void:
	sky(Color("#187ac0"),Color("#d5fcff"))
	for i in 9:
		var x := fposmod(57*i-2*t,560)-42
		var y := 68+i*19%62
		bar(x,y,63,4,CREAM)
		bar(x+14,y-3,35,4,CREAM)
		bar(x+19,y-6,13,5,CREAM)
	for i in 15:
		bar(0,144+i*4,512,4,Color("#1062ab").lerp(Color("#3ecacd"),i/14.0))
	for j in 87:
		bar(fposmod(79*j+t*(2+j%4),512),145+j*13%55,2+j%7,1,CREAM if j%4==0 else Color("#6cebf9"))
	for i in 128:
		var y := 196+3*sin(i*0.2+t)+4*sin(i*0.13+t*PI/2)
		bar(4*i,y,4,226-y,Color("#ffc981"))
		bar(4*i,y,4,3,CREAM)
	# 海堤沿透视线滑向右侧远处。
	for j in 39:
		var w := 3+j*4
		var x := 358-j*(5.0+clampf((s.room.player.position.x-256.0)/300.0,-0.6,0.6))
		bar(x,185+j,w,1,Color("#ac6964"))
		if j%6==0:
			bar(x,181+j-j*0.2,1+j*0.08,5+j*0.24,INK)
	for i in 3:
		gull(100+i*118+sin(t*0.4+i)*21,103+i*7,t+i)
	bar(212,219,88,4,INK)
	bar(213,220,86,2,CREAM)
	if s.won:
		return
	var wait: int = s.FLIGHTS[s.progress]
	var air: bool = s.takeoff>=0
	var u: float = clampf((t-s.takeoff)/wait,0,1) if air else 0
	if not air or s.progress==0 or (s.progress==1 and u<0.5) or u<0.23:
		var x := 256+sin(TAU*u)*33
		var y := 185-94*sin(u*PI)+3*sin(t*PI)
		dot(x,y,12,Color("#194b82"))
		for i in 15:
			var width := mini(i,14-i)
			bar(x+i-7-width/2.0,y+6-i,width+2,3,INK)
			bar(x+i-7-width/2.0,y+6-i,width+1,2,CREAM)
		if not air:
			for j in range(-5,6):
				bar(256+j,196+absi(j),1,2,INK)
	for j in wait:
		var x := 256+(2*j-wait+1)*7
		dot(x,164,4,INK)
		dot(x,164,2,SUN if not air or (s.progress==0 and j<u*wait) else CREAM)

extends Node2D
## 唱片下方的骨窗。唱针控制画面，横移和起跳会改变窗内小剧场，不改变地形。
const NIGHT := Color("#16142e")
const MILK := Color("#fff7cd")
const LEAF := Color("#79dc9d")
const FISH := ["00000220000","00002221000","00111111100","03111134110","03121140110","11333333311","10141414100","01011111110","00003113000"]
var side := -1
var beat := 0.0
var follow := 0.0
var splash := 0.0
var travelled := 0.0
var last_x := 0.0

func animate(i: int, clock: float, x: float, jumped: bool, dt: float) -> void:
	if side != i:
		side = i
		travelled = 0.0
		last_x = x
		splash = 0.0
		queue_redraw()
	if side < 0:
		return
	beat = clock
	follow = clampf((x-position.x)/150,-1,1)
	travelled += absf(x-last_x)
	last_x = x
	splash = 1.0 if jumped else maxf(0.0,splash-1.4*dt)
	queue_redraw()

func _bar(x: float,y: float,w: int,h: int,color: Color) -> void:
	draw_rect(Rect2(roundf(x),roundf(y),w,h),color)

func _disc(x: float,y: float,r: int,color: Color) -> void:
	for j in range(-r,r+1):
		var half := floori(sqrt(r*r-j*j))
		_bar(x-half,y+j,2*half+1,1,color)

func _draw() -> void:
	if side < 0:
		return
	var rim: Color = [Color("#ea7783"), Color("#f6c15c"), Color("#a4e5ee")][side]
	_bar(-46,-34,92,68,NIGHT)
	_bar(-45,-33,90,66,rim.darkened(0.4))
	_bar(-44,-32,88,64,NIGHT)
	match side:
		0: _night()
		1: _flowers()
		2: _shore()
	for x in [-45,40]:
		for y in [-33,28]:
			_bar(x,y,6,6,NIGHT)
			_bar(x+2,y+2,2,2,rim)

func _night() -> void:
	for j in 7:
		_bar(-42,-30+j*7,84,7,Color("#24234d").lerp(Color("#b44265"),j/6.0))
	_disc(-20,-14,10,Color("#ffbf87"))
	_disc(-20,-14,8,MILK)
	for i in 14:
		_bar((i*31)%80-40,-29+(i*7)%16,1,1,MILK)
	for i in 7:
		var x := 12*i-39
		var high := 4+(i*9)%11
		_bar(x,6-high,7,high+14,NIGHT)
		_bar(x+1,5-high,5,1,NIGHT)
		_bar(x+2,8-high,3,1,Color("#7d4160"))
	# 三条僵尸鱼从墓碑后错拍冒头，跟随玩家转脸，同步歪头、踏步。
	for i in 3:
		var cycle := beat - i*0.5
		var rise := smoothstep(0.0,2.0,cycle)
		var lean := sin(PI*cycle)
		var x := (i-1)*23+4*lean+follow*4
		var y := 25-19*rise-3*absf(lean)-9*sin(splash*PI)
		var face := 1 if follow >= 0 else -1
		var palette := [Color.TRANSPARENT,LEAF,Color("#499382"),NIGHT,MILK]
		for row in FISH.size():
			for k in 11:
				var v := int(FISH[row][k])
				if v and y+row*2 < 23:
					_bar(x+(k-5)*2*face+lean*(row-4)*0.6,y+row*2,2,2,palette[v])
		for foot in [-1,1]:
			_bar(x+foot*4,y+18-maxf(0,foot*lean*3),4,2,MILK)
	_bar(-42,24,84,7,Color("#311a3a"))
	for j in 12:
		_bar(j*7-41,25,4,1,Color("#844569"))

func _flowers() -> void:
	for j in 10:
		_bar(-42,-30+j*6,84,6,Color("#623b68").lerp(Color("#eb9365"),j/9.0))
	_disc(19,-14,10,Color("#ffd887"))
	for i in 44:
		_bar(-42,(i*13)%60-30,84,1,Color(0.1,0.02,0.2,0.12))
	for i in 11:
		var x := -36+i*7
		var growth := smoothstep(i*0.65,i*0.65+2.0,beat+travelled/38.0)
		var h := roundi((17+(i*13)%26)*growth)
		var lean := sin(beat*PI*0.5+i*0.56)
		var bend := roundi(lean*2+follow*2)
		for j in h:
			_bar(x+bend*float(j)/h,29-j,2,1,Color("#295555"))
		if h < 4:
			continue
		_bar(x-3,30-h*0.5,4,2,LEAF)
		_bar(x+2,33-h*0.5,4,2,Color("#457758"))
		var cx := x+bend
		var cy := 29-h
		var size := 3+int(i%3==1)+int(i==floori(beat)%11)
		for k in 8:
			var p := Vector2.from_angle(k*PI/4.0+lean*0.16)*size
			_bar(cx+p.x-1,cy+p.y-1,3,3,MILK if i%3==0 else Color("#ffd249"))
		_disc(cx,cy,2,Color("#642f32"))
	for i in 18:
		var x := fposmod(i*7+beat*3+travelled*0.09,79)-40
		_bar(x,fposmod(11*i+beat*2,53)-28,2,1,MILK)

func _shore() -> void:
	for i in 14:
		_bar(-42,-30+i*2,84,2,Color("#1685cb").lerp(Color("#e8ffff"),i/13.0))
	for i in 4:
		var x := -37+19*i-floorf(follow*3)
		var y := -17-i%2*6
		_bar(x,y,14,2,MILK)
		_bar(x+3,y-2,7,3,MILK)
		_bar(x+6,y-4,3,2,MILK)
	_bar(-42,-2,84,32,Color("#1269b8"))
	for j in 45:
		var x := fposmod(23*j+beat*(2+j%4),78)-42
		var y := j%15
		_bar(x,y,2+j%4,1,Color("#6cddfc") if j%4 else MILK)
	# 沿海小路透视收窄，泡沫随着玩家落水向上涌。
	for x in range(-42,42):
		var edge := 12+floori(2*sin(x*0.13+beat)+x*0.10-splash*5)
		_bar(x,edge,1,31-edge,Color("#f7d096"))
		_bar(x,edge-1,1,2,MILK)
	for j in 16:
		var w := j*2+4
		var x := floori(16-j*(1.8+follow))-w/2.0
		_bar(maxf(-42,x),15+j,mini(w,roundi(x+w+42)),1,Color("#bb8372"))
		if j%4==0:
			_bar(maxf(-42,x),11+j,1,5,NIGHT)
	for i in 3:
		var x := -17+i*12+follow*13
		for j in range(-4,5):
			_bar(x+j,-10-i*3+absf(j)*sin(beat*PI+i)*0.55,1,1,NIGHT)

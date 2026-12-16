extends Node2D
## Fixed-pixel stone reliefs. The central tablet keeps the original order clue.
const STONE := Color("#392439")
const CUT := Color("#20192b")
const EDGE := Color("#98555a")
const GOLD := Color("#e6aa76")
const IVORY := Color("#ffd597")
const AIR := Color("#a6e5ee")
const FIRE := Color("#ff752e")
var panel: int
var w: int
var h: int

func mount(bounds: Rect2, index: int) -> void:
	position = bounds.position.round()
	w = roundi(bounds.size.x)
	h = roundi(bounds.size.y)
	panel = index
	z_index = -2
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink

func block(x: int,y: int,sx: int,sy: int,c: Color) -> void:
	draw_rect(Rect2(x,y,sx,sy),c)

func stamp(x: int,y: int,rows: Array,colors: Dictionary) -> void:
	for j in rows.size():
		for i in rows[j].length():
			var key: String = rows[j][i]
			if colors.has(key):
				block(x+i,y+j,1,1,colors[key])

# 原祭台、符号和风向都在亮层。背景以低明度石肋和波纹衬托，不另加谜题标记。
func carved_frame() -> void:
	var dusk := Color("#221f36")
	var sand := Color("#935e59")
	var grout := Color("#352940")
	var cx := w/2
	block(0,0,w,h,Color("#120f23"))
	for y in range(1,h-1,4):
		var at := 1
		while at < w-1:
			var span := mini(6 + (at*13+y*7)%9,w-1-at)
			var shade := float((y+at*37)%9)*.035
			block(at,y,span-1,mini(3,h-1-y),EDGE.darkened(.25+shade))
			block(at,y,span-1,1,sand.darkened(shade))
			at += span
	block(3,3,w-6,h-6,Color("#472c40"))
	block(4,4,w-8,h-8,sand)
	block(5,5,w-10,h-10,dusk)
	for i in range(7,w-8,7):
		block(i,5,3,1,EDGE.darkened(.32))
		block(i,h-6,3,1,EDGE.darkened(.32))
	for i in range(6,w-6):
		var d := absf(i-cx)/float(cx)
		var rib := roundi(5*d*d+2*sin(i*.16))
		var y := 10+rib
		block(i,y,1,1,EDGE.darkened(.32))
		block(i,y+2,1,1,grout)
		if i%9==0:
			var span := 4+(i*7)%9
			block(i,y+1,1,span,Color("#513146"))
			block(i,y+span,1,2,sand)
		var wave := h-9-roundi(1.5*sin(i*.23))
		block(i,wave,1,h-5-wave,Color("#483249"))
		block(i,wave,1,1,sand)
		if i%4:
			block(i,wave+2,1,1,Color("#6f4451"))
	for side in [-1,1]:
		var edge: int = 7 if side>0 else w-8
		for y in range(8,h-12):
			var d := roundi(1.6*sin(y*.23))
			block(edge+side*d,y,1,1,Color("#644052"))
		for i in 42:
			var t := 8.0-i*.17
			var p := Vector2(edge+side*5,h-12)+Vector2(-side*sin(i*.17),cos(i*.17))*t
			block(roundi(p.x),roundi(p.y),2,2,EDGE)
	for i in range(45):
		var px := 11+i*53%(w-22)
		var py := 16+i*29%(h-31)
		block(px,py,1+i%3,1,grout)
	for i in range(-13,14):
		block(cx+i,5,1,10-absi(i)/2,grout)
		block(cx+i,13-absi(i)/2,1,1,sand)
	stamp(cx-8,4,["......eeeee......","....eegggggee....","..eeggww.wwggee..","eggwwww...wwwwgge","..eeggww.wwggee..","....eegggggee....","......eeeee......"],{"e":EDGE,"g":GOLD,"w":IVORY,".":CUT})
	for i in 3:
		block(cx,15+i*2,1,1,GOLD.darkened(.3))

func shrine_arch(x: int, base: int, radius: int) -> void:
	for i in range(-radius,radius+1):
		var arc := roundi(sqrt(maxf(0,radius*radius-i*i)))
		var y := base-arc
		block(x+i,y,1,arc+2,Color("#2e2237"))
		block(x+i,y,1,1,Color("#75505b"))
		if i%4==0:
			block(x+i,y-2,1,2,EDGE.darkened(.27))
	for edge in [x-radius,x+radius]:
		block(edge,base,1,h-10-base,Color("#58364a"))
		block(edge-1,base,3,1,EDGE)

func _draw() -> void:
	carved_frame()
	if panel==0:
		# 眼下的触手在五座龛顶后方。火尖周围留空。
		for side in [-1,1]:
			for finger in 3:
				for y in range(19,56):
					var dx := roundi((y-19)*(.19+.28*finger)+3*sin(y*.24+finger))
					var px: int = w/2+side*(4+dx+finger*4)
					block(px,y,1+(56-y)/17,1,Color("#4c2f44"))
					if y%5==0:
						block(px,y,1,1,Color("#7b4554"))
		for i in 5:
			var x := roundi(w*(0.17+i*.176))
			var y: int = h-10-[24,36,16,36,48][i]
			shrine_arch(x-2,y-17,11)
			altar(x,y)
			if i%2==0:
				devotee(x-15,y-15)
				flame(x,y-12,false)
			mark(x,y+8,[2,1,0,2,1][i])
	elif panel==1:
		for i in 3:
			var x := roundi(w*(.2+i*.3))
			shrine_arch(x,h/2,13)
			for side in [-1,1]:
				block(x+side*10-1,h-13,3,2,EDGE)
			mark(x-1,h/2-1,[1,2,0][i],3)
			if i<2:
				arrow(x+12,h/2)
	else:
		var base := h-19
		var mid := w/2+5
		for x in [17,mid,w-17]:
			shrine_arch(x,base-18,10)
			altar(x,base)
		flame(17,base-12,false)
		flame(mid,base-12,true)
		var fan := mid-21
		var level := base-16
		stamp(fan-6,level-6,["....ggggg....","..gg.....gg..",".gw....www.g.",".gww...ww..g.","g.www..w....g","g...ww......g","g....wgw....g","g......ww...g","g....w..www.g",".g..ww...wwg.",".g.www....wg.","..gg.....gg..","....ggggg...."],{"g":GOLD,"w":AIR,".":CUT})
		for dy in [-3,0,3]:
			block(fan+7,level+dy,14,1,AIR)
		arrow((17+mid)/2-5,base-4)
		arrow((mid+w-17)/2-5,base-4)
		for i in 12:
			block(w-18+roundi(sin(i*.65)*2),base-13-i,2,1,Color("#b3a6ae").darkened(i*.027))

func mark(x: int,y: int,kind: int,s:=1) -> void:
	for i in range(-3*s,3*s+1):
		var j := 3*s-absi(i)
		if kind==0:
			j=roundi(sqrt(maxf(0,9*s*s-i*i)))
			block(x-j,y+i,s,s,GOLD)
			block(x+j,y+i,s,s,GOLD)
			block(x+i,y-j,s,s,GOLD)
			block(x+i,y+j,s,s,GOLD)
		elif kind==1:
			j=roundi((i+3*s)*.5)
			block(x+i,y+3*s,s,s,GOLD)
			block(x-j,y+i,s,s,GOLD)
			block(x+j,y+i,s,s,GOLD)
		else:
			block(x+i,y-j,s,s,GOLD)
			block(x+i,y+j,s,s,GOLD)

func altar(x: int,y: int) -> void:
	block(x-5,y,11,h-9-y,STONE)
	block(x-5,y,1,h-9-y,EDGE)
	block(x-8,y,17,3,EDGE)
	block(x-8,y,17,1,GOLD)
	block(x-6,y+3,13,1,Color("#75404d"))
	for side in [-1,1]:
		block(x+side*5,y+4,1,h-13-y,EDGE)
		block(x+side*4,y+4,1,h-13-y,Color("#623744"))
		block(x+side*5-1,h-12,3,2,EDGE.darkened(.15))

	stamp(x-4,y-12,["....k....","...ddd...","...ddd...","...ddd...","..ggggg..",".gwwwwwg.","ggggggggg","g..ggg..g","g..ggg..g",".ggg.ggg.","..g.g.g..","..g.g.g.."],{"w":IVORY,"g":GOLD,".":CUT,"d":Color("#b57865"),"k":Color("#786573")})

func devotee(x: int,y: int) -> void:
	stamp(x,y,[".....gggg....","....gwwwgg...","...gggggggg..","..gggeeeeg...","..gge...wg..w",".geeeg..g..g.",".geeeegg..gg.","..geegggggg..","..gggeeggg...","..geeggee....",".gggeeee.....",".ggeeeegg....","ggeeeeeggg...","geeeeeggeg...","ggggggggggg.."],{"w":IVORY,"g":GOLD,"e":EDGE})

func flame(x: int,y: int,bent: bool) -> void:
	for i in range(9,2,-2):
		block(x-i/2+int(bent)*3,y-4-i/2,i,i,Color(FIRE,.12))
	for i in 9:
		var d: int = [1,2,3,3,2,2,1,1,0][i]
		var cx := x+(i if bent else int(i>5))
		block(cx-d,y-1-i,2*d+1,1,FIRE)
		if i<6:
			block(cx-1,y-1-i,2,1,Color("#fff29b"))
	for j in [-1,1]:
		block(x+5*j,y-6,1,2,IVORY)
		block(x+4*j,y-9,1,1,FIRE)

func arrow(x: int,y: int) -> void:
	block(x,y,10,1,GOLD)
	for i in 4:
		block(x+9-i,y-i,1,1,GOLD)
		block(x+9-i,y+i,1,1,GOLD)

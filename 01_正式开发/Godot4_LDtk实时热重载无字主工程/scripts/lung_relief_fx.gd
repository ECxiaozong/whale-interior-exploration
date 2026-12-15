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

func _draw() -> void:
	block(0,0,w,h,CUT)
	for y in range(1,h-1,4):
		for x in range(1,w-2,9):
			block(x,y,mini(w-1-x,8),mini(3,h-y-1),EDGE.darkened(.32 if (x+y)%5 else .12))
			block(x,y,mini(w-1-x,7),1,EDGE)
	block(4,4,w-8,h-8,EDGE)
	block(5,5,w-10,h-10,CUT)
	for i in 38:
		block(6+i*37%(w-14),6+i*23%(h-12),2,1,STONE)
	for x in range(6,w-6):
		var y := 7+roundi(2*sin((x-6)*TAU/(w-12)*2))
		block(x,y,1,1,EDGE)
		if x%11==0:
			block(x,y+1,1,2+x%5,EDGE)
		var wave := h-8-roundi(1.5*sin(x*.25))
		block(x,wave,1,h-5-wave,STONE)
		block(x,wave,1,1,EDGE)
	for s in [-1,1]:
		for i in 36:
			var a := i*.17
			var t := (8-i*.18)
			var p := Vector2(12 if s==1 else w-12,h-11)+Vector2(-s*sin(a),cos(a))*t
			block(roundi(p.x),roundi(p.y),2,2,EDGE)
	stamp(w/2-8,3,["......eeeee......","....eegggggee....","..eeggww.wwggee..","eggwwww...wwwwgge","..eeggww.wwggee..","....eegggggee....","......eeeee......"],{"e":EDGE,"g":GOLD,"w":IVORY,".":CUT})
	if panel==0:
		for i in 5:
			var x := roundi(w*(0.16+i*.18))
			var y: int = h-10-[24,36,16,36,48][i]
			altar(x,y)
			if i%2==0:
				devotee(x-15,y-15)
				flame(x,y-12,false)
			mark(x,y+8,[2,1,0,2,1][i])
	elif panel==1:
		for i in 3:
			var x := roundi(w*(.2+i*.3))
			mark(x,h/2,[1,2,0][i],3)
			if i<2:
				arrow(x+15,h/2)
	else:
		var base := h-14
		var mid := w/2+5
		for x in [17,mid,w-17]:
			altar(x,base)
		flame(17,base-12,false)
		flame(mid,base-12,true)
		var fan := mid-21
		var level := base-16
		stamp(fan-5,level-5,[".ggggggggg.","gdddddddddg","gdwwdddwwdg","gdwwwdwwwdg","gddwwdwwddg","gddddgddddg","gddwwdwwddg","gdwwwdwwwdg","gdwwdddwwdg","gdddddddddg",".ggggggggg."],{"g":GOLD,"w":IVORY,"d":STONE})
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
		if kind==1:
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

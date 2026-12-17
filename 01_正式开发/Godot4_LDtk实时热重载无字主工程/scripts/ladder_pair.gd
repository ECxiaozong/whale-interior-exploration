extends Node2D
## 落钟楼的两件旧木器。底边贴地，背靠墙放在玩家身后。
const EDGE := Color("#270f23")
const SHADE := Color("#603141")
const WOOD := Color("#a95a42")
const LIGHT := Color("#e69d60")
const BRASS := Color("#ffda85")
const IRON := Color("#62708a")
const CAP := Color("#b92d49")

func _ready() -> void:
	z_index = -1

func _bar(x: int, y: int, w: int, h: int, tint: Color) -> void:
	draw_rect(Rect2(x-32,y-24,w,h), tint)

func _rail(x: int, y: int, lean: float, front: bool) -> void:
	for row in range(y,48):
		var left := x + roundi(lean * (row-y))
		_bar(left-1,row,5,1,EDGE)
		_bar(left,row,3,1,WOOD if front else SHADE)
		_bar(left,row,1,1,LIGHT if front else WOOD)
		if row > 44:
			_bar(left,row,3,1,IRON if row == 45 else SHADE)

func _draw() -> void:
	# 斜靠墙面的直梯，细绳扎住上端。
	for y in range(8,46,7):
		var x := 5 + roundi((y-3)*0.16)
		_bar(x,y,13,4,EDGE)
		_bar(x,y+1,13,2,WOOD)
		_bar(x,y+1,13,1,LIGHT)
	_rail(4,3,0.16,true)
	_rail(17,3,0.16,true)
	for x in [4,17]:
		_bar(x,3,3,1,BRASS)
		_bar(x,6,5,1,BRASS)
		_bar(x+1,8,4,1,LIGHT)
	# 人字梯，后支脚比踏板暗一档，侧边露出铰链和横撑。
	_rail(42,14,0.24,false)
	_rail(50,14,0.29,false)
	_bar(35,34,23,3,EDGE)
	_bar(35,35,23,1,IRON)
	for y in range(22,46,6):
		var x := 38 - roundi((y-14)*0.25)
		_bar(x,y,14,4,EDGE)
		_bar(x,y+1,14,2,WOOD)
		_bar(x,y+1,14,1,LIGHT)
	_rail(38,14,-0.25,true)
	_rail(49,14,-0.25,true)
	_bar(35,12,20,5,EDGE)
	_bar(36,13,18,3,CAP)
	_bar(36,13,18,1,LIGHT)
	for x in [38,49]:
		_bar(x,17,2,2,BRASS)
	_bar(55,35,2,1,BRASS)

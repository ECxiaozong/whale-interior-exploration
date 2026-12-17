extends "res://scripts/act4_memory.gd"
## 余音井。破冠之后，井口透出一小段海岸。没有拍点判定，退回井底即褪色。
class Bay extends "res://scripts/act4_stage.gd":
	func _draw() -> void:
		rng.seed = 12172
		width = 1024
		_bay()

var open := false
var mouth := Vector2.ZERO
var light := 0.0
var bay := Bay.new()
var breeze := 0.0

func _ready() -> void:
	side = 2
	super()
	z_index = -1
	for door in room.by_kind.get("ExitDoor",[]):
		if door.get_meta("fields").direction=="up":
			mouth = door.position
	bay.material = material
	bay.visible = false
	add_child(bay)
	move_child(bay,0)

func restore(records: Dictionary) -> void:
	super(records)
	open = Recital.unlocked(records,"perm_maestro")

func _physics_process(dt: float) -> void:
	if not open or room.exiting:
		return
	var foot: Vector2 = hero.position
	var inside := absf(foot.x-mouth.x)<56
	if inside and not active:
		listen(true)
	if not active:
		return
	advance(dt)
	var high := smoothstep(0,165,225-foot.y)
	var goal := 0.26+0.74*high if inside else 0.0
	light = move_toward(light,goal,dt*1.3)
	if not inside and (light<=0 or foot.x>mouth.x+74):
		light = 0
		listen(false)
		bay.hide()
		queue_redraw()
		return
	breeze += dt
	bay.show()
	bay.position = Vector2(roundf(-260+7*sin(breeze*.12)),roundf(-42+high*14))
	bay.modulate.a = 0.84*light
	mix([minf(1,light*3),minf(1,light*2),light],dt,2.0)
	if high>0.58 and inside:
		collect(foot-Vector2(0,18))
	queue_redraw()

func _draw() -> void:
	if not active:
		return
	for i in 22:
		var p := Vector2(mouth.x-52+i*5,154+(i*13)%28)
		pixel(p,2+i%4,1,Color(0.8,1,1,light*pow(maxf(0,sin(i*5+breeze*4)),3)))
	var feather := Vector2(mouth.x+13*sin(2*breeze),fposmod(breeze*20,202))
	for i in 12:
		var p := feather+Vector2(i,i*.47+sin(i*.41+breeze)*2)
		var h := roundi(3*sin(i*PI/12))
		pixel(p-Vector2(0,h),1,h+1,Color(1,1,.94,light))
		pixel(p+Vector2(0,1),1,1,Color(.6,.93,1,light))

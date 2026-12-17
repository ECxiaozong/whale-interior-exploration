extends "res://scripts/act4_memory.gd"
## 落钟楼。挂在筋上的鱼骨离开挂钩，半拍后依次学走、学跳。回头就装死。
const Pulse := preload("res://scripts/act4_pulse_fx.gd")
const BONE := Color("#ffe4b4")
const SHADOW := Color("#a96369")
const LIT := Color("#ff6678")
const EYE := Color("#29152f")
const SKULL := ["002222200","023333320","233333332","232112332","231111232","231141232","121111222","112222111","202020200"]
var hooks: Array[Vector2] = []
var floor_y := 0.0
var trail: Array[Vector2] = []
var crew: Array[Vector2] = []
var count := 0
var fall := -1.0
var dir := -1
var clack := AudioStreamPlayer.new()
var tick := -1
var moving := 0.0

func _ready() -> void:
	super()
	for door in room.by_kind.get("ExitDoor",[]):
		if door.get_meta("fields").direction=="right":
			floor_y = door.position.y+door.get_meta("size").y/2.0
			for i in 3:
				hooks.append(Vector2(door.position.x-88-i*76,floor_y-32))
	crew.assign(hooks)
	clack.stream = Pulse.make_hit(0)
	clack.bus = &"Feedback"
	clack.volume_db = -14
	clack.pitch_scale = 0.73
	add_child(clack)

func _physics_process(dt: float) -> void:
	if room.exiting:
		return
	var foot: Vector2 = hero.position
	if foot.y>floor_y+8:
		if active:
			listen(false)
			count = 0
			fall = -1
			trail.clear()
			for i in 3:
				crew[i] = hooks[i]
			queue_redraw()
		return
	var step := ceili(period*0.5/dt)
	trail.push_front(foot)
	if trail.size()>3*step+1:
		trail.pop_back()
	if fall>=0:
		fall += dt
		mix([0,0,0],dt,30.0)
		if fall>=0.95:
			listen(false)
			fall = -1
			count = 0
			trail.clear()
		queue_redraw()
		return
	if count==0:
		dir = hero.facing
		if absf(hero.velocity.x)<10 or (dir<0 and foot.x>hooks[0].x-22) or (dir>0 and foot.x<hooks[2].x+6):
			return
		listen(true)
		moving = 0
		tick = -1
	if hero.facing!=dir:
		fall = 0
		if count==3:
			collect(crew[2])
		clack.pitch_scale = 0.51
		clack.play()
		return
	advance(dt)
	moving += absf(hero.velocity.x)*dt
	count = clampi(1+floori(moving/63),1,3)
	if floori(beat*2)!=tick:
		tick = floori(beat*2)
		if count<3 and (tick%2==0 or tick%8==7):
			clack.pitch_scale = 0.73 if tick%4==0 else 0.9
			clack.play()
	mix([float(count==3),float(count>=2),float(count==3)],dt,7.0)
	for i in count:
		var pos := trail[mini(trail.size()-1,step*(i+1))]
		var target := pos+Vector2(-dir*(i+1)*24,-13-(i%2)*10)
		target.x = clampf(target.x,78,492)
		crew[i] = crew[i].move_toward(target,dt*240.0)
	queue_redraw()

func _draw() -> void:
	for i in 3:
		var awake := i<count
		var p := crew[i]
		if not awake:
			p = hooks[i]
			pixel(p-Vector2(0,16),1,16,SHADOW)
			pixel(p-Vector2(2,2),5,1,BONE)
		var t := maxf(0,fall-(0.22 if i==2 else i*0.05)) if awake else 0.0
		var dancing := awake and t==0
		var flip := dir if awake else -1
		var kick := pow(1.0-fposmod(beat*2-i,2)*0.5,4) if dancing else 0.0
		if t>0:
			p.y = lerpf(p.y,floor_y-4,smoothstep(0,.27,t))
		p.y -= kick*5
		var head := p+Vector2(5*flip,-2)
		if t>0 and i==2:
			head += Vector2(17*flip*minf(1,t*2.7),-12*absf(sin(t*10))*maxf(0,1-t*2))
		var colors := [Color.TRANSPARENT,EYE,SHADOW,BONE,LIT if dancing else SHADOW]
		for y in SKULL.size():
			for x in 9:
				var v := int(SKULL[y][x])
				if v:
					pixel(head+Vector2((x-4)*flip,y-4),1,1,colors[v])
		for j in 5:
			var spine := p+Vector2(-flip*j*3,roundf(sin(j*1.3+beat*PI)*2) if dancing else 0.0)
			if t>0:
				spine.x -= flip*j*t*1.8
			pixel(spine-Vector2(1,0),4,2,SHADOW)
			pixel(spine-Vector2(1,1),4,1,BONE)
			for k in [-1,1]:
				var h := 4-j/2 if t==0 else 1
				pixel(spine+Vector2(0,minf(0,k*h)),1,h,BONE)
				pixel(spine+Vector2(flip,k*h),1,1,LIT if dancing else SHADOW)
		for j in 4:
			var fin := p+Vector2(-flip*(14+j),0)
			pixel(fin-Vector2(0,j+1),1,3+2*j,LIT if dancing else SHADOW)
		if dancing:
			pixel(p+Vector2(-6,6),2,3,BONE)
			pixel(p+Vector2(-7+flip*(2 if kick>.1 else -1),9),5,2,LIT)

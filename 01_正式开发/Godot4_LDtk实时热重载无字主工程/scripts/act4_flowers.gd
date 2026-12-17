extends "res://scripts/act4_memory.gd"
## 双层唱席。只记游戏实际发出的短音 ID；循环声走独立播放器，不重新采入。
const TYPES := {
	"hippo_step_bone":0,"hippo_step_flesh":0,"hippo_land":0,
	"octo_suction_attach":1,"octo_suction_climb":1,"puffer_inflate":1,"puffer_deflate":1,
	"plate_press":2,"switch_latch":2,"gate_open":2,
	"shrimp_shoot_air":3,"shrimp_shoot_hard":3,"shrimp_shoot_water":3,"shrimp_shoot_soft_muffled":3
}
const FALLS := [0,6,11,14, 19,22,26,30, 32,38,43,46, 51,54,58,62]
const TINTS := [Color("#f2ba63"),Color("#81efe2"),Color("#ff8997"),Color("#f2eabc")]
var phrase := {}
var voices: Array[AudioStreamPlayer] = []
var flashes := [0.0,0.0,0.0,0.0]
var roots: Array[Vector2] = []
var cursor := -1
var shots: Array[int] = []
var echoes := 0
@onready var choir = room.get_node("HeartChoir")

static func remember(id: String, player: Node) -> void:
	if not TYPES.has(id):
		return
	var recent: Array = player.get_meta("heart_samples",[])
	recent.erase(id)
	recent.append(id)
	if recent.size()>6:
		recent.pop_front()
	player.set_meta("heart_samples",recent)

func _ready() -> void:
	side = 1
	super()
	audio.effect_played.connect(_sample)
	# 在两席之间沿实际台面生长。凹下一格的走道也能扎根。
	var a: Vector2 = choir.seats.front()
	var b: Vector2 = choir.seats.back()
	var grid = room.grid
	for i in 12:
		var x := roundi(lerpf(a.x-42,b.x+60,i/11.0))
		var row := floori(a.y/16)+2
		while row<9 and grid._terrain_raw[row*grid._terrain_w+x/16]==0:
			row += 1
		roots.append(Vector2(x,row*16))
	for i in 4:
		var voice := AudioStreamPlayer.new()
		voice.bus = &"Feedback"
		add_child(voice)
		voices.append(voice)

func _sample(id: String) -> void:
	if not active or TYPES.get(id)!=3:
		return
	# 以最近的十六分音符落针，下一圈才回放。至多留下四枪。
	var point := roundi(beat*4)
	var slot := point%64
	shots.erase(slot)
	shots.append(slot)
	if shots.size()>4:
		phrase.erase(shots.pop_front())
	phrase[slot] = [id,point+64]
	flashes[3] = 1.0

func _seed() -> void:
	phrase.clear()
	shots.clear()
	echoes = 0
	cursor = -1
	var samples: Array = hero.get_meta("heart_samples",[])
	for i in mini(6,samples.size()):
		phrase[FALLS[i*2+1]] = [samples[samples.size()-1-i],0]

func _play(slot: int) -> void:
	var sample: Array = phrase.get(slot%64,[])
	if sample.is_empty() or slot<sample[1]:
		return
	var id: String = sample[0]
	var kind: int = TYPES[id]
	var v := voices[kind]
	v.stream = audio._stream(id)
	v.volume_db = audio.clips[id].recommended_gain_db - (10 if kind==3 else 5)
	v.play()
	flashes[kind] = 1.0
	echoes += 1
	if beat>=4:
		collect(roots[5]-Vector2(0,15))

func _physics_process(dt: float) -> void:
	if room.exiting:
		return
	var above: bool = hero.octopus_unlocked and hero.position.y<choir.seats[0].y+68 and hero.position.x>roots.front().x-20 and hero.position.x<roots.back().x+30
	if above!=active:
		listen(above)
		choir.solo = above
		if above:
			_seed()
		else:
			for v in voices:
				v.stop()
			queue_redraw()
	if not active:
		return
	advance(dt)
	mix([0.82,1.0,smoothstep(1,4,beat),smoothstep(4,8,beat)],dt)
	for i in 4:
		flashes[i] = maxf(0,flashes[i]-dt*2.8)
	# 把音频输出缓冲提前量计入回放，花瓣跟着回声开合。
	var lead := 0.0 if DisplayServer.get_name()=="headless" else latency/period
	var next := floori((beat+lead)*4)
	if next!=cursor:
		cursor = next
		_play(next)
	choir.reaction = maxf(flashes[0],flashes[3])
	queue_redraw()

func _draw() -> void:
	if not active:
		return
	for i in 12:
		var kind := i%4
		var a: float = flashes[kind]
		var start := roots[i]
		if i in [3,4,7]:
			continue
		var h := 12+(i*11)%16
		var sway := sin(beat*0.7+i)*4
		for y in h:
			var stem := start+Vector2(sway*y*y/(h*h),-y)
			pixel(stem,2,1,Color("#318780"))
			if y==4 or y==9:
				var side_leaf := (1 if (i+y)%2==0 else -1)
				for j in 8:
					var leaf := stem+Vector2(j*side_leaf,-j*.8)
					pixel(leaf,1,1+roundi(sin(PI*j/8)*3),Color("#317369"))
					pixel(leaf,1,1,Color("#6ac997"))
		for j in 10:
			var dx := j-5
			var dy := 1+(j*7+i)%4
			pixel(start+Vector2(dx,-dy),1,dy,Color("#376864"))
		var center := start+Vector2(sway,-h)
		for k in 7:
			var angle := TAU*k/7+i+beat*.07
			var d := Vector2.from_angle(angle)
			for j in 4:
				var p := center+d*j*(1.22+1.03*a)
				pixel(p-Vector2(1,1),3,3,TINTS[kind].darkened(.63-.19*j))
				if j==3:
					pixel(p,1,1,TINTS[kind].lightened(.33))
		pixel(center-Vector2(1,1),3,3,Color("#743756"))
		pixel(center-Vector2(1,1),2,1,Color("#fff5ca"))
		if a>0:
			for k in 4:
				pixel(center+Vector2(sin(i+2*k+a)*8,-(1-a)*(9+k*4)),1,2,Color(TINTS[kind],a))

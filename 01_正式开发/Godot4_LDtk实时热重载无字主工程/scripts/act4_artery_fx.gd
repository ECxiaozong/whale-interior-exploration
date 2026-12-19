extends Node2D
## 脉络只沿实体内沿生长，按房间采样一次。波前到达时间在敲击时计算。
const BEAT := 60.0 / 96.0
const REST := Color("#62203f")
const PULSE := Color("#fa7968")
const PEAK := Color("#ffe4a2")
const MUSIC_REST := Color("#2a4a63")
const MUSIC_PULSE := Color("#63e6d6")
const MUSIC_PEAK := Color("#ffe89e")
const MAX_SEGMENTS := 28
const DIRECTIONS := [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
@onready var room = get_parent()
@onready var music = get_node("/root/AudioManager")
var points := PackedVector2Array()
var normals := PackedVector2Array()
var waves: Array[Dictionary] = []
var beat := 0.0
var heart_core := false

func _ready() -> void:
	heart_core = room.by_kind.has("Act4PumpPad") or bool(room.settings.get("heart_core", false)) \
		or room.by_kind.get("Act4Pulse", []).any(func(p): return p.fields.score == "boss")
	z_index = 1
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	var grid = room.grid
	var blocked: Array[Rect2] = []
	for node in room.entities.values():
		if node is Node2D:
			var size: Vector2 = node.get_meta("size",Vector2(16,16))
			blocked.append(Rect2(node.position-size*0.5,size).grow(10))
	var seams: Array[Vector4] = []
	var edges: Array[Vector4] = []
	for y in grid._terrain_h:
		for x in grid._terrain_w:
			var kind: int = grid._terrain_raw[y*grid._terrain_w+x]
			if kind != 1 and kind != 3:
				continue
			var normal := Vector2i.ZERO
			var seam := false
			for d: Vector2i in DIRECTIONS:
				if grid._is_same_kind_at(x+d.x,y+d.y,0):
					normal = d
				elif grid._is_same_kind_at(x+d.x,y+d.y,4-kind):
					seam = true
			if normal == Vector2i.ZERO:
				continue
			var p: Vector2 = grid.terrain.position + Vector2(x*16+8,y*16+8) + Vector2(normal)*3
			if blocked.any(func(rect: Rect2): return rect.has_point(p)):
				continue
			var pool := seams if seam else edges
			pool.append(Vector4(p.x,p.y,normal.x,normal.y))
	# 优先骨肉接缝。纯骨房沿可见腔壁均匀补足，避开功能材质。
	for pool in [seams,edges]:
		var count := mini(pool.size(),MAX_SEGMENTS-points.size())
		for i in count:
			var segment: Vector4 = pool[floori((i+0.5)*pool.size()/count)]
			points.append(Vector2(segment.x,segment.y))
			normals.append(Vector2(segment.z,segment.w))

func trigger_resonance(origin: Vector2, target: Vector2, tight: bool) -> void:
	var source := to_local(origin)
	var axis := source.direction_to(to_local(target))
	var delays := PackedFloat32Array()
	var last := 0.0
	for p in points:
		var delta := p-source
		var delay := (delta.length()-0.18*delta.dot(axis))/1250.0
		delays.append(delay)
		last = maxf(last,delay)
	if waves.size() >= 4:
		waves.pop_front()
	waves.append({"age":0.0,"delays":delays,"end":last+0.24,"tight":tight})

func _physics_process(dt: float) -> void:
	if room.exiting:
		return
	var now: float = music.beat_clock()
	if now < 0.0 or DisplayServer.get_name() == "headless":
		now = room.elapsed
	var phase := fposmod(now/BEAT,1.0)
	beat = maxf(exp(-10*phase),0.75*exp(-12*fposmod(phase-0.26,1.0)))
	if room.by_kind.has("Act4Pulse") and room.by_kind.Act4Pulse[0].count_in_silence():
		beat = 0.0
		waves.clear()
	for i in range(waves.size()-1,-1,-1):
		waves[i].age += dt
		if waves[i].age >= waves[i].end:
			waves.remove_at(i)
	queue_redraw()

func _draw() -> void:
	var c_rest := REST if heart_core else MUSIC_REST
	var c_pulse := PULSE if heart_core else MUSIC_PULSE
	var c_peak := PEAK if heart_core else MUSIC_PEAK
	var pulse_scale := 0.55 if heart_core else 0.18
	for i in points.size():
		var strength := 0.0
		for wave in waves:
			var t: float = wave.age-wave.delays[i]
			if t >= 0:
				strength = maxf(strength,(1.0 if wave.tight else 0.72)*(1.0-smoothstep(0.0,0.24,t)))
		var base := c_rest.lerp(c_pulse,pulse_scale*beat)
		var tint := base.lerp(c_pulse,minf(1.0,strength*1.6))
		var normal := normals[i]
		var tangent := normal.orthogonal()
		var p := points[i]
		draw_rect(Rect2(p-Vector2(2,2),Vector2(5,5)),Color(tint,0.12+0.22*strength))
		for j in range(-6,7):
			var bend := 1 if absi(j) in [2,3,4] else 0
			var q := p + tangent*j + normal*(bend if j<0 else -bend)
			draw_rect(Rect2(q,Vector2.ONE),Color(tint,0.87 if absi(j)<5 else 0.5))
		for j in 3:
			draw_rect(Rect2(p+normal*(j+1)+tangent*j,Vector2.ONE),tint)
		draw_rect(Rect2(p-Vector2.ONE,Vector2(2,2)),tint.lerp(c_peak,strength))

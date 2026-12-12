extends Node2D
## Animated tiles share a clock. Particles and contact responses are simulated in room space.
var tracks: Array[ShaderMaterial] = []
var cues: Array = []
var particles: Array = []
var ripples: Array = []
var clock := 0.0
var frame := -1
var period := 5.12
var enabled := true
var terrain: Array
var fluid: Array
var width: int
var hero
var cycle: Dictionary = {}
var on_slats := false
var last_floor := true
var last_v := 0.0
var rng := RandomNumberGenerator.new()
var counts := {"drops":0, "chips":0, "acid":0, "landings":0, "pulses":0}
var sounds := {}
var last_bubble := -1.0
var shader := Shader.new()

func prepare(map: Dictionary, player) -> void:
	name = "GastricRhythm"
	z_index = 6
	rng.seed = 885311
	width = int(map.width)
	hero = player
	for layer in map.layers:
		match layer.name:
			"地形墙体": terrain = layer.data
			"流体与风道": fluid = layer.data
			"生理节律":
				for obj in layer.objects:
					var cue := {"type":obj.type, "p":Vector2(obj.x,obj.y)}
					for prop in obj.properties: cue[prop.name] = prop.value
					if obj.type == "Squeeze": cycle = cue
					else: cues.append(cue)
	shader.code = """
shader_type canvas_item;
uniform float frame_px;
uniform float moving_tiles;
uniform float cols;
varying vec4 tint;
void vertex(){ tint=COLOR; }
void fragment() {
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	float id = floor(p.y / 16.) * cols + floor(p.x / 16.);
	vec2 uv = UV;
	if (id < moving_tiles) { uv.x += frame_px * TEXTURE_PIXEL_SIZE.x; }
	COLOR = texture(TEXTURE,uv) * tint;
}"""
	for key in ["drop","gland","timber","bubble","wood"]:
		var stream = AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate = 22050
		stream.data = FileAccess.get_file_as_bytes(get_script().resource_path.get_base_dir().path_join("sounds/"+key+".pcm"))
		var voice := AudioStreamPlayer.new()
		voice.stream = stream
		voice.max_polyphony = 3
		voice.volume_db = -11.0 if key in ["gland","timber"] else -16.0
		add_child(voice)
		sounds[key] = voice

func register_track(layer: TileMapLayer, atlas: Dictionary) -> void:
	if atlas.tiles.is_empty(): return
	var clip: Array = atlas.tiles[0].animation
	period = clip.size()*float(clip[0].duration)*0.001
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("moving_tiles",float(atlas.tiles.size()*clip.size()))
	mat.set_shader_parameter("cols",float(atlas.columns))
	mat.set_shader_parameter("frame_px",0.0)
	layer.material = mat
	tracks.append(mat)

func play(key: String, ratio := 1.0) -> void:
	if DisplayServer.get_name() == "headless": return
	var voice: AudioStreamPlayer = sounds[key]
	voice.pitch_scale = ratio
	voice.play()

func stop() -> void:
	for sound in sounds.values(): sound.stop()
	particles.clear()
	ripples.clear()
	queue_redraw()

func _exit_tree() -> void:
	stop()

func spawn(p: Vector2, v: Vector2, kind: String, life: float, color: Color, gravity: float) -> void:
	if particles.size() >= 92: return
	particles.append({"p":p,"v":v,"kind":kind,"time":0.0,"life":life,"c":color,"g":gravity})

func splash(p: Vector2, acid: bool, chip: bool) -> void:
	var tint := Color("ceee56") if acid else Color("a8cc58")
	if acid:
		counts.acid += 1
		if clock-last_bubble>.24:
			last_bubble = clock
			play("bubble",rng.randf_range(0.88,1.14))
		ripples.append({"p":p,"age":0.0,"end":0.72,"c":tint,"amp":19})
		for j in (2 if chip else 5):
			spawn(p+Vector2(rng.randf_range(-6,6),rng.randf_range(3,10)),Vector2(rng.randf_range(-4,4),-16),"bubble",rng.randf_range(0.34,0.72),tint,0)
	elif not chip:
		play("drop",rng.randf_range(.81,1.18))
	for j in (2 if chip else (8 if acid else 4)):
		spawn(p,Vector2(rng.randf_range(-38,38),rng.randf_range(-38,-12)),"spray",rng.randf_range(.15,.31),tint,245)

func flake(p: Vector2) -> void:
	counts.chips += 1
	for j in 3:
		spawn(p,Vector2(rng.randf_range(-15,15),rng.randf_range(-13,2)),"chip",1.35,Color("e0a263") if j==0 else Color("a16b49"),195)

# Mirror the dry one-way contact requirement for the preview cue only.
# The player remains responsible for input and collision exceptions.
func can_hint_drop() -> bool:
	if not is_instance_valid(hero) or not hero.is_on_floor() or hero.inflated:
		return false
	if hero.get_slide_collision_count()==0: return false
	for i in hero.get_slide_collision_count():
		var body = hero.get_slide_collision(i).get_collider()
		if body==null or not body.is_in_group("one_way"): return false
	return true

func landing() -> void:
	if not is_instance_valid(hero): return
	var ground: bool = hero.is_on_floor()
	if ground and not last_floor and last_v>68.0 and clock>0.22:
		var p: Vector2 = hero.position.round()
		counts.landings += 1
		if cycle.material == "timber" and p.x>cycle.start_x and p.x<cycle.end_x:
			play("wood",rng.randf_range(.78,1.18))
			flake(p+Vector2(0,16))
			for j in 4: spawn(p,Vector2(rng.randf_range(-24,24),-rng.randf_range(12,24)),"dust",.33,Color("d49d59"),100)
		else:
			ripples.append({"p":p,"age":0.0,"end":.39,"c":Color("ffbf82"),"amp":14})
			play("drop",.59)
			for j in 4: spawn(p,Vector2(rng.randf_range(-23,23),-rng.randf_range(12,24)),"dust",.32,Color("ffd48a"),120)
	last_floor = ground
	last_v = hero.velocity.y

func _physics_process(delta: float) -> void:
	var live := bool(get_tree().root.get_meta("alive",true))
	if enabled != live:
		enabled = live
		if not enabled: stop()
	if not enabled: return
	var old := clock
	clock += delta
	var next := int(floor(clock*64.0/period))%64
	if next != frame:
		frame = next
		for mat in tracks: mat.set_shader_parameter("frame_px",float(16*frame))
	if floor((clock-cycle.peak)/period)>floor((old-cycle.peak)/period):
		counts.pulses += 1
		play(cycle.material)
	for cue in cues:
		if cue.type == "Drip":
			var t := fposmod(clock/cue.period+cue.phase,1.0)
			cue.t = t
			if t<delta/cue.period:
				counts.drops += 1
				spawn(cue.p+Vector2(0,6),Vector2(rng.randf_range(-1,1),4),"drop",1.5,Color("e1fb66"),315)
		elif cue.type == "Flake":
			if fposmod(clock-cycle.peak-cue.lag,period)<delta: flake(cue.p)
	on_slats = can_hint_drop()
	landing()
	for k in range(particles.size()-1,-1,-1):
		var a: Dictionary = particles[k]
		a.time += delta
		a.v.y += delta*a.g
		var before: Vector2 = a.p
		a.p += a.v*delta
		if a.time>=a.life:
			particles.remove_at(k)
			continue
		if a.kind not in ["chip","drop"] or a.v.y<0: continue
		var x := floori(a.p.x/16.0)
		var y := floori(a.p.y/16.0)
		var cell := x+y*width
		if cell<0 or cell>=terrain.size(): continue
		var acid := int(fluid[cell])!=0
		if acid or (int(terrain[cell])!=0 and before.y<=y*16):
			particles.remove_at(k)
			if acid or a.kind=="drop": splash(Vector2(a.p.x,16*y),acid,a.kind=="chip")
	for i in range(ripples.size()-1,-1,-1):
		ripples[i].age += delta
		if ripples[i].age>=ripples[i].end: ripples.remove_at(i)
	queue_redraw()

func px(p:Vector2,w:int,h:int,c:Color) -> void:
	draw_rect(Rect2(p.round(),Vector2(w,h)),c)

func _draw() -> void:
	if not enabled:return
	if on_slats and is_instance_valid(hero):
		# Light runs down through the slats. Holding down makes the cue steady.
		var held := Input.is_action_pressed(&"wr_down")
		var t := fposmod(clock, .85) / .85
		var pos: Vector2 = hero.position.round() + Vector2(0, 7 if held else 5+roundi(t*5))
		var glint := Color("fff3b0") if held else Color(1.0, .79, .42, 1.0-t*t)
		for i in 4:
			px(pos+Vector2(i-3,i),1,2,glint)
			px(pos+Vector2(3-i,i),1,2,glint)
	for e in cues:
		if e.type!="Drip":continue
		var t: float = e.get("t",0.0)
		var h := 1+roundi(t*t*6)
		var p: Vector2 = e.p
		px(p+Vector2(-2,-1),5,2,Color("61782c"))
		px(p,1,h,Color("b4d943"))
		if t>.27:
			var b:=p+Vector2(0,h-1)
			px(b-Vector2(1,0),3,2,Color("aacd3d"))
			px(b,1,1,Color("fffba0"))
	for a in particles:
		var p:Vector2=a.p
		var c:Color=a.c
		var r:float=a.time/a.life
		match a.kind:
			"drop":
				px(p-Vector2(0,4),1,5,Color("93b531"));px(p-Vector2(1,1),3,2,c);px(p,1,1,Color("fffcc0"))
			"chip":
				var v=Vector2.from_angle(10*a.time+a.life)*1.6
				px(p,2,2,c);px(p+v,1,1,c.darkened(.45));px(p-v,1,1,c)
			"bubble":
				c.a=0.65*(1-r)
				for d in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]: px(p+d,1,1,c)
			_:
				c.a=1.0-r
				px(p,1,1,c)
	for e in ripples:
		var k:float=e.age/e.end
		var c:Color=e.c
		c.a=1.0-k
		for side in [-1,1]:
			px(e.p+Vector2(side*(e.amp*sqrt(k))-2, -1-roundi(sin(k*PI)*1.6)),5,1,c)
			px(e.p+Vector2(side*(e.amp*.66*sqrt(k))-1,1),3,1,c)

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

var motion_tracks := []
var surface := []
var pressure := 0.0
var surge_phase := 0.0
var stimulus := 0.0
var impacts := []
var threads := []
var hero_px := Vector2.ZERO
var last_thread := -1.0

func prepare(map: Dictionary, player, layers: Array, sound_dir: String) -> void:
	name = "GastricRhythm"
	z_index = 6
	rng.seed = 885311
	width = int(map.width)
	hero = player
	cycle = {"material":"gland", "peak":2.5, "interval":42.0}
	counts.merge({"surges":0, "contacts":0, "threads":0, "flinches":0, "waves":0})
	for data in layers:
		if data.__identifier == "Terrain": terrain = Array(data.intGridCsv)
		if data.__identifier == "Fluids": fluid = Array(data.intGridCsv)
	for i in fluid.size():
		if fluid[i] == 2 and (i < width or fluid[i-width] != 2):
			surface.append(Vector2(i%width, floori(float(i)/width))*16)
	for layer in map.layers:
		if layer.name != "生理节律": continue
		for obj in layer.get("objects",[]):
			var cue := {"type":obj.get("type",obj.get("class","")), "p":Vector2(obj.x,obj.y)}
			for prop in obj.get("properties",[]):
				if prop.name not in ["p","type"]: cue[prop.name] = prop.value
			if cue.type=="Drip":
				cue.period = maxf(.25,float(cue.get("period",3.0)))
				cue.phase = float(cue.get("phase",0.0))
			if cue.type=="Flake": cue.lag = float(cue.get("lag",0.0))
			if cue.type=="Follicle": cue.radius = clampf(float(cue.get("radius",16)),1.0,96.0)
			if cue.type in ["Tendon","Runoff","Mucus"]: cue.span = clampi(int(cue.get("span",16)),1,512)
			if cue.type == "Squeeze":
				cycle.merge(cue, true)
			else:
				cues.append(cue)
	surge_phase = float(hero.get_meta("gastric_time",0.0))
	shader.code = """
shader_type canvas_item;
uniform float frame_px;
uniform float moving_tiles;
uniform float cols;
uniform float surge;
uniform vec4 gland;
uniform float rest_frame;
varying vec2 local_px;
varying vec4 tint;
void vertex(){ tint=COLOR; local_px=(MODEL_MATRIX*vec4(VERTEX,0.0,1.0)).xy; }
void fragment() {
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	float id = floor(p.y / 16.) * cols + floor(p.x / 16.);
	vec2 uv = UV;
	if (id < moving_tiles) {
		float proximity = 1.0 - smoothstep(0.68,1.0, length((local_px-gland.xy)*vec2(1.0,0.68))/max(1.0,gland.z));
		float shift = mod(rest_frame-frame_px+512.0,1024.0)-512.0;
		float at = mod(frame_px+round(shift*gland.w*proximity/16.0)*16.0,1024.0);
		uv.x += round(at/16.0)*16.0*TEXTURE_PIXEL_SIZE.x;
	}
	COLOR = texture(TEXTURE,uv) * tint;
	COLOR.rgb *= vec3(1.0+0.19*surge,1.0-0.12*surge,1.0-0.14*surge);
}"""
	for key in ["drop","gland","timber","bubble","wood","surge"]:
		if not FileAccess.file_exists(sound_dir.path_join(key+".pcm")): continue
		var stream = AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate = 22050
		stream.data = FileAccess.get_file_as_bytes(sound_dir.path_join(key+".pcm"))
		var voice := AudioStreamPlayer.new()
		voice.bus = &"SFX"
		voice.stream = stream
		voice.max_polyphony = 3
		voice.volume_db = -11.0 if key in ["gland","timber"] else -16.0
		add_child(voice)
		sounds[key] = voice

func register_track(layer: TileMapLayer, atlas: Dictionary, spec: Dictionary) -> void:
	if atlas.get("tiles",[]).is_empty(): return
	var clip: Array = atlas.tiles[0].get("animation",[])
	if clip.size()!=64 or clip[0].get("duration",0)<=0: return
	period = clip.size()*float(clip[0].duration)*0.001
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("moving_tiles",float(atlas.tiles.size()*clip.size()))
	mat.set_shader_parameter("cols",float(atlas.columns))
	mat.set_shader_parameter("frame_px",0.0)
	layer.material = mat
	tracks.append(mat)
	var role := ""
	for prop in spec.get("properties",[]):
		if prop.name == "response": role = prop.value
	motion_tracks.append({"role":role,"layer":layer})

func play(key: String, ratio := 1.0) -> void:
	if DisplayServer.get_name() == "headless" or not sounds.has(key): return
	var voice: AudioStreamPlayer = sounds[key]
	voice.pitch_scale = ratio
	voice.play()

func stop() -> void:
	for sound in sounds.values(): sound.stop()
	particles.clear()
	ripples.clear()
	impacts.clear()
	threads.clear()
	for i in tracks.size():
		tracks[i].set_shader_parameter("surge",0.0)
		tracks[i].set_shader_parameter("frame_px",0.0)
		tracks[i].set_shader_parameter("gland",Vector4.ZERO)
		motion_tracks[i].layer.position = Vector2.ZERO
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
func landing() -> void:
	if not is_instance_valid(hero): return
	var ground: bool = hero.is_on_floor()
	if ground and not last_floor and last_v>68.0 and clock>0.22:
		var p: Vector2 = hero.position.round()
		counts.landings += 1
		for edge in surface:
			var dx := clampf(p.x,edge.x,edge.x+16.0)
			if absf(dx-p.x)<24 and absf(p.y-edge.y)<30:
				ripples.append({"p":Vector2(dx,edge.y),"age":0.0,"end":.55,"c":Color("bedc65"),"amp":18})
				counts.waves += 1
				break
		if cycle.material == "timber" and p.x>cycle.get("start_x",0) and p.x<cycle.get("end_x",width*16):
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
			if fposmod(clock-cycle.peak-cue.lag,period)<delta:
				flake(cue.p)
				if cycle.material != "timber": play("timber",.83)
	step_response(delta)
	on_slats = is_instance_valid(hero) and not hero.drop_supports().is_empty()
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
		var acid := int(fluid[cell]) == 2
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
	draw_response()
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

func stimulate() -> void:
	if not enabled: return
	stimulus = 2.4
	play("surge",1.4)

# Shared clock only advances while a marked chamber is being played. A doorway
# never restarts the event. No change to gravity, collisions or the camera.
func step_response(dt: float) -> void:
	if not is_instance_valid(hero): return
	hero_px = hero.body_rect().get_center()
	var interval := maxf(12.0,float(cycle.interval))
	var previous := surge_phase
	surge_phase = fposmod(surge_phase+dt,interval)
	hero.set_meta("gastric_time",surge_phase)
	if previous < interval-4.2 and surge_phase >= interval-4.2:
		counts.surges += 1
		play("surge")
	var t := maxf(0.0,surge_phase-(interval-4.2))
	pressure = smoothstep(0.0,1.35,t)*(1.0-smoothstep(1.75,4.2,t))
	if stimulus>0:
		stimulus = maxf(0.0,stimulus-dt)
		pressure = maxf(pressure,smoothstep(0,1.1,stimulus)*(1.0-smoothstep(1.8,2.4,stimulus)))
	if pressure > .15 and not surface.is_empty() and floori(t*13) != floori((t-dt)*13):
		var point: Vector2 = surface[rng.randi_range(0,surface.size()-1)]
		splash(point+Vector2(rng.randf_range(2,14),0),true,true)
	var gland := Vector4.ZERO
	var rest := 0.0
	for cue in cues:
		match cue.type:
			"Follicle":
				var radius := float(cue.radius)
				var near := 1.0-smoothstep(radius+10,radius+61,hero_px.distance_to(cue.p))
				var power := move_toward(float(cue.get("power",0.0)),near,dt*2.8)
				if power >= .55 and cue.get("power",0.0)<.55: counts.flinches += 1
				cue.power = power
				if power>gland.w:
					gland = Vector4(cue.p.x,cue.p.y,radius*1.6,power)
					rest = float(cue.get("rest",0))*16
			"Mucus":
				if clock-last_thread < .12 or not hero.is_on_floor(): continue
				if absf(hero.position.y-cue.p.y)>2 or hero.position.x<cue.p.x or hero.position.x>cue.p.x+cue.span: continue
				if absf(hero.velocity.x)<16: continue
				threads.append({"p":hero.position.round(),"age":0.0})
				counts.threads += 1
				last_thread = clock
	if hero.is_on_floor() and cycle.material=="gland" and cycle.get("soft_floor",true):
		var p: Vector2 = hero.position.round()
		if (not last_floor or absf(hero.velocity.x)>1.0) and (impacts.is_empty() or impacts.back().p.distance_to(p)>7):
			impacts.append({"p":p,"age":0.0})
			counts.contacts += 1
	for list in [threads,impacts]:
		for i in range(list.size()-1,-1,-1):
			list[i].age += dt
			if list[i].age>.34: list.remove_at(i)
	for i in tracks.size():
		var mat := tracks[i]
		var track: Dictionary = motion_tracks[i]
		mat.set_shader_parameter("surge",pressure)
		if track.role == "glands":
			mat.set_shader_parameter("gland",gland)
			mat.set_shader_parameter("rest_frame",rest)
		elif track.role == "rigging":
			track.layer.position = Vector2(roundf(pressure*(2.0*sin(t*7.2)+sin(t*16))),roundf(pressure))
		elif track.role == "deep":
			# The distant muscle closes first. Platforms and near walls never move.
			mat.set_shader_parameter("frame_px",16.0*roundf(lerpf(frame,30,pressure)))

func draw_response() -> void:
	for cue in cues:
		var p: Vector2 = cue.p
		match cue.type:
			"Tendon":
				var span := int(cue.span)
				for x in span:
					var k := float(x)/span
					var wave := pow(.5+.5*cos(1.227*clock-5*k),4)
					var depth := roundi(sin(k*PI)*(2+wave*3+pressure*5)+1.7*sin(k*8))
					px(p+Vector2(x,depth-1),1,2,Color("62253b"))
					px(p+Vector2(x,depth),1,1,Color("7a3142").lerp(Color("ec7455"),wave*.65))
					if x%17==8:
						px(p+Vector2(x,depth+1),1,roundi(2+wave*6),Color("a96649"))
			"Runoff":
				var stream := fposmod(clock*.33+p.x*.07,1.0)
				for j in range(6):
					px(p+Vector2(0,stream*cue.span-j),1,1,Color(0.67,0.83,0.23,(6-j)*.12))
	for dent in impacts:
		var weight := sin(dent.age/.34*PI)
		for x in range(-6,7):
			var depth := roundi(weight*(1.0-absf(x)/7.0)*2.0)
			px(dent.p+Vector2(x,0),1,depth,Color(.18,.04,.12,weight*.83))
			px(dent.p+Vector2(x,depth),1,1,Color(.96,.46,.26,.75*weight))
	for thread in threads:
		var stretch: Vector2 = (hero.position-thread.p).limit_length(16)
		stretch *= 1.0-smoothstep(.12,.34,thread.age)
		for x in 12:
			var k := x/12.0
			px(thread.p+stretch*k+Vector2(0,-3*sin(PI*k)),1,1,Color(.87,.84,.39,.8-thread.age*2))
	if pressure>0:
		for edge in surface:
			for x in range(0,16,2):
				var height := roundf(pressure*(1.5+1.5*sin((edge.x+x)*.13-clock*8)))
				px(edge+Vector2(x,-height),2,1,Color(.74,.88,.23,pressure*.66))

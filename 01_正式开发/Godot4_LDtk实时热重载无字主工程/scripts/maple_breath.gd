extends Node2D
## 只读玩家、箱子和风场。所有坐标偏移只写到无碰撞的叶簇上。
signal scattered(crate: bool)
var hero
var streams: Array
var clusters := []
var falling := {}
var last_y := {}
var distance := {}
var cooldown := {}
var leaves := []
var time := 0.0
var rng := RandomNumberGenerator.new()

func bind(forest, room, winds: Array) -> void:
	z_index = 1
	rng.seed = 32721
	hero = room.player
	streams = winds
	falling[hero] = 0.0
	for crate in room.by_kind.get("Crate", []):
		falling[crate] = 0.0
	for sprite in forest.get_children():
		if not (sprite.has_meta("twig") or sprite.has_meta("foliage") or sprite.has_meta("litter")): continue
		var dim: Vector2 = sprite.sprite_frames.get_frame_texture(&"default",0).get_size()
		var area := Rect2(sprite.position,dim)
		clusters.append({"art":sprite,"rest":sprite.position,"area":area,"phase":area.get_center().x*0.018+dim.y*0.08,
			"spring":0.0,"bed":sprite.has_meta("litter"),"twig":sprite.has_meta("twig")})

func _physics_process(dt: float) -> void:
	if not is_instance_valid(hero): return
	for body in falling:
		if not is_instance_valid(body) or not body.visible: continue
		var crate: bool = body != hero
		var speed := float(hero._box_fall.get(body,0.0)) if crate else float(hero.velocity.y)
		# 秤面倾斜时会反复离地几像素。只累计连续向下的实际位移。
		var y := float(body.global_position.y)
		var step := y - float(last_y.get(body,y))
		last_y[body] = y
		cooldown[body] = maxf(0.0,float(cooldown.get(body,0.0))-dt)
		if step < -0.1:
			distance[body] = 0.0
		elif step > 0:
			distance[body] = float(distance.get(body,0.0))+step
		var resting: bool = absf(speed)<12.0 and (crate or hero.is_on_floor())
		if resting and falling[body] > 72.0 and distance.get(body,0.0) >= 9.0 and cooldown[body] <= 0:
			cooldown[body] = 0.38
			var feet: Vector2 = body.global_position+Vector2.DOWN*body.get_meta("size").y*0.5 if crate else Vector2(hero.body_rect().get_center().x,hero.body_rect().end.y)
			_shake(to_local(feet),clampf(falling[body]/260.0,0.35,1.0),crate)
		if resting: distance[body] = 0.0
		falling[body] = speed

func _shake(foot: Vector2, force: float, crate: bool) -> void:
	for part in clusters:
		var d := foot.distance_to(part.area.get_center())
		part.spring = maxf(part.spring,force*(1.0-smoothstep(28,110,d)))
	for i in mini(18-leaves.size(),2+roundi(4*force)):
		var v := Vector2(rng.randf_range(-38,38),-rng.randf_range(28,68))*force
		leaves.append({"p":foot+Vector2(rng.randf_range(-6,6),-1),"v":v,"life":rng.randf_range(0.45,0.95),"seed":i})
	scattered.emit(crate)

func _air(point: Vector2, margin: float) -> Vector2:
	var wind := Vector2.ZERO
	for pair in streams:
		if pair[0].collision_layer != 0 and pair[1].grow(margin).has_point(point+position+get_parent().position):
			wind += Vector2(pair[0].get_meta("wind_velocity",Vector2.ZERO))
	return wind.limit_length(10)

func _process(dt: float) -> void:
	if not is_instance_valid(hero): return
	time += dt
	var player := to_local(hero.global_position)
	for part in clusters:
		var area: Rect2 = part.area
		var p := area.get_center()
		var near := 1.0-smoothstep(6,33,player.distance_to(player.clamp(area.position,area.end)))
		var air := _air(p,16)
		var sway := sin(time*TAU/4.8-part.phase)
		var gust := sin(time*6.2+part.phase)
		var off := Vector2(sway*0.84,sway*0.54) + air*(0.092+0.063*gust)
		if part.twig: off *= 0.68
		if part.bed: off = Vector2.ZERO
		off += Vector2(gust,cos(time*10+part.phase))*near
		off.y -= part.spring*(1.1+sin(time*25))
		part.art.position = part.rest+off.limit_length(2.0).round()
		part.spring = move_toward(part.spring,0.0,dt*2.0)
	if leaves.is_empty(): return
	for i in range(leaves.size()-1,-1,-1):
		var leaf: Dictionary = leaves[i]
		leaf.life -= dt
		if leaf.life <= 0:
			leaves.remove_at(i)
			continue
		leaf.v.y = minf(leaf.v.y+dt*155,24)
		leaf.v.x = move_toward(leaf.v.x,0.0,dt*26)
		leaf.p += (leaf.v+_air(leaf.p,0)*4.2+Vector2(8*sin(time*8+leaf.seed),0))*dt
	queue_redraw()

func _draw() -> void:
	for leaf in leaves:
		var a := Color("ffb356") if leaf.seed%2 else Color("eb6137")
		if get_parent().theme == "silver":
			a = Color("ffdc85") if leaf.seed%2 else Color("cee0cf")
		a.a = smoothstep(0.0,0.33,leaf.life)
		var at: Vector2 = leaf.p.round()
		draw_rect(Rect2(at,Vector2(2,1)),a)
		draw_rect(Rect2(at+Vector2(roundf(cos(time*14+leaf.seed)),1),Vector2.ONE),a.darkened(0.22))

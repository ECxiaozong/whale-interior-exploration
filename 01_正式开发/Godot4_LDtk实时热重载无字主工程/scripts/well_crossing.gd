extends RefCounted

var base_cfg: Dictionary
var room: Node2D
var opened_at := -1.0
var returned_at := -1.0
var checkpoint := 0
var ejecting := false
var gate_clock := 2.35
var last_direction := 1.0

func setup(owner_room: Node2D) -> void:
	room = owner_room
	base_cfg = room.player.cfg
	room.player.cfg = base_cfg.duplicate(true)
	room.player.cfg.movement.walk_speed = 5.1
	room.player.cfg.movement.jump_speed = 10.65
	room.player.cfg.movement.gravity = 25.0
	room.player.cfg.movement.fall_speed = 16.0
	for raft in room.by_kind.get("Act2Platform", []):
		if raft.get_meta("fields").channel == "well_ferry":
			raft.set_meta("hold", float(raft.get_meta("fields").get("initial_wait_seconds", 2.5)))
			raft.set_meta("direction", 1.0)
			raft.set_meta("blocked_for", 0.0)
	room.player.cfg.movement.size_tiles = 0.88
	room.player.cfg.shrimp.reach_tiles = 2.8
	room.player._set_size(false)

func restore() -> void:
	room.player.cfg = base_cfg
	room.player._set_size(false)

func gate_opened() -> void:
	if opened_at >= 0.0:
		return
	opened_at = room.elapsed
	ejecting = false
	for raft in room.by_kind.get("Act2Platform", []):
		if raft.get_meta("fields").channel == "well_ferry":
			raft.set_meta("hold", 1.52)
			if absf(raft.position.x - (15.9 * 16.0 + 24.0)) < 2.0:
				checkpoint = maxi(checkpoint, 1)

func ferry_step(raft: AnimatableBody2D, dt: float) -> Vector2:
	var origin: Vector2 = raft.get_meta("origin")
	var goal := raft.position
	var direction := float(raft.get_meta("direction",1.0))
	var hold := float(raft.get_meta("hold",0.0))
	last_direction = direction
	if hold > 0.0:
		raft.set_meta("hold",maxf(0.0,hold-dt))
		return goal
	if direction < 0.0 and absf(raft.position.x-origin.x-208.0)<0.1:
		returned_at = room.elapsed
	var target := origin.x+208.0 if direction>0.0 else origin.x
	goal.x = move_toward(goal.x,target,float(raft.get_meta("fields").get("speed_px",54.4))*dt)
	if is_equal_approx(goal.x,target):
		raft.set_meta("direction",-direction)
		raft.set_meta("hold",4.4)
	return goal

func step() -> void:
	var hero = room.player
	var floor_y: float = hero.position.y
	if room.act2_channels_on("right_plate"):
		if checkpoint < 2:
			checkpoint = 2
		if hero.position.x < 9.6*16 and absf(floor_y-320.0)<3.0:
			checkpoint = maxi(checkpoint,3)
	if checkpoint >= 2 and hero.position.x >= 26.57*16 and hero.position.x <= 27.4*16 and absf(floor_y-8.9*16)<3.0:
		checkpoint = 4
	# Checkpoints follow the same progression as the reference prototype.
	match checkpoint:
		1:
			hero.last_safe = Vector2(16.46*16,320)
		2:
			hero.last_safe = Vector2(23.58*16,320)
		3:
			hero.last_safe = Vector2(7.74*16,320)
		4:
			hero.last_safe = Vector2(27.42*16,8.9*16)
	for box in room.by_kind.get("Crate", []):
		var bounds := Rect2(box.position - Vector2(7.04,7.04),Vector2(14.08,14.08))
		for acid: Rect2 in room.grid.acid_bounds:
			if bounds.intersects(acid):
				if box.get_meta("fields").get("channel","") == "gate_weight":
					box.position = box.get_meta("last_safe",box.get_meta("origin"))
					room.player._box_slides.erase(box)
					room.player._box_fall[box] = 0.0
					return
				reset_transport()
				return

func recover_player() -> void:
	if checkpoint <= 1:
		reset_transport()
		return
	for raft in room.by_kind.get("Act2Platform", []):
		if raft.get_meta("fields").channel == "well_ferry":
			raft.position = Vector2(23.0*16+24,322.5) if checkpoint == 2 else Vector2(184,322.5)
			raft.set_meta("direction", -1.0 if checkpoint == 2 else 1.0)
			raft.set_meta("hold", 2.1 if checkpoint == 2 else 4.0)
	room.player._respawn_at(room.player.last_safe)

func reset_transport() -> void:
	var keep_gate := opened_at >= 0.0 and checkpoint >= 1
	if not keep_gate:
		opened_at = -1.0
		returned_at = -1.0
		checkpoint = 0
	room.act2_phase_values["right_plate"] = false
	room.act2_phase_values["well_gate"] = keep_gate
	ejecting = false
	gate_clock = 2.35
	for box in room.by_kind.get("Crate", []):
		if box.get_meta("fields").get("channel","") != "well_box":
			continue
		box.position = Vector2(17.57*16+7.04,320-7.04) if keep_gate else Vector2(8.5*16+7.04,320-7.04)
		box.velocity = Vector2.ZERO
		room.player._box_slides.erase(box)
		room.player._box_fall[box] = 0.0
	for raft in room.by_kind.get("Act2Platform", []):
		if raft.get_meta("fields").channel == "well_ferry":
			raft.position = Vector2(15.9*16+24,322.5) if keep_gate else Vector2(184,322.5)
			raft.set_meta("direction",1.0)
			raft.set_meta("hold",2.7 if keep_gate else 1.0)
	room.player._respawn_at(Vector2(16.46*16,320) if keep_gate else Vector2(3.44*16,320))
	room.update_act2_phases()

func acid_step(emitter: Node2D, hull: Rect2) -> bool:
	var f: Dictionary = emitter.get_meta("fields")
	var drop := emitter.get_node("Drop") as Polygon2D
	var period := float(f.get("period",3.2))
	var local_time: float = room.elapsed + float(f.get("offset",0.0))
	if f.get("gate_timed",false):
		if last_direction < 0.0 and returned_at >= 0.0:
			local_time = room.elapsed-returned_at-.91
		elif opened_at >= 0.0:
			local_time = room.elapsed-opened_at
	var phase := fposmod(local_time,period)
	var lead := float(f.get("lead",.64))
	var warning := phase >= lead-.28 and phase < lead
	var lip := emitter.get_node_or_null("Lip") as Line2D
	if lip != null:
		lip.default_color = Color("#f2ffd0") if warning else Color("#93b867")
	var releases: Array = [lead,lead+.35] if f.get("double",false) else [lead]
	var cycle := floori(local_time / period)
	var hit_hero := false
	for i in releases.size():
		var part := drop
		if i == 1:
			part = emitter.get_node_or_null("SecondDrop") as Polygon2D
			if part == null:
				part = drop.duplicate() as Polygon2D
				part.name = "SecondDrop"
				emitter.add_child(part)
		var key := "landed_"+str(i)
		var cycle_key := "cycle_"+str(i)
		if emitter.get_meta(cycle_key,-999) != cycle:
			emitter.set_meta(cycle_key,cycle)
			emitter.set_meta(key,false)
		var falling: bool = phase >= float(releases[i])
		var y: float = (phase-float(releases[i]))*float(f.get("speed_px",168.0))
		part.position = Vector2(0,y)
		part.visible = falling and emitter.position.y+y<float(f.end_y) and not emitter.get_meta(key,false)
		if not part.visible:
			continue
		var at := part.global_position
		var query := PhysicsRayQueryParameters2D.create(at-Vector2(0,float(f.get("speed_px",168.0))/60.0+2.0),at+Vector2(0,2),1,[room.player.get_rid()])
		var collision := room.get_world_2d().direct_space_state.intersect_ray(query)
		if not collision.is_empty():
			emitter.set_meta(key,true)
			part.visible = false
		elif hull.intersects(Rect2(at-Vector2(3.52,4.48),Vector2(7.04,8.96))):
			hit_hero = true
	if hit_hero:
		room.player._hurt(2,"acid")
	return hit_hero

extends AnimatableBody2D
## The room creates the plank's centered rectangle. Its pivot stays fixed.
var hero: Node2D
var room: Node2D
var branch_art := {}
var has_bark := false
var beam_size := Vector2.ZERO
var max_tilt := deg_to_rad(19.0)
var previous_puff := false
var landed := false
var release_y := INF
var last_fall_speed := 0.0
var airborne_crates := {}
var stop := StaticBody2D.new()
var returning := {}
var low_rise := 88.0
var high_rise := 182.0
var last_launch_height := 0.0

static func configure(_pos: Vector2, size: Vector2, f: Dictionary, player: Node2D, owner_room: Node2D) -> Node2D:
	var plank := new()
	plank.sync_to_physics = false
	plank.hero = player
	plank.room = owner_room
	plank.beam_size = size
	plank.low_rise = float(f.get("low_rise_px", 88.0))
	plank.high_rise = float(f.get("high_rise_px", 182.0))
	return plank

func _ready() -> void:
	set_meta("surface", "hard_rough")
	previous_puff = hero.inflated
	# A low wheel stop leaves two tiles of standing room beside the gate.
	stop.top_level = true
	stop.collision_mask = 0
	add_child(stop)
	stop.global_position = global_position + Vector2(beam_size.x * 0.5 + 34, -beam_size.y * 0.5 - 3)
	preload("res://scripts/room_grid.gd").collision(stop, Vector2(4, 6))
	stop.add_collision_exception_with(hero)
	stop.draw.connect(_draw_stop)

func _draw_stop() -> void:
	# A bolted iron shoe with a bronze wear plate facing the crate.
	var outline := Color("#1a2233")
	var iron := Color("#465064")
	var bronze := Color("#967054")
	stop.draw_rect(Rect2(-2, -3, 5, 6), outline)
	stop.draw_rect(Rect2(3, -1, 2, 4), outline)
	stop.draw_rect(Rect2(-4, 1, 11, 2), outline)
	stop.draw_rect(Rect2(-1, -3, 3, 1), Color("#d5b18a"))
	stop.draw_rect(Rect2(-2, -2, 1, 3), bronze)
	stop.draw_rect(Rect2(-1, -2, 3, 3), iron)
	stop.draw_rect(Rect2(2, -1, 1, 2), bronze)
	stop.draw_rect(Rect2(3, 0, 1, 1), iron)
	stop.draw_rect(Rect2(-3, 1, 9, 1), iron)
	stop.draw_rect(Rect2(0, -1, 1, 1), Color("#b8c2c5"))
	stop.draw_rect(Rect2(5, 1, 1, 1), bronze)

func _arm_at(foot: Vector2, tolerance: float) -> float:
	var local := to_local(foot)
	if absf(local.x) > beam_size.x * 0.5 + 2.0 or absf(local.y + beam_size.y * 0.5) > tolerance:
		return 0.0
	return clampf(local.x / (beam_size.x * 0.5), -1.0, 1.0)

func _supports(crate: CharacterBody2D, size: Vector2) -> bool:
	var foot := crate.global_position + Vector2.DOWN * (size.y * 0.5 + 7.0)
	var query := PhysicsRayQueryParameters2D.create(crate.global_position, foot, 1, [crate.get_rid()])
	return get_world_2d().direct_space_state.intersect_ray(query).get("collider") == self

# Crates can land beyond the curb or be restored there from an earlier visit.
# Slide them back along the deck without moving the hero or the upper load.
func _clear_gate_landing(crate: CharacterBody2D, dt: float) -> void:
	var size: Vector2 = crate.get_meta("size")
	var deck := global_position.y - beam_size.y * 0.5
	var feet := crate.global_position.y + size.y * 0.5
	var limit := stop.global_position.x - 2.0 - size.x * 0.5
	var excess := crate.global_position.x - limit
	if excess < 0.4 or absf(feet - deck) > 2.0:
		if returning.erase(crate):
			crate.remove_collision_exception_with(stop)
		return
	if not returning.has(crate):
		returning[crate] = true
		crate.add_collision_exception_with(stop)
	crate.move_and_collide(Vector2.LEFT * minf(excess, 120.0 * dt), false, 0.001)

func _physics_process(dt: float) -> void:
	var hull: Rect2 = hero.body_rect()
	var feet := Vector2(hull.get_center().x, hull.end.y)
	var player_arm := _arm_at(feet, 5.5)
	var on_beam: bool = hero.is_on_floor() and absf(player_arm) > 0.03
	if previous_puff and not hero.inflated and not hero.is_on_floor():
		release_y = feet.y
	if hero.inflated:
		release_y = INF
	previous_puff = hero.inflated
	var torque: float = player_arm * (0.25 if bool(hero.inflated) else 1.6) if on_beam else 0.0
	var impact: bool = on_beam and not landed and not bool(hero.inflated) and last_fall_speed > 62.0
	var slam: bool = impact and feet.y - release_y >= 80.0 and last_fall_speed >= 240.0
	for crate: CharacterBody2D in room.by_kind.get("Crate", []):
		if not crate.visible or crate.collision_layer == 0:
			continue
		_clear_gate_landing(crate, dt)
		if airborne_crates.has(crate):
			# The player's crate solver owns gravity and vertical collisions.
			# Supply the lateral part of the impulse only until the next landing.
			var box_vy := float(hero._box_fall.get(crate, 0.0))
			if box_vy >= 0.0:
				crate.remove_collision_exception_with(self)
			if absf(box_vy) < 0.01:
				airborne_crates.erase(crate)
			else:
				crate.move_and_collide(Vector2.RIGHT * float(airborne_crates[crate]) * dt)
				continue
		var size: Vector2 = crate.get_meta("size")
		if not _supports(crate, size):
			continue
		var arm := _arm_at(crate.global_position + Vector2.DOWN * size.y * 0.5, 6.0)
		torque += arm
		if impact and player_arm * arm < -0.12:
			last_launch_height = high_rise if slam else low_rise
			var gravity: float = hero.cfg.movement.gravity * hero.tile
			hero._box_fall[crate] = -sqrt(2.0 * gravity * last_launch_height) - gravity * dt * 0.5
			crate.add_collision_exception_with(self)
			airborne_crates[crate] = signf(arm) * (47.0 if slam else 52.0)
			hero.sound("hippo_push_box")
	if hero.is_on_floor():
		release_y = INF
	landed = on_beam
	last_fall_speed = hero.velocity.y
	var angle := max_tilt * clampf(torque, -1.0, 1.0)
	rotation = move_toward(rotation, angle, dt * (3.0 if impact else 0.95))
	queue_redraw()

func _draw() -> void:
	if not branch_art.is_empty():
		draw_set_transform(Vector2.ZERO,-rotation)
		draw_texture(branch_art.stump,Vector2(-24,-3))
		draw_set_transform(Vector2.ZERO)
		draw_texture(branch_art.beam,Vector2(-144,-3))
		draw_texture(branch_art.pivot,Vector2(-10,-9))
		return
	var half := beam_size.x * 0.5
	# Counterrotate the fixed fulcrum. Draw stepped pixel rows rather than
	# rotating a smooth triangular silhouette along with the plank.
	draw_set_transform(Vector2.ZERO, -rotation)
	for y in range(2, 18):
		var radius := 3 + roundi(y*y * 0.030)
		draw_rect(Rect2(-radius,y,2*radius+1,1),Color("402339"))
		for side in [-1,1]:
			draw_rect(Rect2(side*(radius-1),y,1,1), Color("d18651"))
			draw_rect(Rect2(side*roundi(radius*0.54),y,1,1), Color("985448"))
	draw_rect(Rect2(-13,16,27,2),Color("e9a658"))
	draw_set_transform(Vector2.ZERO)
	if not has_bark:
		draw_rect(Rect2(-beam_size * 0.5, beam_size), Color("#674d48"))
		draw_rect(Rect2(-half, -beam_size.y * 0.5, beam_size.x, 2), Color("#c7b897"))
	for side in [-1,1]:
		for x in [5,10,half-6,half-3]:
			draw_rect(Rect2(side*x-1,-beam_size.y/2,2,beam_size.y), Color("813c33"))
			draw_rect(Rect2(side*x-1,-3,1,5), Color("ffc47b"))
	# 轮心与秤梁同轴，轮缘铆钉随着倾斜一起转动。
	for y in range(-7,8):
		var r := roundi(sqrt(49-y*y))
		draw_rect(Rect2(-r,y,r*2+1,1),Color("f4b35e"))
		if r > 1:
			draw_rect(Rect2(1-r,y,r*2-1,1),Color("63273b"))
		if r > 3:
			draw_rect(Rect2(3-r,y,r*2-5,1),Color("a25b42"))
	for i in 8:
		var at := (Vector2.from_angle(i*PI/4.0)*5.0).round()
		draw_rect(Rect2(at,Vector2.ONE),Color("ffdf99"))
	draw_rect(Rect2(-2,-2,5,5),Color("241a30"))
	draw_rect(Rect2(-1,-1,3,3),Color("86ffdc"))

extends AnimatableBody2D
## The room creates the plank's centered rectangle. Its pivot stays fixed.
const Art := preload("res://scripts/mechanism_art.gd")
var hero: Node2D
var room: Node2D
var branch_art := {}
var has_bark := false
var beam_size := Vector2.ZERO
var max_tilt := deg_to_rad(16.0)
var landed := false
var peak_y := INF
var last_drop := 0.0
var impulse := 0.0
var struck_arm := 0.0
var last_fall_speed := 0.0
var airborne_crates := {}
const ARM_LIP := 11.0
const SHELF_LIP := 8.0
var curbs: Array[StaticBody2D] = []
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
	# 细铜箍在低照度下仍须和梁面区分，保留环境色及受光。
	self_modulate = Color(1.52, 1.46, 1.38)
	# 两块装箱台承接位于梁面上一格。挡边只拦箱，不给玩家额外落脚点。
	for side in [-1, 1]:
		_add_curb(Vector2(side * (beam_size.x * 0.5 - 2.0), -beam_size.y * 0.5 - ARM_LIP / 2), false)
		var grid = room.grid
		var start := Vector2i(((position - Vector2(grid.terrain.position)) / 16.0).floor())
		start.x += side * ceili(beam_size.x / 32.0) - int(side < 0)
		start.y -= 1
		var edge := start.x
		while edge >= 0 and edge < grid._terrain_w and start.y >= 0 and grid._terrain_raw[start.y*grid._terrain_w+edge] == 5:
			edge += side
		if edge != start.x:
			var corner := Vector2(edge + int(side < 0), start.y) * 16 + Vector2(grid.terrain.position)
			_add_curb(corner - position + Vector2(-side * 12, -SHELF_LIP / 2), true)

func _add_curb(offset: Vector2, fixed: bool) -> void:
	var curb := StaticBody2D.new()
	curb.collision_mask = 0
	curb.top_level = fixed
	if fixed:
		curb.set_meta("push_through_dir", -signf(offset.x))
	add_child(curb)
	curb.global_position = to_global(offset)
	preload("res://scripts/room_grid.gd").collision(curb, Vector2(4, SHELF_LIP if fixed else ARM_LIP))
	curb.add_collision_exception_with(hero)
	curb.draw.connect(_draw_curb.bind(curb))
	curbs.append(curb)

## 平台挡板单向放行：箱子落到挡板外侧（悬崖侧）时临时豁免碰撞，玩家能把它推回平台；
## 箱子完全回到平台内侧后恢复阻挡，内侧向外推仍被挡住、防止箱子坠崖死档。
## 只作用于 top_level 的平台挡板；秤臂挡板保持双向阻挡不变。
func _relieve_outer_curbs() -> void:
	var center_x := global_position.x
	for crate: CharacterBody2D in room.by_kind.get("Crate", []):
		if not is_instance_valid(crate) or not crate.visible or airborne_crates.has(crate):
			continue
		var half := float(crate.get_meta("size").x) * 0.5
		for curb in curbs:
			if not curb.top_level:
				continue
			var outward := signf(curb.global_position.x - center_x)
			if is_zero_approx(outward):
				continue
			var rel := (crate.global_position.x - curb.global_position.x) * outward
			if rel > half * 0.5:
				# 箱子（中心）已在挡板外侧：放行，让它能被推回内侧。
				crate.add_collision_exception_with(curb)
			elif rel < -(half + 4.0):
				# 箱子完全回到平台内侧：恢复挡板阻挡。
				crate.remove_collision_exception_with(curb)

func _draw_curb(curb: StaticBody2D) -> void:
	var h := SHELF_LIP if curb.top_level else ARM_LIP
	curb.draw_set_transform(Vector2(0, -h / 2))
	curb.draw_rect(Rect2(-2, 0, 4, h), Color("#321c2c"))
	curb.draw_rect(Rect2(-1, 0, 2, h-1), Color("#bc6333"))
	curb.draw_rect(Rect2(-2, 0, 4, 2), Color("#ffe393"))
	curb.draw_rect(Rect2(-2, 2, 1, h-4), Color("#e7aa49"))
	curb.draw_rect(Rect2(-3, h-2, 6, 2), Color("#905334"))
	curb.draw_rect(Rect2(-2, h-2, 4, 1), Color("#ffd483"))

# 查询不会自动继承角色的碰撞例外。只忽略挡箱唇，保留梁面及周围所有实体。
func inflation_clearance(query: PhysicsShapeQueryParameters2D, width: float) -> float:
	var ignored := query.exclude
	for curb in curbs:
		ignored.append(curb.get_rid())
	query.exclude = ignored
	return (query.shape.size.x - width) * 0.5 * absf(tan(rotation))

func _arm_at(foot: Vector2, tolerance: float) -> float:
	var local := to_local(foot)
	if absf(local.x) > beam_size.x * 0.5 + 2.0 or absf(local.y + beam_size.y * 0.5) > tolerance:
		return 0.0
	return clampf(local.x / (beam_size.x * 0.5), -1.0, 1.0)

func _supports(crate: CharacterBody2D, size: Vector2) -> bool:
	var foot := crate.global_position + Vector2.DOWN * (size.y * 0.5 + 10.0)
	var query := PhysicsRayQueryParameters2D.create(crate.global_position, foot, 1, [crate.get_rid()])
	return get_world_2d().direct_space_state.intersect_ray(query).get("collider") == self

# 第一段行程最多把箱底送到高盘下方。按当前箱底算距离，往轴心推也不能抄近路。
# 第二段需要井顶高度的自由落差，以水平梁面为基准，消除倾角对起落高度的影响。
func _launch_height(crate: CharacterBody2D, arm: float, drop: float) -> float:
	var tile := float(hero.tile)
	var foot: float = crate.position.y + crate.get_meta("size").y * 0.5
	var first_stop := lerpf(low_rise, high_rise, 0.67)
	for plate in room.by_kind.get("Plate", []):
		if (plate.position.x - position.x) * arm <= 0.0:
			continue
		var landing: float = plate.position.y + plate.get_meta("size").y * 0.5
		first_stop = clampf(foot - landing - 0.7 * tile, low_rise, first_stop)
		break
	var fall := drop / tile
	var height := (position.y - beam_size.y * 0.5 - peak_y) / tile
	var rise := lerpf(low_rise, first_stop, smoothstep(2.0, 6.0, fall))
	return lerpf(rise, high_rise, smoothstep(9.0, 9.8, height) * smoothstep(6.0, 7.8, fall))

# 箱体重力、阻挡和实际落地由玩家脚本统一结算。沿秤臂的冲量按压板位置和弹道时间求解。
func _outward_speed(crate: CharacterBody2D, arm: float, gravity: float) -> float:
	for plate in room.by_kind.get("Plate", []):
		if (plate.position.x - position.x) * arm <= 0.0:
			continue
		var foot: float = crate.position.y + crate.get_meta("size").y * 0.5
		var landing: float = plate.position.y + plate.get_meta("size").y * 0.5
		var target: float = plate.position.x
		if foot - landing > last_launch_height:
			# 轻落不足以够到高盘时，落回同侧装箱台，玩家可就地再试。
			landing = position.y - beam_size.y * 0.5 - hero.tile
			target -= signf(arm) * hero.tile * 0.75
		var up := sqrt(2.0 * last_launch_height / gravity)
		var down := sqrt(2.0 * maxf(0.0, last_launch_height + landing - foot) / gravity)
		return (target - crate.position.x) / (up + down)
	return signf(arm) * 48.0

func _physics_process(dt: float) -> void:
	_relieve_outer_curbs()
	var hull: Rect2 = hero.body_rect()
	var feet := Vector2(hull.get_center().x, hull.end.y)
	var player_arm := _arm_at(feet, 5.5)
	var on_beam: bool = hero.is_on_floor() and absf(player_arm) > 0.03
	# 从最近的自由下落最高点量起。平台跳下、收起河豚和虾炮高跳遵守相同的落差规律。
	if hero.inflated:
		peak_y = INF
	elif not hero.is_on_floor():
		peak_y = minf(peak_y, feet.y)
	var torque: float = player_arm * (0.25 if bool(hero.inflated) else 1.6) if on_beam else 0.0
	var impact: bool = on_beam and not landed and not bool(hero.inflated) and last_fall_speed > 62.0
	var drop := maxf(0.0, feet.y - peak_y)
	# 普通跳与高落之间连续插值。脚下短暂离板不触发二次发射。
	impact = impact and drop > 4.0
	impulse = maxf(0.0, impulse - dt * 3.5)
	for crate: CharacterBody2D in room.by_kind.get("Crate", []):
		if not crate.visible or crate.collision_layer == 0:
			continue
		if airborne_crates.has(crate):
			# The player's crate solver owns gravity and vertical collisions.
			# Supply the lateral part of the impulse only until the next landing.
			var box_vy := float(hero._box_fall.get(crate, 0.0))
			if box_vy >= 0.0:
				crate.remove_collision_exception_with(self)
				for curb in curbs:
					if not curb.top_level:
						crate.remove_collision_exception_with(curb)
			if absf(box_vy) < 0.01:
				airborne_crates.erase(crate)
			else:
				crate.move_and_collide(Vector2.RIGHT * float(airborne_crates[crate]) * dt)
				continue
		var size: Vector2 = crate.get_meta("size")
		if not _supports(crate, size):
			continue
		var arm := _arm_at(crate.global_position + Vector2.DOWN * size.y * 0.5, 10.0)
		torque += arm
		if impact and player_arm * arm < -0.12:
			last_drop = drop
			last_launch_height = _launch_height(crate, arm, drop)
			impulse = 1.0
			struck_arm = player_arm
			var gravity: float = hero.cfg.movement.gravity * hero.tile
			hero._box_fall[crate] = -sqrt(2.0 * gravity * last_launch_height) - gravity * dt * 0.5
			crate.add_collision_exception_with(self)
			for curb in curbs:
				if not curb.top_level:
					crate.add_collision_exception_with(curb)
			airborne_crates[crate] = _outward_speed(crate, arm, gravity)
			hero.sound("hippo_push_box")
	if hero.is_on_floor():
		peak_y = INF
	landed = on_beam
	last_fall_speed = hero.velocity.y
	var angle := max_tilt * clampf(torque, -1.0, 1.0)
	rotation = move_toward(rotation, angle, dt * (3.0 if impact else 0.95))
	queue_redraw()

func _draw() -> void:
	# 金色冲量沿受击端奔向发射端，落得越高，余波越长。
	if impulse > 0.0:
		var energy := last_launch_height / high_rise
		var span := beam_size.x * 0.5 - 5.0
		var side := signf(struck_arm)
		for i in range(3 + roundi(8 * energy)):
			var t := (1.0 - impulse) * 1.6 - i * 0.045
			if t < 0.0 or t > 1.0:
				continue
			var x := roundf(lerpf(span * side, -span * side, t))
			draw_rect(Rect2(x - 3, -5, 6, 2), Color(1.0, 0.78, 0.39, impulse))
	if not branch_art.is_empty():
		draw_set_transform(Vector2.ZERO,-rotation)
		draw_texture(branch_art.stump,Vector2(-24,-3))
		draw_set_transform(Vector2.ZERO)
		draw_texture(branch_art.beam,Vector2(-beam_size.x * 0.5,-3))
		draw_texture(branch_art.pivot,Vector2(-10,-9))
		return
	# 固定的拱脚抵消梁的转角，铜箍和轴承跟随倾斜。
	draw_set_transform(Vector2.ZERO, -rotation)
	for y in range(3, 16):
		var r := 4 + roundi((y - 3) * (y - 3) * 0.065)
		draw_rect(Rect2(-r,y,r*2+1,1),Art.INK)
		for side in [-1,1]:
			draw_rect(Rect2(side*(r-2)-1,y,3,1),Art.BRONZE)
			draw_rect(Rect2(side*(r-1),y,1,1),Art.EDGE)
			draw_rect(Rect2(side*(r-4),y,1,1),Art.SHADE)
	for i in 3:
		draw_rect(Rect2(i-1,10+i,3-i,4-i),Art.SHADE)
		draw_rect(Rect2(-i,11+i,1,1),Art.BRONZE)
	draw_rect(Rect2(-13,15,27,3),Art.WELL)
	draw_rect(Rect2(-12,15,25,1),Art.EDGE)
	draw_rect(Rect2(-10,16,21,1),Art.BRONZE)
	draw_set_transform(Vector2.ZERO)
	if not has_bark:
		_draw_ribs()
	_draw_bearing()

func _draw_ribs() -> void:
	var half := beam_size.x * 0.5
	var top := -beam_size.y * 0.5
	draw_rect(Rect2(-beam_size * 0.5, beam_size), Art.INK)
	draw_rect(Rect2(-half,top,beam_size.x,1),Art.GLINT)
	draw_rect(Rect2(-half,top+1,beam_size.x,1),Art.BONE)
	draw_rect(Rect2(-half,top+2,beam_size.x,1),Art.BRONZE)
	draw_rect(Rect2(-half,-top-2,beam_size.x,1),Art.SHADE)
	# 成对肋片铆接在铜箍下，梁面亮边与踩踏高度重合。
	for side in [-1,1]:
		for x in range(12, int(half)-10, 20):
			for i in 7:
				var y := roundi(i * .5)
				var u: int = side*(x+i)
				draw_rect(Rect2(u,top+3,1,4-y),Art.WELL)
				draw_rect(Rect2(u,top+6-y,1,1),Art.BRONZE)
				draw_rect(Rect2(u,top+3,1,1),Art.SHADE)
				if x < 60:
					draw_rect(Rect2(u,top+8-y,1,1),Art.BONE)
			draw_rect(Rect2(side*x-1,top,3,beam_size.y),Art.BRONZE)
			draw_rect(Rect2(side*x-1,top,1,beam_size.y-1),Art.EDGE)
			draw_rect(Rect2(side*x,top+2,1,1),Art.GLINT)
		for edge in [half-6,half-3]:
			draw_rect(Rect2(side*edge-1,top,2,beam_size.y),Art.BRONZE)
			draw_rect(Rect2(side*edge-1,top,1,beam_size.y-1),Art.GLINT)

func _draw_bearing() -> void:
	# 内圈的青色珐琅在打击瞬间变亮，沿用已有冲量，不引入额外时钟。
	var enamel := Color("#49c8c8").lerp(Art.GLINT,impulse)
	for y in range(-9,10):
		var r := roundi(sqrt(85-y*y))
		draw_rect(Rect2(-r,y,2*r+1,1),Art.INK)
		draw_rect(Rect2(1-r,y,2*r-1,1),Art.EDGE if y < 0 else Art.BRONZE)
		if abs(y) < 8:
			draw_rect(Rect2(2-r,y,2*r-3,1),Art.WELL)
		if abs(y) <= 5:
			var inner := roundi(sqrt(28-y*y))
			draw_rect(Rect2(-inner,y,2*inner+1,1),Art.BRONZE if y<0 else Art.EDGE)
			draw_rect(Rect2(1-inner,y,2*inner-1,1),Art.INK)
		if abs(y) <= 3:
			var w := 3-absi(y)
			draw_rect(Rect2(-w,y,2*w+1,1),enamel if y<=0 else enamel.darkened(.4))
	for i in 8:
		var at := (Vector2.from_angle(i*PI/4.0)*7.0).round()
		draw_rect(Rect2(at,Vector2.ONE),Art.GLINT)
	draw_rect(Rect2(-1,-1,2,1),Color.WHITE)

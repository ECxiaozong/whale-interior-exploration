extends SceneTree

const Room := preload("res://scripts/ldtk_room.gd")
const Hero := preload("res://scenes/player.tscn")
const RouteEffects := preload("res://scripts/stomach_route_effects.gd")
const SPIKE_CENTER := Vector2(64, 64)

class Fixture extends Node2D:
	var room := Room.new()
	var player := Hero.instantiate()

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("LEVER_AND_SPIKE_FEEL_FAIL ", detail)

func run() -> void:
	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var game := Fixture.new()
	root.add_child(game)
	game.add_child(game.room)
	game.room.set_physics_process(false)
	game.room.settings.visual_theme = ""
	game.room.grid = Room.Grid.new()
	game.room.add_child(game.room.grid)
	game.room.grid.add_child(game.room.grid.terrain)
	game.room.grid.add_child(game.room.grid.fluids)
	game.room.prop_defs = JSON.parse_string(FileAccess.get_file_as_string(
		"res://assets/environment/props/props_sheet.json")).sprites
	game.room.add_child(game.player)
	game.player.set_physics_process(false)
	game.player.last_safe = Vector2(24, 96)
	var expected := {
		"up": [Vector2(10, 7.2), Vector2(0, 4.4)],
		"down": [Vector2(10, 7.2), Vector2(0, -4.4)],
		"left": [Vector2(7.2, 10), Vector2(4.4, 0)],
		"right": [Vector2(7.2, 10), Vector2(-4.4, 0)],
	}
	var center := SPIKE_CENTER
	for direction in expected:
		game.room.make_entity({
			"__identifier": "Spike",
			"iid": direction,
			"px": [center.x, center.y],
			"width": 16,
			"height": 16,
			"__pivot": [0.5, 0.5],
			"fieldInstances": [{"__identifier": "direction", "__value": direction}],
		}, Vector2.ZERO)
		var hitbox := Room.spike_hitbox(Vector2(16, 16), direction)
		var shape: CollisionShape2D = game.room.entities[direction].get_node("Hitbox")
		var size := (shape.shape as RectangleShape2D).size
		check(size.is_equal_approx(expected[direction][0]) and shape.position.is_equal_approx(expected[direction][1])
			and size.is_equal_approx(hitbox.size) and shape.position.is_equal_approx(hitbox.offset),
			"鱼骨刺尺寸与贴底偏移不符：" + direction)
		center.x += 32.0

	var hero = game.player
	var health: int = hero.half_hearts
	var half_width: float = hero.body_rect().size.x * 0.5
	var safe_feet := [
		SPIKE_CENTER + Vector2(0, -8 + 5),
		SPIKE_CENTER + Vector2(-half_width - 6, 7),
		SPIKE_CENTER + Vector2(half_width + 6, 7),
	]
	for feet: Vector2 in safe_feet:
		hero.position = feet
		await physics_frame
		await physics_frame
		check(not hero._process_areas() and hero.half_hearts == health, "擦过刺尖或外沿时不掉血")

	var base_feet := SPIKE_CENTER + Vector2(0, 5)
	hero.position = base_feet
	await physics_frame
	await physics_frame
	check(hero._process_areas() and hero.half_hearts == health - 2, "踩进刺体底座扣一整心")

	var preview := RouteEffects.new()
	preview.game = game
	game.room.entities.up.get_meta("fields").lethal_preview = true
	hero._set_health(health)
	hero._invulnerable = 0
	hero.died.connect(func(): pass)
	for feet: Vector2 in safe_feet:
		hero.position = feet
		preview._physics_process(1.0 / 60.0)
		check(hero.half_hearts == health, "预览致死刺的刺尖与外沿同样安全")
	hero.position = base_feet
	preview._physics_process(1.0 / 60.0)
	check(hero.half_hearts == 0, "预览致死刺只在进入缩小的碰撞体后致死")
	preview.free()
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	var orphan_delta := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - baseline
	check(orphan_delta == 0, "退出无孤儿节点")
	print("LEVER_AND_SPIKE_FEEL_", "PASS" if failures == 0 else "FAIL", " orphan_delta=", orphan_delta)
	quit(0 if failures == 0 else 1)

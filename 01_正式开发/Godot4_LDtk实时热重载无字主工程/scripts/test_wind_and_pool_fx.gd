extends SceneTree
## 用工具箱的参数和实际拉杆输入测试风口，不在正式房写入试验机关。
const Tiled := preload("res://scripts/tiled_world_loader.gd")
const Water := preload("res://scripts/interactive_water.gd")
const MAP_ROOT := "../Tiled_鲸魂曲大世界关卡工程/"
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("WIND_POOL_FAIL ", detail)

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func press_lever() -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_E
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await ticks(5)

func check_water() -> void:
	var pools: Array[Dictionary] = [
		{"kind":2, "rect":Rect2(0,0,80,16)}, {"kind":2, "rect":Rect2(16,16,48,16)},
		{"kind":1, "rect":Rect2(80,16,16,32)}, {"kind":1,"rect":Rect2(96,0,16,48)}
	]
	var runs := Water.surface_runs(pools)
	var volume := 0.0
	for run in runs:
		volume += run.rect.get_area()
		check(run.level == 0, "阶梯池底和水下平台不能产生第二条水线")
	check(volume == 3328.0 and runs.size() == 5, "不填池底孔洞，不跨液体合并")
	check(pools[0].rect.size.y == 16, "不改物理矩形")

func run() -> void:
	check_water()
	var game = preload("res://scenes/main.tscn").instantiate()
	var path := ProjectSettings.globalize_path("res://").path_join(MAP_ROOT).simplify_path()
	game.source_path = path.path_join("正式关卡/正式大世界.world")
	game.save_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	game.enter("A3_09","from_A3_13")
	await ticks(60)
	var room = game.room
	var feet: Vector2 = game.player.position
	var entries := []
	for key in ["双向风口","风向拉杆"]:
		var src := path.path_join("搭图工具箱/03_搭互动机关/肺腔换向风/" + key + ".tj")
		var obj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(src)).object
		var entry := {"__identifier":obj.type,"iid":"fixture_" + key,"width":obj.width,"height":obj.height,
			"__pivot":[0.5,0.5],"px":[feet.x,feet.y-8],"fieldInstances":Tiled.field_instances(Tiled.properties(obj.properties))}
		check(Tiled.valid_entity(entry),key)
		entries.append(entry)
		room.make_entity(entry, Vector2.ZERO)
	var fan = room.entities[entries[0].iid]
	await ticks(6)
	var area: Rect2 = Rect2(fan.position - fan.extent/2,fan.extent)
	for expected in [8,-8,8]:
		check(fan.is_in_group("wind") and fan.get_meta("wind_velocity") == Vector2(expected,0), "换向同步物理风区和穗头")
		check(game.player._wind_at_body().x == expected, "角色实际检测到同向横风")
		check(area == Rect2(fan.position - fan.extent/2,fan.extent), "换向时作用范围固定")
		await press_lever()
	var invalid: Dictionary = entries[0].duplicate(true)
	invalid.fieldInstances = Tiled.field_instances({"reverse_on_toggle":true})
	check(not Tiled.valid_entity(invalid), "换向必须指定频道")
	invalid.fieldInstances = []
	check(Tiled.valid_entity(invalid), "旧风口没有新增字段也可加载")
	game.enter("A3_04","start")
	await ticks(4)
	check(game.room.grid.fluids.modulate.a == 1.0 and game.room.water_fx != null, "混合房风迹不继承水砖透明度")
	game.free()
	root.get_node("AudioManager").stop_all()
	var until := Time.get_ticks_msec() + 350
	await create_timer(0.2, true, false, true).timeout
	while Time.get_ticks_msec() < until:
		await process_frame
	if failures == 0:
		print("WIND_POOL_PASS")
	quit(int(failures > 0))

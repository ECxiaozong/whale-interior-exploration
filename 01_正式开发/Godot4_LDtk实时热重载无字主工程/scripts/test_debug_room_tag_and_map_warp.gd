extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"

var failed := false


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, msg: String) -> bool:
	if not ok:
		failed = true
		printerr("DEBUG_TAG_MAP_FAIL ", msg)
	return ok


func run() -> void:
	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var game = MAIN.instantiate()
	game.source_path = ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	game.save_enabled = false
	game.override_path = "user://debug_picker_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	root.add_child(game)
	game.watcher.set_process(false)
	game.player.set_physics_process(false)
	await process_frame

	if check(game.picker != null and game.minimap != null, "picker 与 minimap 必须成功加载"):
		await exercise(game)

	if FileAccess.file_exists(game.override_path):
		DirAccess.remove_absolute(game.override_path)
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == baseline, "孤儿节点数须回到基线")
	if not failed:
		print("DEBUG_ROOM_TAG_AND_MAP_WARP_PASS")
	quit(1 if failed else 0)


func exercise(game: Node) -> void:
	var picker = game.picker
	var map = game.minimap
	check(not picker.show_room_tag and not picker._tag_layer.visible, "默认隐藏顶部房号浮标")

	var hero = game.player
	hero.shrimp_unlocked = true
	picker.open_picker()
	picker.unlock_btn.pressed.emit()
	picker.invincible_btn.pressed.emit()
	check(hero.shrimp_unlocked and hero.puffer_unlocked and hero.octopus_unlocked, "开启临时全技能")
	var hp: int = hero.half_hearts
	hero._hurt(99, "spike")
	hero._change_health(0, "acid")
	hero._die()
	check(hero.half_hearts == hp and not game.death_pending, "无敌阻止伤害和直接致死")
	check(game._write_checkpoint(hero.room_spawn, {}, {}, "", {}, false), "测试槽写入")
	var state := preload("res://scripts/save_store.gd").read_save(game._world_path, game.override_path)
	check(state.get("abilities") == {"shrimp":true, "octopus":false, "puffer":false}, "临时能力不得写进存档")
	picker.unlock_btn.pressed.emit()
	picker.invincible_btn.pressed.emit()
	check(hero.shrimp_unlocked and not hero.puffer_unlocked and not hero.octopus_unlocked, "关闭后恢复已获技能")
	hero._hurt(1, "spike", false)
	check(hero.half_hearts == hp - 1, "关闭无敌后恢复扣血")
	picker.map_all_btn.pressed.emit()
	check(not map.warp_to_room("A2_18"), "关闭全图时禁止跳关")
	picker.map_all_btn.pressed.emit()
	picker.room_tag_btn.pressed.emit()
	picker.close_picker()
	check(picker.show_room_tag and picker._tag_layer.visible, "调试面板点击按钮开启顶部房号浮标")
	check(picker._tag_btn.text.contains("A1_01"), "浮标应显示当前房间 A1_01")

	game.enter("A2_13")
	game.player.set_physics_process(false)
	await process_frame
	check(picker._tag_btn.text.contains("A2_13"), "切房后浮标应自动更新为 A2_13")

	var thumb = map._thumbs.get("A2_13")
	var level: Dictionary = game.rooms["A2_13"]
	check(thumb is ImageTexture and thumb.get_width() * 16 == level.pxWid
		and thumb.get_height() * 16 == level.pxHei, "M图缩略图应与 A2_13 实际瓦片尺寸一致")

	map.set_open(true)
	await process_frame
	await process_frame

	var center: Vector2 = map._canvas.last_chart.get_center()
	check(map.room_at_point(center) == game.current, "展开地图时居中当前房间")
	check(not map._visited.has("A2_18"), "全图预览不增加探索进度")
	map.set_map_zoom(map.user_zoom * 1.6)
	map.user_pan += Vector2(123, 60)
	map.focus_room(game.current)
	check(map.room_at_point(center) == game.current, "缩放拖动后回到当前房间")
	var target_rect: Rect2 = map._canvas.project(map._rooms["A2_18"].bounds)
	var pt := target_rect.get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = pt
	root.push_input(motion, true)
	await process_frame
	check(map.hovered_room == "A2_18", "悬停 M 图房间应高亮 A2_18")
	check(picker._tag_btn.text.contains("A2_18"), "M 图悬停时顶部应提示目标房 A2_18")

	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = pt
	root.push_input(click, true)
	await process_frame
	check(game.current == "A2_18" and not map.is_open(), "左键点击 M 图房间应立即传送到 A2_18 并关闭地图")
	check(picker._tag_layer.visible and picker._tag_btn.text.contains("A2_18"), "传完后房号浮标应保持显示 A2_18")

	picker.open_picker()
	picker.room_tag_btn.pressed.emit()
	picker.close_picker()
	check(not picker.show_room_tag and not picker._tag_layer.visible, "再次点击按钮应关闭房号浮标")

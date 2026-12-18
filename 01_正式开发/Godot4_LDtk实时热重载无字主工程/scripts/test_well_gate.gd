## @playthrough_test
extends "res://scripts/test_stomach_loop.gd"
## 从隔离的祭坛档开始，各组都实际尝试走过西门。正常拾章和点烛见 test_stomach_loop。
const Store := preload("res://scripts/save_store.gd")
const UPPER := "A2_05:candle_lit:168_88"
const LOWER := "A2_05:candle_lit:424_504"
const OLD := "A2_05:a2_wicks"
var well_slot := "user://qa_well_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]

func result_name() -> String:
	return "WELL_GATE"

func route_sections() -> Array[Callable]:
	return [check_slots]

func check_slots() -> void:
	game._slot_base_override = well_slot
	game.save_enabled = true
	for badge in [[], [BADGE]]:
		for wicks in [[], [UPPER], [LOWER], [UPPER, LOWER], [OLD]]:
			var count: int = 2 if OLD in wicks else wicks.size()
			await try_slot(wicks + badge, {}, count, count == 2 and not badge.is_empty())
	for old_badge in ["A2_13:pelican_badge", GATE_KEY]:
		await try_slot([old_badge, UPPER], {}, 1, false)
		await try_slot([old_badge, OLD], {}, 2, true)
	await try_slot([OLD, "A2_05:a2_lung_passage"], {}, 2, false)
	await try_slot([OLD], {"A3_07": [[0, 0]]}, 2, false)
	await try_slot([OLD], {"A3_01": [[0, 0]]}, 2, true)
	await try_slot([], {"A4_01": [[0, 0]]}, 0, true)
	if not failures:
		await persist_wicks()
	game.save_enabled = false
	Store.clear_save(WORLD, well_slot)

func load_well(records: Array, visited: Dictionary) -> void:
	var state := {"checkpoint_room": "A2_05", "checkpoint_spawn": [416, 400],
		"abilities": {"shrimp": true, "puffer": false, "octopus": false},
		"saved_collected": [], "saved_unlocked_channels": records,
		"visited_cells": visited, "altar_rooms": ["A2_05"], "crt_index": 1}
	check(Store.write_save(WORLD, state, well_slot) == OK, "写测试槽")
	game.load_existing_slot(0)
	await ticks(48)

func try_slot(records: Array, visited: Dictionary, count: int, allowed: bool) -> void:
	await load_well(records, visited)
	var gate: StaticBody2D = game.room.by_kind.Gate[0]
	var label := str(records, " ", visited)
	print("WELL ", label, " lit=", lit_wicks(), " open=", not gate.visible)
	check(lit_wicks() == count and gate.visible != allowed and (gate.collision_layer == 0) == allowed, label)
	check(game.saved_unlocked_channels.size() == records.size(), "加载不补发徽章或改写进度")
	await walk(21.6)
	await walk(11)
	await walk(8, 1)
	await walk(0, 0, 12, 90)
	if allowed:
		if not check(game.current == "A3_01", "进入肺腔 " + label):
			return
		await walk(32)
		await walk(7)
		check(game.current == "A2_05" and hero.position.x > 6 * 16, "能原路回井 " + label)
	else:
		# ANTI_CHEESE: 从南井绕到圣井，即使两烛都亮也不能无章越门。
		await walk(0, 2, 20, 90)
		check(game.current == "A2_05" and hero.position.x > 5 * 16 and hero.position.x < 6 * 16, "挡在井内 " + label)

func persist_wicks() -> void:
	await load_well([], {})
	await light_upper_wick()
	await try_locked_gate()
	await walk(25.65)
	await shoot(Vector2.RIGHT)
	check(lit_wicks() == 2 and game.room.by_kind.Gate[0].visible, "缺章时两烛均可点燃")
	var before: int = game.room.get_instance_id()
	hero._hurt(hero.health_limit, "acid", false)
	await ticks(60)
	check(game.room.get_instance_id() != before and game.current == "A2_05"
			and hero.half_hearts == hero.health_limit and lit_wicks() == 2
			and game.room.by_kind.Gate[0].visible, "死亡重生保留两烛，门仍闭合")
	await walk(32)
	check(game.current == "A2_04", "从东门离开圣井")
	await walk(0)
	check(game.current == "A2_05" and lit_wicks() == 2 and game.room.by_kind.Gate[0].visible, "从东门回访")
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	game.free()
	game = load("res://scenes/main.tscn").instantiate()
	game.source_path = Store.normalize_world(WORLD)
	game.override_path = well_slot
	game.save_enabled = true
	game.title_enabled = false
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	hero = game.player
	await ticks(48)
	check(game.current == "A2_05" and lit_wicks() == 2 and game.room.by_kind.Gate[0].visible, "重启读回双烛仍缺章")

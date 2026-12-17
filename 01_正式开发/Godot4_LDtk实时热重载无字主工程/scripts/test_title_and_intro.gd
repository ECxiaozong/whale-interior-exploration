extends SceneTree
## 标题页 → 三存档槽（旧档迁入 1 号槽 / 新建 / 读取 / 长按删档）→ 《大白鲨》反差开场动画 → 暂停回标题页 端到端回归测试。

const MAIN := preload("res://scenes/main.tscn")
const Store := preload("res://scripts/save_store.gd")
const TitleFX := preload("res://scripts/title_screen_fx.gd")
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/示例/01_14房精选示范大世界/14房精选示范大世界.world"

var game
var sandbox := ""
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	if not ok:
		failed = true
		printerr("TITLE_INTRO_FAIL ", msg)

func send_key(kc: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = kc
	ev.physical_keycode = kc
	ev.pressed = down
	game._input(ev)

func tap_key(kc: Key) -> void:
	send_key(kc, true)
	send_key(kc, false)

func no_visible_text_nodes(node: Node) -> bool:
	for c in node.get_children():
		if c.get_class() in ["La" + "bel", "Rich" + "Text" + "La" + "bel"] and c.visible:
			return false
		if not no_visible_text_nodes(c):
			return false
	return true

func no_pure_black(tex: Texture2D) -> bool:
	var img := tex.get_image()
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			if p.a > 0.5 and p.r < 0.004 and p.g < 0.004 and p.b < 0.004:
				return false
	return true

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var base := OS.get_environment("TMPDIR")
	if base.is_empty():
		base = OS.get_cache_dir()
	sandbox = base.path_join("whale-title-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_absolute(sandbox)
	var base_slot := sandbox.path_join("save.json")
	var norm_world := Store.normalize_world(WORLD)

	# 1. 预置玩家旧版单存档：验证启动后自动归入 1 号槽（Act 3、3 颗心、双灵、5 奇异橘）
	var legacy_state := {
		"checkpoint_room": "A3_01", "checkpoint_spawn": [96.0, 208.0],
		"abilities": {"shrimp": true, "puffer": true, "octopus": false},
		"saved_collected": [], "saved_special_oranges": ["1", "2", "3", "4", "5"],
		"saved_unlocked_channels": [], "visited_cells": {"A3_01": [[0, 0]]},
		"altar_rooms": ["A3_01"], "crt_index": 1,
	}
	check(Store.write_save(norm_world, legacy_state, base_slot) == OK, "写入旧版单存档")

	game = MAIN.instantiate()
	game.source_path = norm_world
	game.override_path = base_slot
	game.save_enabled = true
	game.title_enabled = true
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	for _i in 3:
		await physics_frame

	var ts = game.title_screen
	check(ts.visible and ts.phase == TitleFX.Phase.TITLE, "启动默认进入开始页面")
	check(not game.player.is_physics_processing() and not game.hud.visible, "开始页面冻结主角控制并隐藏 HUD")
	check(no_visible_text_nodes(game), "开始页面严格零可见文字控件")
	check(no_pure_black(ts._stage._crest_tex) and no_pure_black(ts._stage._whale_open_tex), "巨鲸像素贴图零 #000000 死黑像素")

	# 2. 进入存档选择层：1 号槽自动显示旧档，2/3 号槽为空
	tap_key(KEY_SPACE)
	check(ts.phase == TitleFX.Phase.SLOTS and ts.slot_sel == 0, "按空格切入存档槽并默认高亮 1 号有档槽")
	check(bool(ts.slots[0].exists) and int(ts.slots[0].act) == 3 and int(ts.slots[0].hearts) == 3
		and int(ts.slots[0].special_count) == 5 and not bool(ts.slots[1].exists) and not bool(ts.slots[2].exists),
		"1 号槽准确提取旧档幕次/心数/橘子数，2/3 号槽为空")

	# 3. 切到 2 号空槽新建存档 -> 无缝触发《大白鲨》反差开场动画 -> 演完摔落 A1_01
	tap_key(KEY_D)
	check(ts.slot_sel == 1, "切换到 2 号空存档槽")
	tap_key(KEY_SPACE)
	check(ts.phase == TitleFX.Phase.INTRO, "空存档槽无缝进入开场动画")
	for step_dt in [3.2, 1.6, 2.5, 2.2, 2.5]:
		ts._process(step_dt)
	check(ts.phase == TitleFX.Phase.WAKEUP and game.current == "A1_01", "巨口吞入后切入 A1_01 摔落苏醒")
	for _w in 12:
		ts._process(0.1)
	check(ts.phase == TitleFX.Phase.HIDDEN and not ts.visible and game.player.is_physics_processing() and game.hud.visible,
		"摔落苏醒完毕交还主角控制权并显示极简 HUD")
	check(Store.slot_summary(norm_world, 1, base_slot).exists, "新建存档立即在 2 号槽独立落盘")

	# 4. 游戏中 ESC 打开暂停菜单 -> 按 H 返回标题页 -> 读 1 号旧档直达 A3_01
	var esc := InputEventAction.new()
	esc.action = "pause_game"
	esc.pressed = true
	game._input(esc)
	check(game.pause_menu.is_open() and game.pause_menu.has_title_row(), "暂停菜单开启并含回标题页项")
	tap_key(KEY_H)
	check(not paused and ts.phase == TitleFX.Phase.TITLE, "从暂停菜单平滑返回开始页面")
	tap_key(KEY_SPACE)
	check(bool(ts.slots[0].exists) and bool(ts.slots[1].exists), "1 号与 2 号槽同时独立存在")
	tap_key(KEY_E)
	check(ts.phase == TitleFX.Phase.HIDDEN and game.current == "A3_01"
		and game.player.shrimp_unlocked and game.player.puffer_unlocked, "读取已有存档跳过开场直达祭坛并恢复能力")

	# 5. 返回存档页长按 R 删除 2 号槽（不影响 1 号槽），并在 3 号槽验证双击跳过开场动画
	game.return_to_title()
	tap_key(KEY_SPACE)
	tap_key(KEY_D)
	send_key(KEY_R, true)
	ts._process(0.9)
	send_key(KEY_R, false)
	check(not bool(ts.slots[1].exists) and bool(ts.slots[0].exists), "长按 R 仅清空选中槽，不误伤其他存档槽")
	tap_key(KEY_D)
	tap_key(KEY_SPACE)
	check(ts.phase == TitleFX.Phase.INTRO, "3 号空槽进入开场动画")
	tap_key(KEY_SPACE)
	check(ts.phase == TitleFX.Phase.INTRO and ts.skip_prompt_left > 0.5, "首次按键弹出无字跳过提示而不误跳")
	tap_key(KEY_SPACE)
	check(ts.phase == TitleFX.Phase.WAKEUP and game.current == "A1_01", "二次按键立即跳过开场动画落入 A1_01")

	for f in DirAccess.get_files_at(sandbox):
		DirAccess.remove_absolute(sandbox.path_join(f))
	DirAccess.remove_absolute(sandbox)
	game.free()
	root.get_node("AudioManager").stop_all()
	var drain_until := Time.get_ticks_msec() + 300
	await create_timer(0.2, true, false, true).timeout
	while Time.get_ticks_msec() < drain_until:
		await process_frame
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "退出后零孤儿节点泄露")
	if not failed:
		print("TITLE_AND_INTRO_PASS")
	quit(1 if failed else 0)

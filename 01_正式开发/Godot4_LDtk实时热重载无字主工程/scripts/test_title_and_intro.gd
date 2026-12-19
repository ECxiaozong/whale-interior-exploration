extends SceneTree
## 标题页 → 三存档槽（旧档迁入 1 号槽 / 新建 / 读取 / 长按删档）→ 深海下沉与吞没 → 暂停回标题页 端到端回归测试。

const MAIN := preload("res://scenes/main.tscn")
const Store := preload("res://scripts/save_store.gd")
const TitleFX := preload("res://scripts/title_screen_fx.gd")
const Ocean := TitleFX.OceanStage
const WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"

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

func check_live_whale(rig: TitleFX.OceanStage.Whale3DPixelRig, grid: Vector2i, zoom: int) -> void:
	check(rig.mode == rig.LIVING and rig.viewport.size == grid and not rig.viewport.disable_3d
		and rig.sprite.texture == rig.viewport.get_texture() and rig.sprite.scale == Vector2.ONE*zoom
		and rig.get_node("WhalePass/BodyMesh").mesh.get_surface_count() > 0, "活体巨鲸实时三维通道")
	if grid == Vector2i(512,288):
		var arrays := rig._model.mesh.surface_get_arrays(0)
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var marks: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var rows := [0,0,0,0]
		for i in uv.size():
			if is_equal_approx(uv[i].y,1.0):
				var row := (2 if marks[i].b > 0.5 else 0) + (1 if points[i].z > 0 else 0)
				rows[row] += 1
		# Four vertices per tooth, counted separately on each half-jaw.
		for count in rows:
			check(count >= 15*4 and count <= 20*4, "每侧每颌 15 至 20 颗牙")
	# The dummy renderer has no framebuffer. Run this test with a display
	# as well to verify both the packed texture and the resolved pixel pass.
	if DisplayServer.get_name() == "headless":
		return
	var ts = game.title_screen
	var running: bool = ts.is_processing()
	ts.set_process(false)
	var plate := SubViewport.new()
	plate.size = grid
	plate.disable_3d = true
	plate.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	plate.transparent_bg = true
	root.add_child(plate)
	var sample := Sprite2D.new()
	sample.texture = rig.sprite.texture
	sample.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sample.material = rig.sprite.material
	sample.centered = false
	plate.add_child(sample)
	for i in 3:
		await RenderingServer.frame_post_draw
	for tex in [rig.viewport.get_texture(),plate.get_texture()]:
		var img: Image = tex.get_image()
		check(img != null and not img.is_empty() and img.get_used_rect().get_area() > grid.x*grid.y/5
			and no_pure_black(tex), "远近巨鲸渲染非空且无纯黑")
	var resolved := plate.get_texture().get_image()
	if resolved == null or resolved.is_empty():
		plate.free()
		ts.set_process(running)
		return
	var palette := {}
	for y in grid.y:
		for x in grid.x:
			var c := resolved.get_pixel(x,y)
			if c.a > 0.5:
				palette[c.to_rgba32()] = palette.get(c.to_rgba32(),0) + 1
	check(palette.size() >= 2 and palette.size() <= 9, "活体色阶数量 %d" % palette.size())
	if grid == Vector2i(512, 288):
		var pupil: int = palette.get(Color("#911824").to_rgba32(),0)
		var enamel: int = palette.get(Color("#8ea0b8").to_rgba32(),0)
		check(pupil >= 1 and pupil <= 8 and enamel >= 60, "针尖红瞳与细牙像素 %d / %d" % [pupil,enamel])
		var center := Vector2i(TitleFX.OceanStage.GULLET)
		check(rig.turn > 0.98 and resolved.get_pixelv(center) == Color("#122036"),
			"卷身张口且吸力中心落在深喉")
	plate.free()
	ts.set_process(running)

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
	check(no_visible_text_nodes(game), "标题菜单独立绘制，不向关卡挂载文字控件")
	check(ts.get_index() > game.picture.get_index() and ts.get_index() < game.get_node("CRTRect").get_index(),
		"标题和演出进入 CRT 采样")
	var hero: CharacterBody2D = game.player
	var body: AnimatedSprite2D = game.player.body_sprite
	var body_scale: Vector2 = ts._stage._body_scale
	var body_mask: int = ts._stage._body_mask
	var aura := hero.get_node("Visual/HeroGlowAura") as Sprite2D
	var world := game.get_node("Source/World") as Node2D
	check(ts._stage.get_parent() == world and ts._stage.scale == Vector2.ONE
		and ts._stage.player == hero and hero == world.get_node("Player"), "世界舞台共用真实主角")
	check(game.camera == ts._stage.camera and game.camera.zoom == Vector2(2, 2)
		and game.source.size == Vector2i(1024, 576), "真实单屏相机")
	check(not game.room.visible and game.room.process_mode == Node.PROCESS_MODE_DISABLED
		and hero.visible and hero.position.y == Ocean.cliff_y(hero.position.x) and hero.position.x > Ocean.CLIFF.x
		and body.animation == &"idle" and body.flip_h and not ts._art.visible, "标题暂停正式房间，河马面向左侧崖边")
	check(Ocean.SWIM.get_size() == Vector2(224,56), "重导四帧俯潜图")
	check(game.picture.material.shader == game.SHADERS[0] and game.crt_mat.get_shader_parameter("source_rows") == 288.0,
		"标题沿用第一幕光照与扫描线")
	for tex in [TitleFX.CREST, TitleFX.SHRINE, TitleFX.BAR, TitleFX.OceanStage.SWIM]:
		check(no_pure_black(tex), "海底画面零纯黑 " + tex.resource_path)
	check(TitleFX.INTRO_DURATION + TitleFX.WAKEUP_DURATION <= 13.0
		and TitleFX.INTRO_DURATION + TitleFX.WAKEUP_DURATION >= 11.0, "开场总时长")

	var rig: Ocean.Whale3DPixelRig = ts._stage._distant
	await check_live_whale(rig, Vector2i(152,96), 1)
	var shell := rig._model.mesh
	rig.mode = rig.WRAITH
	rig.gape = 1
	rig.apply_pose()
	check(rig._skeleton.visible and rig._model.mesh != shell and rig._ink.get_shader_parameter("wraith")
		and rig._skeleton.get_node("CraniumAndSpine").mesh.get_surface_count() == 1
		and rig._jaw.get_node("Mandible").mesh.get_surface_count() == 1
		and is_equal_approx(rig._jaw.rotation.z, deg_to_rad(52)), "红骨鲸独立外壳、骨架和下颌联动")
	rig.mode = rig.LIVING
	rig.gape = 0
	rig.apply_pose()
	check(not rig._skeleton.visible and rig._model.mesh == shell and not rig._ink.get_shader_parameter("wraith"),
		"切回活体仍沿用原网格")
	check(ts.menu.selected == 1 and ts.menu.enabled(0), "有旧档时默认继续，可另建空档")
	tap_key(KEY_DOWN)
	tap_key(KEY_SPACE)
	var gallery = ts.menu.gallery
	check(gallery.active and gallery.unlocked == 3, "画廊按旧档幕次解锁")
	tap_key(KEY_SPACE)
	check(gallery.enlarged, "大图预览")
	tap_key(KEY_ESCAPE)
	tap_key(KEY_RIGHT)
	check(gallery.collected.size() == 5 and gallery.ids.size() > 5, "首槽橘子来自旧存档和正式图鉴")
	tap_key(KEY_SPACE)
	check(gallery.slot == 1 and gallery.collected.is_empty(), "空槽不串档")
	tap_key(KEY_RIGHT)
	var audio = root.get_node("AudioManager")
	check(gallery.tracks.size() == 9, "原声曲目")
	tap_key(KEY_DOWN)
	tap_key(KEY_SPACE)
	check(audio.current_track == "08_pelican", "选曲")
	tap_key(KEY_SPACE)
	check(audio.music.stream_paused, "暂停")
	tap_key(KEY_ESCAPE)
	check(audio.current_track == "07_sky_garden" and not audio.music.stream_paused, "恢复标题音乐")
	tap_key(KEY_DOWN)
	tap_key(KEY_SPACE)
	check(ts.menu.settings, "从标题进入设置")
	tap_key(KEY_LEFT)
	check(is_equal_approx(audio.bgm_volume, 0.9), "降低背景音乐音量")
	tap_key(KEY_RIGHT)
	tap_key(KEY_DOWN)
	tap_key(KEY_LEFT)
	check(is_equal_approx(audio.sfx_volume, 0.9), "降低音效音量")
	tap_key(KEY_RIGHT)
	tap_key(KEY_DOWN)
	tap_key(KEY_DOWN)
	tap_key(KEY_SPACE)
	tap_key(KEY_ENTER)
	tap_key(KEY_D)
	check(ts.menu.controls.capture and ts.menu.controls.conflict, "冲突键不能覆盖原绑定")
	tap_key(KEY_B)
	var probe := InputEventKey.new()
	probe.physical_keycode = KEY_B
	check(InputMap.event_is_action(probe,"wr_left"), "绑定到真实移动动作")
	tap_key(KEY_ESCAPE)
	tap_key(KEY_DOWN)
	tap_key(KEY_RIGHT)
	check(ts.menu.english, "语言切换")
	var menu_saved := ConfigFile.new()
	check(menu_saved.load(ts.menu.prefs) == OK and menu_saved.get_value("menu","language") == "en"
		and menu_saved.get_value("menu","keys")[0] == KEY_B, "语言和键位落盘")
	tap_key(KEY_LEFT)
	tap_key(KEY_UP)
	tap_key(KEY_SPACE)
	tap_key(KEY_UP)
	tap_key(KEY_ENTER)
	check(not InputMap.event_is_action(probe,"wr_left"), "恢复默认键")
	tap_key(KEY_ESCAPE)
	tap_key(KEY_ESCAPE)
	check(not ts.menu.settings and ts.menu.selected == 3, "离开设置后焦点保留")
	tap_key(KEY_UP)
	tap_key(KEY_UP)
	# 2. 进入存档选择层：1 号槽自动显示旧档，2/3 号槽为空
	tap_key(KEY_SPACE)
	check(ts._stage.dive == 0.0, "选档只显示祭龛内的角色")
	check(ts.phase == TitleFX.Phase.SLOTS and ts.slot_sel == 0, "按空格切入存档槽并默认高亮 1 号有档槽")
	check(bool(ts.slots[0].exists) and int(ts.slots[0].act) == 3 and int(ts.slots[0].hearts) == 3
		and int(ts.slots[0].special_count) == 5 and not bool(ts.slots[1].exists) and not bool(ts.slots[2].exists),
		"1 号槽准确提取旧档幕次/心数/橘子数，2/3 号槽为空")

	# 3. 继续不能误开新档，新游戏不能覆盖旧进度。
	ts._activate_slot(1)
	check(ts.phase == TitleFX.Phase.SLOTS and not ts.new_slot, "继续忽略空槽")
	tap_key(KEY_ESCAPE)
	tap_key(KEY_UP)
	tap_key(KEY_SPACE)
	ts._activate_slot(0)
	check(ts.phase == TitleFX.Phase.SLOTS and ts.new_slot, "新游戏忽略已占用的槽")
	check(ts.slot_sel == 1, "切换到 2 号空存档槽")
	tap_key(KEY_SPACE)
	check(ts.phase == TitleFX.Phase.INTRO, "空存档槽无缝进入开场动画")
	check(hero == game.player and hero.visible and not hero.is_physics_processing()
		and not hero.has_node("DiveRibbon") and ts._stage.hero_light == game.room.atmosphere._hero_light,
		"共用随身光且无额外飘带")
	var cliff_start := hero.position
	ts._process(1.1)
	check(hero.position.x < cliff_start.x and hero.position.y == Ocean.cliff_y(hero.position.x)
		and body.animation == &"walk" and body.flip_h and ts._stage.orange_pos.x < hero.position.x, "崖顶向左追橘")
	ts._process(0.85)
	check(ts._fired_cues.has("jump") and hero.position.x < Ocean.CLIFF.x and hero.velocity.y < 0
		and hero.position.y < Ocean.CLIFF.y and body.animation == &"jump_fall_land"
		and ts._stage.orange_pos.x < hero.position.x and ts._stage.orange_pos.y < hero.position.y, "从右崖起跳扑向左上橘子")
	ts._process(0.85)
	check(hero.velocity.y > 0 and hero.position.y < Ocean.SURFACE_Y and ts._fired_cues.has("fruit")
		and ts._stage.orange_pos.y > Ocean.SURFACE_Y and body.sprite_frames == hero.BASE, "橘子先落海")
	ts._process(0.35)
	check(ts._fired_cues.has("submerge") and hero.position.y > Ocean.SURFACE_Y
		and hero.velocity.y > 0 and not ts._stage._breath.is_empty(), "河马落水与气泡")
	for i in 4:
		var frame := body.sprite_frames.get_frame_texture(body.animation,i) as AtlasTexture
		check(frame.atlas == Ocean.SWIM and frame.region == Rect2(i*56,0,56,56), "俯潜帧裁切 %d" % i)
	ts._process(1.65)
	check(hero.position.y > Ocean.SURFACE_Y+100 and ts._stage.orange_pos.y > hero.position.y and not aura.visible
		and not body.flip_v and body.rotation == 0 and body.scale == Vector2.ONE
		and body.light_mask == 0 and ts._stage.hero_light.energy < 0.2, "不翻转俯潜帧，追橘入深海")
	var start := hero.position
	Input.action_press("wr_right")
	Input.action_press("wr_jump")
	ts._process(0.05)
	check(hero.position.y < start.y and hero.velocity.y < 0 and ts._stage._kick_left > 0
		and hero.get_node("Visual").rotation == 0, "正交踢水上浮")
	Input.action_release("wr_jump")
	ts._process(0.95)
	check(hero.position.x > start.x + 26 and hero.velocity.y > 30 and game.player.body_sprite.flip_h, "右划与恢复下沉")
	tap_key(KEY_SPACE)
	tap_key(KEY_Z)
	check(ts.skip_prompt_left == 0 and ts.phase == TitleFX.Phase.INTRO, "游泳不会触发跳过")
	Input.action_release("wr_right")
	Input.action_press("wr_left")
	var right_x := hero.position.x
	ts._process(0.75)
	check(hero.position.x < right_x - 10 and not game.player.body_sprite.flip_h, "左划换向")
	Input.action_release("wr_left")
	Input.action_press("wr_right")
	ts._process(1.90)
	check(ts._fired_cues.has(4.82) and ts._fired_cues.has(5.30) and ts._fired_cues.has(7.60), "渐快半音二连低频")
	check(ts._stage.throat.x < 175 and ts._stage.gape > 0.98 and game.camera.position.y > 435
		and ts._stage._whale.roll <= -20.0,
		"相机向下跟随，巨鲸从左下方仰冲张口")
	check(game.crt_mat.get_shader_parameter("source_rows") == 288.0 and game.picture.material.shader == game.SHADERS[0],
		"深潜一直保持真实 CRT 和焦散")
	await check_live_whale(ts._stage._whale, Vector2i(512, 288), 1)
	check(ts._stage._whale.z_index < hero.z_index and ts._stage._whale.gape > 0.98
		and ts._stage._whale.position.distance_to(ts._stage.throat-TitleFX.OceanStage.GULLET_OFFSET)<1.0,
		"吸入时玩家在巨鲸前方，喉口与吸力中心对齐")
	var before_pull := hero.position.x
	var jaw_start: Vector2 = ts._stage._whale.position
	Input.action_press("wr_jump")
	ts._process(0.90)
	check(hero.position.x < before_pull - 65 and hero.velocity.x < -45 and ts._fired_cues.has("inhale")
		and ts._fired_cues.has("roar") and ts._stage._orange.modulate.a < 0.15
		and ts._stage.orange_pos.distance_to(ts._stage.throat)<10, "逆流持续向右划仍被吞入")
	var surge: Vector2 = ts._stage._whale.position - jaw_start
	check(surge.x >= 36 and surge.x <= 44 and surge.y < 0 and game.camera.zoom.is_equal_approx(Vector2(2.24, 2.24)),
		"鲸头向右上仰冲，镜头同步推进")
	check(not ts._stage.hero_light.enabled and not aura.visible and ts._stage._whale.light_mask == 0
		and hero.get_node("Visual").rotation == 0 and is_zero_approx(ts._stage._fade.color.a), "硬切前零渐暗且无喉内补光")
	ts._process(0.75)
	check(ts._fired_cues.has("swallow") and hero.position.distance_to(ts._stage.throat) < 10, "真实主角抵达咽喉")
	ts._process(0.20)
	check(ts._fired_cues.has("hard_cut") and is_equal_approx(ts._stage._fade.color.a, 1.0), "咬合瞬间一帧硬切黑屏死寂")
	Input.action_release("wr_right")
	Input.action_release("wr_jump")
	ts._process(0.80)
	check(not world.has_node("PrologueSeaStage") and not hero.has_node("DiveRibbon") and game.room.visible
		and game.room.can_process() and hero == game.player, "苏醒时移除舞台并恢复房间")
	check(ts.phase == TitleFX.Phase.WAKEUP and game.current == "A1_01", "巨口吞入后切入 A1_01 摔落苏醒")
	check(not game.player.is_physics_processing() and game.player.get_node("Visual").position.y < 0,
		"落地前冻结输入")
	check(game.camera.zoom == Vector2(2, 2) and body.scale == body_scale and body.light_mask == body_mask
		and body.sprite_frames == game.player.BASE and aura.visible, "苏醒还原倍率、帧表和光照")
	ts._process(0.47)
	check(game.player.test_move(game.player.global_transform, Vector2.DOWN), "苏醒落地时脚底接触地面")
	check(game.player.get_node("Visual").scale.y < 0.8, "落地挤压")
	for _w in 9:
		ts._process(0.1)
	check(ts.phase == TitleFX.Phase.HIDDEN and not ts.visible and game.player.is_physics_processing() and game.hud.visible,
		"摔落苏醒完毕交还主角控制权并显示极简 HUD")
	check(game.player.get_node("Visual").transform.is_equal_approx(Transform2D.IDENTITY)
		and game.crt_mat.get_shader_parameter("source_rows") == 288.0, "恢复游戏变换与扫描线")
	check(Store.slot_summary(norm_world, 1, base_slot).exists, "新建存档立即在 2 号槽独立落盘")

	var saved := Store.read_save(norm_world, Store.slot_path(norm_world, 1, base_slot))
	check(saved.get("checkpoint_room") == "A1_01" and saved.get("altar_rooms") == [], "新档不登记虚假祭坛")
	check(hero.position.distance_to(Vector2(264, 208)) < 1 and game.player.room_spawn == game.room.spawns.start
		and game.room.by_kind.has("AnglerLure") and hero.get_node("Visual").modulate == Color.WHITE, "正式桥面出生点与吊灯")

	# 4. 游戏中 ESC 打开暂停菜单 -> 按 H 返回标题页 -> 读 1 号旧档直达 A3_01
	var esc := InputEventAction.new()
	esc.action = "pause_game"
	esc.pressed = true
	game._input(esc)
	check(game.pause_menu.is_open() and game.pause_menu.has_title_row(), "暂停菜单开启并含回标题页项")
	var here := hero.position
	var current_room = game.room
	var current_track: String = audio.current_track
	tap_key(KEY_DOWN)
	tap_key(KEY_DOWN)
	tap_key(KEY_ENTER)
	check(paused and game.pause_menu.in_settings and ts.menu.settings and not ts.visible, "暂停进入设置而不激活首页")
	tap_key(KEY_LEFT)
	check(is_equal_approx(audio.bgm_volume,0.9), "暂停时调音")
	tap_key(KEY_RIGHT)
	for i in 3:
		tap_key(KEY_DOWN)
	tap_key(KEY_ENTER)
	tap_key(KEY_ENTER)
	tap_key(KEY_ESCAPE)
	check(paused and ts.menu.controls.active and not ts.menu.controls.capture, "Esc 只取消按键录入")
	tap_key(KEY_ENTER)
	tap_key(KEY_H)
	check(ts.menu.controls.conflict and not ts.visible, "录入时 H 不返回首页")
	tap_key(KEY_B)
	check(InputMap.event_is_action(probe,"wr_left"), "暂停修改操作生效")
	tap_key(KEY_UP)
	tap_key(KEY_ENTER)
	tap_key(KEY_ESCAPE)
	check(paused and ts.menu.settings and not ts.menu.controls.active, "从改键返回暂停设置")
	tap_key(KEY_DOWN)
	tap_key(KEY_ENTER)
	check(ts.menu.english, "暂停切换语言")
	tap_key(KEY_ESCAPE)
	check(paused and not game.pause_menu.in_settings and ts.menu.get_parent() == ts and game.pause_menu.selected == 2, "回到暂停设置入口")
	await process_frame
	check(game.room == current_room and hero.position == here and audio.current_track == current_track and game.active_slot == 1, "房间、位置、音乐和存档槽不变")
	tap_key(KEY_ESCAPE)
	check(not paused and not game.pause_menu.visible and game.room == current_room and hero.position == here, "原地恢复")
	game._input(esc)
	tap_key(KEY_H)
	check(not paused and ts.phase == TitleFX.Phase.TITLE and ts.menu.english, "返回开始页面沿用暂停时选择的语言")
	tap_key(KEY_SPACE)
	check(bool(ts.slots[0].exists) and bool(ts.slots[1].exists), "1 号与 2 号槽同时独立存在")
	tap_key(KEY_E)
	check(ts.phase == TitleFX.Phase.HIDDEN and game.current == "A3_01"
		and game.player.shrimp_unlocked and game.player.puffer_unlocked, "读取已有存档跳过开场直达祭坛并恢复能力")

	# 5. 返回存档页长按 R 删除 2 号槽（不影响 1 号槽），并在 3 号槽验证双击跳过开场动画
	game.cycle_zoom()
	var gameplay_zoom: Vector2 = game.camera.zoom
	game.return_to_title()
	tap_key(KEY_SPACE)
	send_key(KEY_R, true)
	ts._process(0.5)
	tap_key(KEY_D)
	ts._process(0.9)
	send_key(KEY_R, false)
	check(ts.slots[0].exists and ts.slots[1].exists, "删档长按不能跨槽")
	send_key(KEY_R, true)
	ts._process(0.9)
	send_key(KEY_R, false)
	check(not bool(ts.slots[1].exists) and bool(ts.slots[0].exists), "长按 R 仅清空选中槽，不误伤其他存档槽")
	tap_key(KEY_ESCAPE)
	tap_key(KEY_UP)
	tap_key(KEY_SPACE)
	tap_key(KEY_D)
	tap_key(KEY_SPACE)
	check(ts.phase == TitleFX.Phase.INTRO and game.active_slot == 2, "3 号空槽进入开场动画")
	# Maximum kick cadence must still lead around the forehead and under the lip.
	Input.action_press("wr_left")
	for i in 18:
		Input.action_press("wr_jump")
		ts._process(0.04)
		Input.action_release("wr_jump")
		ts._process(0.46)
		if ts.intro_t >= 8.5:
			var relative: Vector2 = hero.position - ts._stage.throat
			check(relative.x >= 140 and relative.y < -25, "连续踢水时先绕过鲸额")
	Input.action_release("wr_left")
	ts._process(0.42)
	check(absf(hero.position.y - ts._stage.throat.y) < 10 and hero.position.x > ts._stage.throat.x,
		"从高处被吸至尖牙下方再进入喉口")
	tap_key(KEY_ESCAPE)
	check(ts.phase == TitleFX.Phase.INTRO and ts.skip_prompt_left > 0.5, "首次按键弹出无字跳过提示而不误跳")
	tap_key(KEY_ESCAPE)
	check(ts.phase == TitleFX.Phase.WAKEUP and game.current == "A1_01", "二次按键立即跳过开场动画落入 A1_01")
	check(game.camera.zoom == gameplay_zoom and aura.visible and body.scale == body_scale, "吞没中跳过还原自选倍率")
	ts._process(1.2)
	check(game.camera.zoom == gameplay_zoom and not ts.at_sea(), "交还操作后保留自选倍率")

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

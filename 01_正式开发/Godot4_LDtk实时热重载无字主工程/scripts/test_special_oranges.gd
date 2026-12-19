extends SceneTree
## 验收：2 整心起步、红橘子满血保留且受伤回 0.5 心、编号超过12的奇异橘独立收集、奖励、陈列和存档恢复。

const MAIN := preload("res://scenes/main.tscn")
const Notice := preload("res://scripts/orange_notice.gd")
const SpecialArt := preload("res://scripts/special_orange_art.gd")
const SaveStore := preload("res://scripts/save_store.gd")
const FLOOR_Y := 144.0
const VARIANTS := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 33]

var game
var hero
var failures := 0
var slot := ""

func _initialize() -> void:
	slot = "user://special_oranges_test_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("SPECIAL_ORANGES_FAIL ", message)

func entity(kind: String, iid: String, x: int, y: int, fields: Dictionary) -> Dictionary:
	var items := []
	for key in fields:
		items.append({"__identifier": key, "__value": fields[key]})
	return {"__identifier": kind, "iid": iid, "px": [x, y], "width": 16, "height": 16, "fieldInstances": items}

func level(entities: Array) -> Dictionary:
	var grid := []
	grid.resize(32 * 18)
	grid.fill(0)
	for x in 32:
		grid[9 * 32 + x] = 1
	return {
		"identifier": "S01", "pxWid": 512, "pxHei": 288, "worldX": 0, "worldY": 0,
		"fieldInstances": [
			{"__identifier": "act", "__value": 1},
			{"__identifier": "bgm_track", "__value": "act1_mouth"},
			{"__identifier": "shader_id", "__value": 1},
			{"__identifier": "mirror_y", "__value": -1},
			{"__identifier": "camera_mode", "__value": "lock"}
		],
		"layerInstances": [
			{"__identifier": "Terrain", "__cWid": 32, "__cHei": 18, "intGridCsv": grid},
			{"__identifier": "Fluids", "__cWid": 32, "__cHei": 18, "intGridCsv": []},
			{"__identifier": "Entities", "entityInstances": entities}
		]
	}

func make_world() -> Dictionary:
	var ents := [
		entity("Spawn", "sp", 32, 128, {"spawn_id": "start"}),
		entity("Altar", "altar", 64, 128, {"ability": "", "act": 1}),
		entity("Orange", "red_1", 96, 128, {"orange_id": "red_1"})
	]
	for i in VARIANTS.size():
		var variant: int = VARIANTS[i]
		ents.append(entity("SpecialOrange", "sp_%02d" % variant, 128 + i * 22, 128, {
			"orange_id": "special_%02d" % variant,
			"variant": variant
		}))
	return {"S01": level(ents)}

func start_game() -> void:
	game = MAIN.instantiate()
	game.override_path = slot
	game.save_enabled = true
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)
	game.watcher.path = "user://special_oranges_world.world"
	game._load_world(make_world())
	hero = game.player
	game.orange_notice.enabled = true

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func verify_art() -> void:
	const Loader := preload("res://scripts/tiled_world_loader.gd")
	var path := ProjectSettings.globalize_path("res://../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world").simplify_path()
	var loader := Loader.new()
	var index := Loader.parse_index(FileAccess.get_file_as_bytes(path))
	var rooms := loader.assemble_rooms(index, loader.read_dependencies(index, path))
	check(not rooms.is_empty(), "需从正式世界读取奇异橘子")
	var silhouettes := {}
	var ids := {}
	var keys := {}
	var counts := {}
	for rid in rooms:
		var act: int = Loader.fields(rooms[rid].fieldInstances).act
		counts.get_or_add(act, 0)
		for layer in rooms[rid].layerInstances:
			for item in layer.get("entityInstances", []):
				if item.__identifier != "SpecialOrange":
					continue
				var fields := Loader.fields(item.fieldInstances)
				var v := int(fields.variant)
				var key := str(fields.get("orange_id", ""))
				check(not key.is_empty() and not keys.has(key), "%s 的奇异橘子标识缺失或重复 %s" % [rid, key])
				keys[key] = true
				check(v > 0 and not ids.has(v), "%s 的奇异橘子编号 #%d 必须全图唯一" % [rid, v])
				ids[v] = true
				check(Notice.Lore.ENTRIES.has(v), "#%d 缺少拾取小记" % v)
				for english in [false, true]:
					var caption := Notice.Lore.caption(v, english)
					for j in 2:
						var line: String = caption[j]
						var font := Notice.text_font(line, Notice.TITLE_SIZE if j == 0 else Notice.BODY_SIZE)
						var width := font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,Notice.TITLE_SIZE if j == 0 else Notice.BODY_SIZE).x
						check(width > 0 and width <= 298, "#%d 拾取页文字空白或越界 %s" % [v,line])
						for ch in line:
							check(Notice.FONT.has_char(ch.unicode_at(0)) or Notice.WICK_FONT.has_char(ch.unicode_at(0)), "拾取页缺字 %s" % ch)
				counts[act] += 1
				var img := SpecialArt.texture_for(v).get_image()
				check(img.get_size() == Vector2i(16, 16), "奇异橘子 #%d 尺寸须为 16x16" % v)
				# 忽略颜色，防止同一种剪影仅换色后反复出现。
				var mask := ""
				for y in 16:
					for x in 16:
						mask += "1" if img.get_pixel(x, y).a > 0.0 else "0"
				check(not silhouettes.has(mask), "奇异橘子 #%d 与 #%d 轮廓重复" % [v, silhouettes.get(mask, 0)])
				silhouettes[mask] = v
	check(not ids.is_empty(), "正式世界缺少奇异橘子")
	print("SPECIAL_ORANGE_CENSUS ", counts, " unique=", silhouettes.size())
	var sigs := {}
	for v in VARIANTS + [1000003]:
		var digest := SpecialArt.texture_for(v).get_image().get_data().hex_encode()
		check(not sigs.has(digest), "奇异橘子 #%d 像素造型与其他重复" % v)
		sigs[digest] = true

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	verify_art()
	start_game()
	# 1. 初始 2 整心（4 半心）
	check(hero.health_limit == 4 and hero.half_hearts == 4, "初始应为 2 整心（4 半心）实际 %d/%d" % [hero.half_hearts, hero.health_limit])
	# 2. 需主动按 E 才吃普通红橘子（且满血也能吃，不会一走近就误触发）
	var red: Area2D = game.room.entities["red_1"]
	hero._respawn_at(red.position + Vector2.DOWN * 8)
	await ticks(3)
	check(red.visible and not game.temp_collected.has("red_1") and hero.half_hearts == 4, "贴近普通红橘子不按 E 不应消耗")
	# 3. 受伤后按 E 吃普通红橘子回 0.5 心（+1 半心）
	hero._set_health(2)
	hero._respawn_at(red.position + Vector2.DOWN * 8)
	await ticks(3)
	check(hero.try_eat_orange(), "受伤后靠近按 E 应成功吃掉红橘子")
	await ticks(2)
	check(not red.visible and game.temp_collected.has("red_1") and hero.half_hearts == 3, "受伤吃红橘子应恰好回半心 2->3，实际 %d" % hero.half_hearts)
	check(not game.orange_notice.visible and not paused, "普通橘子不应弹出收藏页")
	# 4. 靠近祭坛按 E 建档与回满血
	var altar: Area2D = game.room.entities["altar"]
	hero._respawn_at(altar.position + Vector2.DOWN * 8)
	await ticks(3)
	check(hero.half_hearts == 3, "未按 E 不应自动在祭坛回血")
	check(hero.try_interact_altar(), "靠近祭坛按 E 触发回满血与存档")
	await ticks(3)
	check(hero.half_hearts == 4, "祭坛回满血")
	# 5. 逐一收集 1..16 与 33 号奇异橘子：残血立满 + 每 4 枚永久 +1 心 + 虚影残留 + 死亡不丢失
	for i in range(1, VARIANTS.size() + 1):
		var variant: int = VARIANTS[i - 1]
		hero._set_health(1)
		var sp: Area2D = game.room.entities["sp_%02d" % variant]
		hero._respawn_at(sp.position + Vector2.DOWN * 8)
		await ticks(3)
		var expected_limit := mini(hero.MAX_HEALTH_LIMIT, 4 + int(i / 4) * 2)
		check(game.saved_special_oranges.has(str(variant)), "收集编号 #%d 不得被折到 #12" % variant)
		var art := sp.get_node_or_null("Art") as Sprite2D
		var glow := sp.get_node_or_null("Glow") as Sprite2D
		check(hero.health_limit == expected_limit and hero.half_hearts == expected_limit,
			"第 %d 枚奇异橘子后血量应满 %d/%d，实际 %d/%d" % [i, expected_limit, expected_limit, hero.half_hearts, hero.health_limit])
		check(game.hud.special_count == i and sp.collision_layer == 0
			and art != null and art.modulate.a < 0.35 and (glow == null or not glow.visible),
			"第 %d 枚奇异橘子虚影与 HUD 计数同步异常" % i)
		var page = game.orange_notice
		check(paused and page.visible and page.current == variant and page.count == i, "应暂停并展示第 %d 枚真实拾取" % i)
		check(page.gained == (i <= 16 and i % 4 == 0) and page.capped == (i > 16), "加心及封顶提示异常 %d" % i)
		await create_timer(Notice.FILLED + 0.1).timeout
		var confirm := InputEventKey.new()
		confirm.keycode = KEY_E if i % 2 else KEY_ENTER
		confirm.pressed = true
		root.push_input(confirm)
		check(not paused and not page.visible, "确认后恢复游戏")
		if i == 5:
			# 致死复活后已拿奇异橘子永久保留（血上限仍为 3 心）
			hero._invulnerable = 0.0
			hero._hurt(hero.health_limit, "spike")
			await ticks(3)
			check(game.saved_special_oranges.size() == 5 and hero.health_limit == 6 and hero.half_hearts == 6,
				"致死复活应保留已收集奇异橘子与 3 心上限")
	# 6. 陈列架按世界与存档的数据列出所有收藏（包含稀疏高编号）。
	game.minimap.set_open(true)
	check(game.minimap.orange_catalog(game.saved_special_oranges) == VARIANTS, "陈列编号应保留 #13 和 #33，不填充不存在的编号")
	await ticks(2)
	game.minimap.set_open(false)
	game.free()
	# 7. 重启读档恢复独立编号和原有血量上限。
	start_game()
	check(not game.orange_notice.visible and not paused, "读档不应重复展示收藏页")
	check(game.saved_special_oranges.size() == VARIANTS.size() and hero.health_limit == 12
		and hero.half_hearts == 12 and game.hud.special_count == VARIANTS.size(),
		"重启读档应恢复全部奇异橘子与现有 6 心上限，实际 count=%d limit=%d" % [game.saved_special_oranges.size(), hero.health_limit])
	for variant in VARIANTS:
		var sp: Area2D = game.room.entities["sp_%02d" % variant]
		check(sp.collision_layer == 0 and game.saved_special_oranges.has(str(variant)), "读档后奇异橘子 #%d 应保持已收集虚影状态" % variant)
	game.free()
	if FileAccess.file_exists(slot):
		check(DirAccess.remove_absolute(slot) == OK, "清理测试存档")
	root.get_node("AudioManager").stop_all()
	# 音频线程按真实时间释放连续拾取时排队的音效。
	var drained := Time.get_ticks_msec() + 600
	await create_timer(0.2, true, false, true).timeout
	while Time.get_ticks_msec() < drained:
		await process_frame
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "孤儿节点数恢复基线")
	if failures == 0:
		print("SPECIAL_ORANGES_ALL_PASS")
	quit(0 if failures == 0 else 1)

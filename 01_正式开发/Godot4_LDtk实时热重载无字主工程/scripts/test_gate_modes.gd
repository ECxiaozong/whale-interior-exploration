extends SceneTree
## 门型单元与存档集成测试。用临时世界副本装配压板和配重，不改正式房和玩家存档。
const Mode := preload("res://scripts/gate_mode_fx.gd")
const Tiled := preload("res://scripts/tiled_world_loader.gd")
const Store := preload("res://scripts/save_store.gd")
const World := preload("res://scripts/ldtk_world_loader.gd")
const ROOM := "A1_05"
const KEY := "A1_05:bridge"
var slot := "user://gate-modes-%s-%s.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var failures := 0
var game

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("GATE_MODES_FAIL ", message)

func start() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.source_path = Store.normalize_world(World.FORMAL_WORLD)
	game.override_path = slot
	game.save_enabled = true
	root.add_child(game)
	current_scene = game
	game.watcher.set_process(false)

func stamp(kind: String, id: int, x: int, fields: Dictionary) -> Dictionary:
	var props := []
	for k in fields:
		props.append({"name":k, "value":fields[k]})
	return {"id":id, "class":kind, "x":x, "y":80, "width":16, "height":48 if id == 2 else 16, "properties":props}

func fixture(mode: String, required := 2, record := "") -> Array:
	var fields := {"channel":"bridge", "requires_plates":required, "momentary":true}
	if mode != "":
		fields.merge({"gate_mode":mode, "gate_seconds":0.8})
	if record != "":
		fields["unlock_key"] = record
	return Tiled.new().convert_entities([
		stamp("出生点", 1, 32, {"spawn_id":"start"}),
		stamp("闸门", 2, 168, fields),
		stamp("压力板", 3, 72, {"channel":"bridge", "linked_gate_id":2, "hold_seconds":5.0}),
		stamp("Plate", 4, 240, {"channel":"bridge", "linked_gate_id":0})], {})

func enter_fixture(mode: String, required := 2, record := "", id := ROOM) -> StaticBody2D:
	var data: Dictionary = game.rooms[id].duplicate(true)
	for layer in data.layerInstances:
		if layer.__identifier == "Entities":
			layer.entityInstances = fixture(mode, required, record)
	game.rooms[id] = data
	game.enter(id)
	return game.room.entities["2"]

func weight(id: int) -> void:
	var plate = game.room.entities[str(id)]
	game.room.make_entity({"__identifier":"Crate", "iid":"box"+str(id), "px":[plate.position.x, plate.position.y],
		"__pivot":[0.5,0.5], "width":16, "height":16, "fieldInstances":Tiled.field_instances({"channel":"test"})},Vector2.ZERO)

func plate_modes() -> bool:
	for mode in [Mode.HELD, Mode.TIMED]:
		var gate := enter_fixture(mode)
		var room = game.room
		var wire = gate.get_meta("plate_wiring")
		weight(3)
		room.update_gates(0.4)
		check(gate.visible and wire.lit.count(1) == 1, "单侧不能打开双板门")
		room.entities.box3.collision_layer = 0
		weight(4)
		room.update_gates(0.4)
		check(gate.visible and wire.lit.count(1) == 1, "先后踩板不累计，显式门型覆盖旧延时")
		room.entities.box3.collision_layer = 2
		room.update_gates(0.02)
		check(gate.visible, "信号在途不能提前开门")
		room.update_gates(0.4)
		check(not gate.visible and wire.was_open and wire.is_visible_in_tree(), "门收起后保留锁槽")
		room.entities.box3.collision_layer = 0
		room.update_gates(0.4)
		check(gate.visible == (mode == Mode.HELD) and room.entities["3"].visible, "松板保留实体并按门型计时")
		if mode == Mode.TIMED:
			check(is_equal_approx(wire.remaining, 0.5), "琥珀倒计时")
			room.entities.box3.collision_layer = 2
			room.update_gates(0.4)
			room.entities.box3.collision_layer = 0
			room.update_gates(0.6)
			check(not gate.visible, "再次满足条件后重置倒计时")
			room.update_gates(0.21)
			check(gate.visible, "倒计时结束关门")
		check(game.temp_unlocked_channels.is_empty() and game.saved_unlocked_channels.is_empty(), "临时门不能写解锁记录")
		game.room_puzzles.clear()
		game.enter("A1_01")
		game.room_puzzles.erase(ROOM)
	return true

func persistence() -> bool:
	var gate := enter_fixture(Mode.PUZZLE, 1)
	weight(3)
	game.room.update_gates(0.4)
	game.room.entities.box3.collision_layer = 0
	game.room.update_gates(0.4)
	check(not gate.visible and game.temp_unlocked_channels.has(KEY), "解谜门锁存到临时记录")
	game.enter("A1_01")
	game.enter(ROOM)
	check(not game.room.entities["2"].visible, "离房返回保留解锁")
	game._request_respawn()
	await physics_frame
	await physics_frame
	game.enter(ROOM)
	check(game.room.entities["2"].visible, "未存档死亡后解谜门复位")
	game.room._unlock_channel("bridge")
	game.temp_collected["unsaved"] = true
	game.player.shrimp_unlocked = true
	var shortcut := enter_fixture(Mode.SHORTCUT, 1, "shared:shortcut", "A1_05B")
	weight(4)
	game.room.update_gates(0.4)
	check(not shortcut.visible and game.saved_unlocked_channels.has("shared:shortcut"), "首个祭坛前即时解锁")
	game._request_respawn()
	await physics_frame
	await physics_frame
	check(not enter_fixture(Mode.SHORTCUT, 0, "shared:shortcut", "A1_02").visible, "死亡后捷径仍开")
	var disk := Store.read_save(game.source_path, slot)
	check(disk.get("saved_unlocked_channels", []) == ["shared:shortcut"] and disk.saved_collected.is_empty()
		and not disk.abilities.shrimp and disk.altar_rooms.is_empty(), "不能夹带未提交的机关、能力、橘子或虚假祭坛")
	game.free()
	start()
	check(not enter_fixture(Mode.SHORTCUT, 0, "shared:shortcut", "A1_02").visible, "重启后对侧共享捷径")
	check(enter_fixture(Mode.PUZZLE,1).visible, "重启未提交的解谜门关闭")
	game.room._unlock_channel("bridge")
	game.enter("A1_06")
	game._altar(game.room.by_kind.Altar[0])
	var before := Store.read_save(game.source_path, slot)
	enter_fixture(Mode.SHORTCUT, 1, "shared:second", "A1_05B")
	game.room._unlock_channel("bridge")
	var after := Store.read_save(game.source_path, slot)
	check(after.saved_unlocked_channels.has("shared:second") and after.saved_unlocked_channels.has(KEY), "第二扇捷径增量写入")
	after.saved_unlocked_channels.erase("shared:second")
	check(after == before, "已有祭坛进度不变")
	game.free()
	start()
	gate = enter_fixture(Mode.PUZZLE,1)
	check(not gate.visible and gate.get_meta("plate_wiring").was_open, "祭坛存后解谜门和锁槽恢复")
	check(enter_fixture(Mode.HELD,1).visible, "改为持续门后忽略旧解锁记录")
	return true

func run() -> void:
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var audio := root.get_node("AudioManager")
	var clips: Dictionary = audio.clips
	audio.clips = {}
	check(fixture("无效门").is_empty() and fixture(Mode.TIMED,0).is_empty(), "拒绝无效模式和缺压板的限时门")
	var bad: Dictionary = fixture(Mode.TIMED)[1]
	bad.fieldInstances = Tiled.field_instances({"gate_mode":Mode.TIMED,"channel":"test","gate_seconds":0,"requires_plates":1})
	check(not Tiled.valid_entity(bad), "拒绝非正限时")
	start()
	var old := enter_fixture("")
	check(game.room._momentary_gate(old), "旧门沿用原规则")
	check(plate_modes(), "两种临时门均已验证")
	check(await persistence(), "存档测试运行至结尾")
	game.free()
	Store.clear_save(World.FORMAL_WORLD, slot)
	audio.stop_all()
	audio.clips = clips
	await create_timer(0.2, true, false, true).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "孤儿节点")
	if not failures:
		print("GATE_MODES_PASS")
	quit(int(failures > 0))

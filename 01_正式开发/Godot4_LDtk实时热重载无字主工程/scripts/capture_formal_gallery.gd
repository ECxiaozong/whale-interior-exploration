extends SceneTree
## 使用最终窗口视口截取包含房间着色器、HUD 和 CRT 的实机画面。

const MAIN := preload("res://scenes/main.tscn")
const TILED_LOADER := preload("res://scripts/tiled_world_loader.gd")
const FORMAL_WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
const SIZE := Vector2i(1024, 576)

var main
var out := ""
var world := FORMAL_WORLD
var rooms := PackedStringArray()
var crt := 1
var compare := ""
var count := 0
var tiled_preview := false
var full_room := false
var preview_maps: Array[Dictionary] = []
var preview_objects: Array[Dictionary] = []


func _initialize() -> void:
	run.call_deferred()


func parse_options() -> String:
	var args := OS.get_cmdline_user_args()
	for i in range(0, args.size(), 2):
		if i + 1 >= args.size() or args[i + 1].is_empty() or args[i + 1].begins_with("--"):
			return "缺少参数值 " + args[i]
		var value := args[i + 1]
		match args[i]:
			"--out": out = value
			"--world": world = value
			"--rooms": rooms = value.split(",")
			"--crt-compare": compare = value
			"--tiled": tiled_preview = value == "1"
			"--full-room": full_room = value == "1"
			"--crt":
				if value not in ["0", "1", "2"]:
					return "--crt 只支持 0、1、2"
				crt = value.to_int()
			_: return "未知参数 " + args[i]
	if out.is_empty():
		return "需要 --out <输出目录>"
	if tiled_preview and not compare.is_empty():
		return "Tiled 预览不支持 CRT 对比"
	return ""


func absolute_path(path: String) -> String:
	if path.is_relative_path():
		path = ProjectSettings.globalize_path("res://").path_join(path)
	return ProjectSettings.globalize_path(path).simplify_path()


func run() -> void:
	var error := parse_options()
	if error.is_empty():
		var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
		error = await capture_gallery()
		if is_instance_valid(main):
			main.free()
			root.get_node("AudioManager").stop_all()
			await create_timer(0.20, true, false, true).timeout
		if Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) != orphans:
			error += " 场景释放后孤儿节点数未回到基线"
	if not error.is_empty():
		printerr("GALLERY_CAPTURE_FAIL ", error)
		quit(1)
	else:
		print("GALLERY_CAPTURE_PASS ", count)
		quit(0)


func capture_gallery() -> String:
	if DisplayServer.get_name() == "headless":
		return "截图需要真实渲染窗口"
	world = absolute_path(world)
	out = absolute_path(out)
	if not FileAccess.file_exists(world):
		return "找不到世界文件 " + world
	var err := DirAccess.make_dir_recursive_absolute(out)
	if err != OK:
		return "创建输出目录失败 %s (%s)" % [out, error_string(err)]

	root.content_scale_size = SIZE
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.size = SIZE
	root.gui_disable_input = true
	main = MAIN.instantiate()
	main.source_path = world
	main.save_enabled = false
	if "title_enabled" in main: main.title_enabled = false
	root.add_child(main)
	current_scene = main
	main.watcher.set_process(false)
	if tiled_preview:
		main.picture.set_anchors_preset(Control.PRESET_TOP_LEFT)
	main.picture.size = Vector2(SIZE)
	main.hud.scale = Vector2(SIZE) / Vector2(320, 180)
	if main.rooms.is_empty():
		return "世界未加载出任何房间 " + world

	var ids: Array = main.rooms.keys()
	ids.sort()
	for id in rooms:
		if not main.rooms.has(id.strip_edges()):
			return "未知房间 " + id
	if not compare.is_empty() and not main.rooms.has(compare):
		return "未知 CRT 对比房间 " + compare
	var selected := {}
	for id in rooms:
		selected[id.strip_edges()] = true
	for rid: String in ids:
		var regular := selected.is_empty() or selected.has(rid)
		if not regular and rid != compare:
			continue
		if not rid.is_valid_filename():
			return "房间 ID 不能用作文件名 " + rid
		main.enter(rid)
		# 固定出生点，避免等待绘制时触发旅行、死亡或祭坛存档。
		main.player.set_physics_process(false)
		if regular:
			var error := await save_tiled_frame(rid) if tiled_preview else await save_frame(rid, crt, rid)
			if not error.is_empty():
				return error
			count += 1
		if rid == compare:
			for mode in 3:
				var error := await save_frame(rid, mode, "%s_crt%d" % [rid, mode])
				if not error.is_empty():
					return error
	if tiled_preview:
		var error := save_object_reference()
		if not error.is_empty():
			return error
		if selected.is_empty():
			return write_json(out.path_join("实机预览.world"), {"type": "world", "maps": preview_maps})
	return ""


func save_tiled_frame(rid: String) -> String:
	var level: Dictionary = main.rooms[rid]
	var size := Vector2i(level.pxWid, level.pxHei)
	# Use the full room at 1px per Tiled pixel, including the game's world shaders.
	root.content_scale_size = size
	main.source.size = size
	main.picture.size = Vector2(size)
	main.hud.hide()
	main.player.hide()
	main.set_crt_mode(0)
	main.camera.zoom = Vector2.ONE
	main._apply_camera_bounds()
	main._update_camera(true)
	for frame in 4:
		await RenderingServer.frame_post_draw
	if main.current != rid:
		return "截图期间房间发生切换 " + rid
	var image: Image = root.get_texture().get_image()
	if image == null or image.get_size() != size:
		return "Tiled 预览尺寸错误 " + rid
	if image.save_png(out.path_join(rid + ".png")) != OK:
		return "无法保存 Tiled 预览 " + rid
	var map_name := rid + ".tmj"
	preview_maps.append({"fileName": map_name, "x": level.worldX, "y": level.worldY,
		"width": size.x, "height": size.y})
	add_object_samples(rid, size)
	return write_json(out.path_join(map_name), {
		"type": "map", "orientation": "orthogonal", "renderorder": "right-down",
		"width": size.x / 16, "height": size.y / 16, "tilewidth": 16, "tileheight": 16,
		"infinite": false, "nextlayerid": 2, "nextobjectid": 1, "tilesets": [],
		"layers": [{"id": 1, "name": "Godot 实机预览", "type": "imagelayer",
			"image": rid + ".png", "x": 0, "y": 0, "visible": true, "opacity": 1, "locked": true}]
	})


func add_object_samples(rid: String, size: Vector2i) -> void:
	var labels := {"Act2AcidDrop": "落酸滴", "Act2Platform": "移动平台"}
	for label in TILED_LOADER.ENTITY_CLASSES:
		var kind: String = TILED_LOADER.ENTITY_CLASSES[label]
		if not labels.has(kind):
			labels[kind] = label
	for kind in main.room.by_kind:
		if kind in ["Spawn", "DesignNote", "DarkPocket"]:
			continue
		for node in main.room.by_kind[kind]:
			var extent: Vector2 = node.get_meta("size")
			var bounds := Rect2(node.position - extent * 0.5, extent).grow(10)
			var clip := Rect2i(bounds.position.floor(), bounds.size.ceil()).intersection(Rect2i(Vector2i.ZERO, size))
			if not clip.has_area():
				continue
			preview_objects.append({"id": preview_objects.size(), "class": labels.get(kind, kind),
				"image": rid + ".png", "imagewidth": size.x, "imageheight": size.y,
				"x": clip.position.x, "y": clip.position.y, "width": clip.size.x, "height": clip.size.y,
				"properties": [
					{"name": "房间", "type": "string", "value": rid},
					{"name": "对象编号", "type": "string", "value": str(node.get_meta("iid"))}]})


func save_object_reference() -> String:
	if preview_objects.is_empty():
		return ""
	var width := 1
	var height := 1
	for stamp in preview_objects:
		width = maxi(width, stamp.width)
		height = maxi(height, stamp.height)
	return write_json(out.path_join("实机对象图集.tsj"), {
		"type": "tileset", "name": "实机对象图集", "columns": 0,
		"tilecount": preview_objects.size(), "tilewidth": width, "tileheight": height,
		"grid": {"orientation": "orthogonal", "width": 1, "height": 1}, "tiles": preview_objects})


func write_json(path: String, data: Dictionary) -> String:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "无法写入 " + path
	file.store_string(JSON.stringify(data, "\t") + "\n")
	return ""


func save_frame(rid: String, mode: int, basename_: String) -> String:
	main.set_crt_mode(mode)
	var level: Dictionary = main.rooms[rid]
	var rw := int(level.get("pxWid", 512))
	var rh := int(level.get("pxHei", 288))
	if full_room and (rw > 512 or rh > 288):
		var cols_s := ceili(float(rw) / 512.0)
		var rows_s := ceili(float(rh) / 288.0)
		var out_img := Image.create(maxi(SIZE.x, rw * 2), maxi(SIZE.y, rh * 2), false, Image.FORMAT_RGBA8)
		var was_proc: bool = main.is_processing()
		main.set_process(false)
		main.hud.hide()
		main.camera.zoom = Vector2(2.0, 2.0)
		main._apply_camera_bounds()
		main.camera.position_smoothing_enabled = false
		main.camera.offset = Vector2.ZERO
		for sy in rows_s:
			var wy0 := mini(sy * 288, maxi(0, rh - 288))
			for sx in cols_s:
				var wx0 := mini(sx * 512, maxi(0, rw - 512))
				main.camera.position = Vector2(float(wx0) + 256.0, float(wy0) + 144.0)
				main.camera.reset_smoothing()
				main.camera.force_update_scroll()
				for frame in 4:
					await RenderingServer.frame_post_draw
				if main.current != rid:
					main.hud.show()
					main.set_process(was_proc)
					return "截图期间房间发生切换 " + rid
				var tile_img: Image = main.get_viewport().get_texture().get_image()
				if tile_img == null or tile_img.get_size() != SIZE:
					main.hud.show()
					main.set_process(was_proc)
					return "多屏分块视口读回失败 " + rid
				out_img.blit_rect(tile_img, Rect2i(Vector2i.ZERO, SIZE), Vector2i(wx0 * 2, wy0 * 2))
		main.hud.show()
		main.set_process(was_proc)
		var full_path := out.path_join(basename_ + ".png")
		var ferr := out_img.save_png(full_path)
		if ferr != OK:
			return "保存失败 %s (%s)" % [full_path, error_string(ferr)]
		return ""
	for frame in 4:
		await RenderingServer.frame_post_draw
	if main.current != rid:
		return "截图期间房间发生切换 " + rid
	var img: Image = main.get_viewport().get_texture().get_image()
	if img == null or img.get_size() != SIZE:
		return "视口读回失败或尺寸错误 " + rid
	var path := out.path_join(basename_ + ".png")
	var err := img.save_png(path)
	if err != OK:
		return "保存失败 %s (%s)" % [path, error_string(err)]
	return ""

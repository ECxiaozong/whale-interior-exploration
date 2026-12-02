extends SceneTree
## 使用最终窗口视口截取包含房间着色器、HUD 和 CRT 的实机画面。

const MAIN := preload("res://scenes/main.tscn")
const FORMAL_WORLD := "../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
const SIZE := Vector2i(1024, 576)

var main
var out := ""
var world := FORMAL_WORLD
var rooms := PackedStringArray()
var crt := 1
var compare := ""
var count := 0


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
			"--crt":
				if value not in ["0", "1", "2"]:
					return "--crt 只支持 0、1、2"
				crt = value.to_int()
			_: return "未知参数 " + args[i]
	if out.is_empty():
		return "需要 --out <输出目录>"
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
	root.add_child(main)
	current_scene = main
	main.watcher.set_process(false)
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
			var error := await save_frame(rid, crt, rid)
			if not error.is_empty():
				return error
			count += 1
		if rid == compare:
			for mode in 3:
				var error := await save_frame(rid, mode, "%s_crt%d" % [rid, mode])
				if not error.is_empty():
					return error
	return ""


func save_frame(rid: String, mode: int, basename_: String) -> String:
	main.set_crt_mode(mode)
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

extends SceneTree
## 分幕建筑的模板、原生画幅与实机切片一致，且不添加碰撞。

const Props := preload("res://scripts/room_prop_fx.gd")
const TEMPLATES := "res://../Tiled_鲸魂曲大世界关卡工程/搭图工具箱/07_摆纯装饰/分幕建筑"
const INDEX := "res://assets/environment/props/organ_landmarks.json"
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, key: String) -> void:
	if not ok:
		printerr("ORGAN_LANDMARK_FAIL ", key)
		failures += 1

func run() -> void:
	var baseline := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var game := Node2D.new()
	root.add_child(game)
	var sprites: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(INDEX)).sprites
	var seen := {}
	var folder := ProjectSettings.globalize_path(TEMPLATES)
	for filename in DirAccess.get_files_at(folder):
		if filename.get_extension() != "tj":
			continue
		var obj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(filename))).object
		var key := str(obj.properties[0].value)
		check(obj.type == "DecorProp" and obj.properties[0].name == "sprite" and not seen.has(key), filename)
		seen[key] = true
		var size := Vector2(obj.width, obj.height)
		var node := Props.make_decor({"sprite": key}, Vector2.ZERO, size, 5, Callable())
		game.add_child(node)
		check(node.find_children("*", "CollisionObject2D", true, false).is_empty(), key)
		if key == "organ_memory_vault":
			check(node is Sprite2D and node.texture == Props.MEMORY_VAULT and node.z_index == -11, key)
			check(size == Vector2(512, 288) and node.scale == Vector2.ONE, key)
		elif sprites.has(key) and node.get_child_count() == 1:
			var rect: Array = sprites[key]
			var art := node.get_child(0) as Sprite2D
			check(size == Vector2(64, 64) and node.z_index == -2 and art.scale == Vector2.ONE, key)
			check(art.texture == Props.ORGAN_PROPS and art.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, key)
			check(art.region_enabled and art.region_rect == Rect2(rect[0], rect[1], rect[2], rect[3]), key)
		else:
			check(false, key)
	check(seen.size() == 13 and seen.has("organ_memory_vault") and sprites.size() == 12, "inventory")
	game.free()
	root.get_node("AudioManager").stop_all()
	await create_timer(0.2).timeout
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == baseline, "orphan count")
	if failures == 0:
		print("ORGAN_LANDMARKS_PASS sprites=12 backdrop=1")
	quit(int(failures > 0))

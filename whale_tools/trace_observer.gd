extends Node
## 仅在回放时注入临时工程。旁观主场景，按物理帧采样，保持测试输入与判定不变。
const WorldLoader := preload("res://scripts/ldtk_world_loader.gd")
var output: FileAccess

func _ready() -> void:
	output = FileAccess.open("res://whale_trace.jsonl", FileAccess.WRITE)

func _physics_process(_delta: float) -> void:
	for scene in get_tree().root.get_children():
		if scene.scene_file_path != "res://scenes/main.tscn" or not is_instance_valid(scene.player):
			continue
		var hero = scene.player
		var center: Vector2 = hero.body_rect().get_center()
		output.store_line(JSON.stringify({"room":scene.current, "entry":scene.entry,
			"world":scene.source_path if scene.source_path else WorldLoader.path_for_session(), "x":center.x, "y":center.y,
			"frame":Engine.get_physics_frames(), "gravity":hero.gravity_sign, "floor":hero.is_on_floor(),
			"shots":hero.mimic_shot_seq, "hearts":hero.half_hearts}))

func _exit_tree() -> void:
	if output:
		output.close()

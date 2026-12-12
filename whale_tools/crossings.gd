extends Node
## Injected only into the disposable project. Direct game.enter calls are not crossings.
const WorldLoader := preload("res://scripts/ldtk_world_loader.gd")
var output: FileAccess
var pending := {}

func _ready() -> void:
	output = FileAccess.open("res://crossings.jsonl", FileAccess.WRITE)

func record(event: Dictionary) -> void:
	event.frame = Engine.get_physics_frames()
	output.store_line(JSON.stringify(event))
	output.flush()

func travel(target: String, spawn: String, direction: Vector2, offset: Vector2, scene: Node) -> void:
	pending[scene.get_instance_id()] = {"source":scene.current, "target":target,
		"spawn":spawn, "direction":[direction.x,direction.y], "offset_px":[offset.x,offset.y],
		"unlocked":scene.saved_unlocked_channels.keys()}

# A test may start a new case before the next physics tick. Read the actual
# destination as the room enters the tree, after main.enter sets current/entry.
func entered(child: Node, scene: Node) -> void:
	if child != scene.room:
		return
	var id := scene.get_instance_id()
	var event := {"room":scene.current, "entry":scene.entry,
		"world":scene.source_path if scene.source_path else WorldLoader.path_for_session()}
	if pending.has(id):
		event.travel = pending[id]
		pending.erase(id)
	record(event)
	child.travel.connect(travel.bind(scene))

func _physics_process(_delta: float) -> void:
	for scene in get_tree().root.get_children():
		if scene.scene_file_path != "res://scenes/main.tscn" or not is_instance_valid(scene.room):
			continue
		var parent: Node = scene.room.get_parent()
		if not parent.child_entered_tree.is_connected(entered):
			parent.child_entered_tree.connect(entered.bind(scene))
			entered(scene.room, scene)

func _exit_tree() -> void:
	if output:
		output.close()

extends Node2D

const ROOMS := [
	preload("res://scenes/rooms/room_01_mouth_teeth.tscn"),
	preload("res://scenes/rooms/room_02_stomach_acid_cliff.tscn"),
	preload("res://scenes/rooms/room_03_brain_mirror.tscn")]
const MUSIC := ["01_mouth_daylight", "02_stomach_acid_drip", "05_brain_mirror_dream"]
const COPY := "res://assets/data/03_海外提交英文与中英双语UI文案包.json"
const SAVE := "user://whale_slice_v1.json"
@onready var ui := $Canvas/Interface
var room
var gathered: Array = []
var checkpoint := {}
var save_path := SAVE

func _ready() -> void:
	var copy: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(COPY))
	ui.strings = copy.strings
	ui.controls = copy.integration.bindings
	ui.locale = copy.default_locale
	ui.start_chosen.connect(start)
	ui.continue_chosen.connect(resume_save)
	ui.title_chosen.connect(title)
	ui.language_chosen.connect(change_language)
	checkpoint = _read_save()
	title()

func _read_save() -> Dictionary:
	if not FileAccess.file_exists(save_path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not data is Dictionary or data.get("version") != 1 or not data.get("state") is Dictionary:
		return {}
	var state: Dictionary = data.state
	if typeof(state.get("room")) not in [TYPE_INT, TYPE_FLOAT] or not data.get("oranges") is Array:
		return {}
	if int(state.room) not in [1, 2, 3] or float(state.room) != float(int(state.room)):
		return {}
	for key in ["altar","shrimp","plate","anchor"]:
		if not state.get(key) is bool:
			return {}
	return data

func _discard_room() -> void:
	ui.room = null
	if is_instance_valid(room):
		$Rooms.remove_child(room)
		room.queue_free()
	room = null

func title() -> void:
	_discard_room()
	$TitleInterior.show()
	get_node("/root/AudioManager").change_music(MUSIC[0])
	ui.mode = "title"
	ui.has_save = not checkpoint.is_empty()
	ui.rebuild()

func change_language() -> void:
	ui.locale = "zh_CN" if ui.locale == "en" else "en"
	ui.rebuild()

func start(number: int) -> void:
	gathered = []
	enter_room(number, {}, 6)

func resume_save() -> void:
	if checkpoint.is_empty():
		return
	gathered = checkpoint.oranges.duplicate()
	enter_room(int(checkpoint.state.room), checkpoint.state, clampi(int(checkpoint.state.get("hearts", 6)), 1, 6))

func enter_room(number: int, state: Dictionary, health: int) -> void:
	_discard_room()
	$TitleInterior.hide()
	room = ROOMS[number-1].instantiate()
	$Rooms.add_child(room)
	room.restore(state, gathered)
	room.player._set_health(health)
	room.save_requested.connect(_save.bind(true))
	room.orange_found.connect(_on_orange)
	room.message.connect(ui.announce)
	room.exit_reached.connect(_advance.bind(room), CONNECT_DEFERRED)
	get_node("/root/AudioManager").change_music(MUSIC[number-1])
	ui.room = room
	ui.oranges = gathered.size()
	ui.mode = "game"
	ui.show_hint = false
	ui.notice_time = 0
	ui.rebuild()

func _on_orange(id: String) -> void:
	if not gathered.has(id):
		gathered.append(id)
	ui.oranges = gathered.size()

func _save(at_altar: bool) -> void:
	var data := {"version":1, "state":room.snapshot(at_altar), "oranges":gathered.duplicate()}
	var tmp := save_path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		ui.announce("ui.save_failed")
		return
	file.store_string(JSON.stringify(data))
	file.flush()
	var err := file.get_error()
	file.close()
	if err != OK or DirAccess.rename_absolute(tmp, save_path) != OK:
		ui.announce("ui.save_failed")
		return
	checkpoint = data
	if at_altar:
		get_node("/root/AudioManager").effect("altar_save_chime")
		ui.announce("altar.saved")
	ui.has_save = true

func _advance(source: Node2D) -> void:
	if source != room or not is_instance_valid(room):
		return
	if room.number == 3:
		room.process_mode = Node.PROCESS_MODE_DISABLED
		ui.mode = "complete"
		ui.rebuild()
		return
	var next: int = room.number + 1
	var hp: int = room.player.half_hearts
	enter_room(next, {}, hp)
	_save(false)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_H and ui.mode == "game":
			ui.toggle_hint()
		elif event.keycode == KEY_ESCAPE and ui.mode != "title":
			title()


extends Node2D

const ROOMS := [
	preload("res://scenes/rooms/room_01_mouth_teeth.tscn"),
	preload("res://scenes/rooms/room_02_stomach_acid_cliff.tscn"),
	preload("res://scenes/rooms/room_03_lung_wind_dive.tscn"),
	preload("res://scenes/rooms/room_04_heart_anchor_vault.tscn"),
	preload("res://scenes/rooms/room_05_brain_mirror.tscn"),
	preload("res://scenes/rooms/room_06_requiem_chase.tscn")]
const MUSIC := ["01_mouth_daylight", "02_stomach_acid_drip", "03_lung_wind_chime",
	"04_heart_pulse_chamber", "05_brain_mirror_dream", "06_requiem_whale_chase"]
const COPY := "res://assets/data/03_海外提交英文与中英双语UI文案包.json"
const SAVE := "user://whale_slice_v1.json"
const TRANSLATIONS := "res://assets/data/whale_requiem_translations.csv"
const SETTINGS_COPY := "res://assets/data/gold_ui.csv"
@onready var records = get_node("/root/WRRun")
@onready var assist = get_node("/root/AccessibilityManager")
@onready var overlay := $Canvas/Overlay
@onready var ui := $Canvas/Interface
var telemetry := preload("res://scripts/telemetry_logger.gd").new()
@export var telemetry_path := ""
@export_enum("new","occasional","regular","expert") var telemetry_experience := "new"
var room
var gathered: Array = []
var checkpoint := {}
var save_path := SAVE
# Older checkpoints contain only a total. Keep it alongside the newly timed splits.
var previous_seconds := 0.0
var run_seconds: float:
	get:
		return previous_seconds + records.elapsed_ms() / 1000.0
var first_act := 1

func _ready() -> void:
	add_child(telemetry)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--telemetry-experience="):
			var value := arg.get_slice("=", 1)
			if value in ["new","occasional","regular","expert"]:
				telemetry_experience = value
	var copy: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(COPY))
	ui.load_csv(TRANSLATIONS)
	ui.load_csv(SETTINGS_COPY)
	ui.controls = copy.integration.bindings
	ui.locale = copy.default_locale
	TranslationServer.set_locale(ui.locale)
	assist.add_caption_capsule(overlay).name = "Captions"
	$Canvas/Overlay/Pause.setup(ui, set_language, title, telemetry)
	overlay.move_child($Canvas/Overlay/Pause, -1)
	ui.start_chosen.connect(start)
	ui.continue_chosen.connect(resume_save)
	ui.title_chosen.connect(title)
	ui.language_chosen.connect(change_language)
	checkpoint = _read_save()
	title()

func _whole_in_range(value: Variant, low: int, high: int) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= low and value <= high and value == int(value)

func _read_save() -> Dictionary:
	if not FileAccess.file_exists(save_path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not data is Dictionary or not _whole_in_range(data.get("version"), 1, 2) or not data.get("state") is Dictionary:
		return {}
	var version := int(data.version)
	var state: Dictionary = data.state
	if typeof(state.get("room")) not in [TYPE_INT, TYPE_FLOAT] or not data.get("oranges") is Array:
		return {}
	var last_room := 3 if version == 1 else ROOMS.size()
	if not _whole_in_range(state.room, 1, last_room) or not _whole_in_range(state.get("hearts",6),1,6 if version == 1 else 10):
		return {}
	for key in ["altar","shrimp","plate","anchor"]:
		if not state.get(key) is bool:
			return {}
	if version == 1:
		if int(state.room) == 3:
			state.room = 5
		state.puffer = true
		state.octopus = true
	else:
		if not _whole_in_range(data.get("first_act"),1,int(state.room)):
			return {}
		if typeof(data.get("seconds")) not in [TYPE_FLOAT,TYPE_INT] or data.seconds < 0:
			return {}
		if not _whole_in_range(state.get("holds",0),0,3):
			return {}
		for key in ["puffer","octopus"]:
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
	telemetry.finish("withdrew")
	records.running = false
	_discard_room()
	$TitleInterior.show()
	get_node("/root/AudioManager").change_music(MUSIC[0])
	ui.mode = "title"
	ui.has_save = not checkpoint.is_empty()
	ui.rebuild()

func change_language() -> void:
	set_language(ui.LOCALES[(ui.LOCALES.find(ui.locale) + 1) % ui.LOCALES.size()])

func set_language(code: String) -> void:
	if code not in ui.LOCALES:
		return
	var focus := get_viewport().gui_get_focus_owner()
	var focus_name := String(focus.name) if focus != null and focus.get_parent() == ui else ""
	ui.locale = code
	TranslationServer.set_locale(code)
	ui.rebuild()
	if not focus_name.is_empty() and ui.has_node(focus_name):
		ui.get_node(focus_name).grab_focus()

func _begin_telemetry(route: String) -> void:
	telemetry.telemetry_path = telemetry_path
	telemetry.experience = telemetry_experience
	telemetry.begin(ui.locale, route)

func start(number: int, route := "continuous") -> void:
	_begin_telemetry(route)
	gathered = []
	previous_seconds = 0.0
	first_act = number
	records.start_run(number)
	enter_room(number, {}, 2 * assist.max_hearts())

func resume_save() -> void:
	if checkpoint.is_empty():
		return
	_begin_telemetry("spot")
	gathered = checkpoint.oranges.duplicate()
	first_act = int(checkpoint.get("first_act", 1))
	var history = checkpoint.get("run", {})
	records.resume_run(int(checkpoint.state.room), history if history is Dictionary else {})
	previous_seconds = maxf(0, float(checkpoint.get("seconds", 0.0)) - records.elapsed_ms() / 1000.0)
	enter_room(int(checkpoint.state.room), checkpoint.state, int(checkpoint.state.get("hearts", 6)))

func enter_room(number: int, state: Dictionary, health: int) -> void:
	_discard_room()
	$TitleInterior.hide()
	room = ROOMS[number-1].instantiate()
	$Rooms.add_child(room)
	room.restore(state, gathered)
	room.player._set_health(health)
	telemetry.enter(number)
	room.observed.connect(telemetry.observe)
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
	var data := {"version":2, "seconds": run_seconds, "run": records.snapshot(), "first_act": first_act, "state":room.snapshot(at_altar), "oranges":gathered.duplicate()}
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
	if ui.mode != "game":
		return
	records.finish_act(room.number)
	if room.number == 6:
		telemetry.finish("coast")
		room.process_mode = Node.PROCESS_MODE_DISABLED
		get_node("/root/AudioManager").change_music(MUSIC[0])
		ui.seconds = int(run_seconds)
		ui.acts = 7 - first_act
		ui.mode = "complete"
		ui.rebuild()
		return
	telemetry.leave("cleared")
	var next: int = room.number + 1
	var hp: int = room.player.half_hearts
	var gifts := {"shrimp": room.player.shrimp_unlocked, "puffer": room.player.puffer_unlocked,
		"octopus": room.player.octopus_unlocked}
	enter_room(next, gifts, hp)
	_save(false)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_H and ui.mode == "game":
			ui.toggle_hint()

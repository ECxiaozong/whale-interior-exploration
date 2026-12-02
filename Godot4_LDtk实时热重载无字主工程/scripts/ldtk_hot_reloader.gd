extends Node
signal world_ready(rooms: Dictionary)
const Loader := preload("res://scripts/ldtk_world_loader.gd")
const INTERVAL := 0.25
const SETTLE := 0.012
var path := ""
var elapsed := 0.0
var settle_left := -1.0
var accepted := ""
var pending := ""
var accepted_bytes := PackedByteArray()
var pending_bytes := PackedByteArray()

func watch(file: String) -> void:
	path = file
	accepted = ""
	pending = ""
	elapsed = 0
	refresh(true)

func _process(delta: float) -> void:
	elapsed += delta
	if settle_left >= 0.0:
		settle_left -= delta
		if settle_left <= 0.0:
			settle_left = -1.0
			refresh(false, true)
	elif elapsed >= INTERVAL:
		elapsed = fmod(elapsed, INTERVAL)
		refresh(false)

func refresh(force: bool, settled := false) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var size := file.get_length()
	var stamp := FileAccess.get_modified_time(path)
	# LDtk can save twice in the same second with the same byte count.
	var snapshot := file.get_buffer(size)
	if snapshot.size() != size or file.get_length() != size:
		return
	var fingerprint := "%s/%s" % [stamp, size]
	if not force and fingerprint == accepted and snapshot == accepted_bytes:
		return
	if not force and (not settled or pending != fingerprint or snapshot != pending_bytes):
		pending_bytes = snapshot
		pending = fingerprint
		settle_left = SETTLE
		return
	var rooms := Loader.parse_world(snapshot)
	if rooms.is_empty():
		return
	accepted_bytes = snapshot
	accepted = fingerprint
	world_ready.emit(rooms)

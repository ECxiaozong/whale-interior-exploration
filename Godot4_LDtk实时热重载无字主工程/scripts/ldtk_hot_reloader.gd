extends Node
signal world_ready(rooms: Dictionary)
const Loader := preload("res://scripts/ldtk_world_loader.gd")
const TiledWorldLoader := preload("res://scripts/tiled_world_loader.gd")
const INTERVAL_MS := 70
var tiled: TiledWorldLoader
var path := ""
var next_poll := 0
var root_file := {}
var index_doc := {}
var pending := {}
var tried := false
var accepted_files := {}
var accepted_rooms := {}

func watch(file: String) -> void:
	path = file
	tiled = TiledWorldLoader.new() if path.get_extension().to_lower() == "world" else null
	root_file = {}
	pending = {}
	index_doc = {}
	refresh(true)

func _process(_delta: float) -> void:
	if Time.get_ticks_msec() >= next_poll:
		refresh(false)

func refresh(force: bool) -> void:
	next_poll = Time.get_ticks_msec() + INTERVAL_MS
	var snapshot := Loader.read_file(path)
	if snapshot.is_empty():
		pending = {}
		tried = false
		return
	var root_changed := snapshot != root_file
	if root_changed:
		accepted_rooms = {}
		accepted_files = {}
		root_file = snapshot
		index_doc = TiledWorldLoader.parse_index(snapshot.bytes) if tiled else Loader.parse_index(snapshot.bytes)
	if index_doc.is_empty():
		return
	# Snapshots include mtime, length, content hash and the bytes used for parsing.
	# Wait for two matching observations before publishing an automatic save.
	var files := tiled.read_dependencies(index_doc, path) if tiled else Loader.read_dependencies(index_doc, path)
	if root_changed or files != pending:
		pending = files
		tried = false
		if not force:
			return
	if tried and not force:
		return
	tried = true
	var rooms: Dictionary
	if tiled:
		rooms = tiled.assemble_rooms(index_doc, files, accepted_files, accepted_rooms)
	else:
		rooms = Loader.assemble_rooms(index_doc, files, accepted_files, accepted_rooms)
	if not rooms.is_empty():
		accepted_files = files
		accepted_rooms = rooms
		world_ready.emit(rooms)

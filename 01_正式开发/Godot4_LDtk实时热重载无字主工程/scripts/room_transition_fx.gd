extends Control

const DURATION := 0.22
const SEAM_COLOR := Color("#040712")

var force_enabled_for_test := false
var _picture: TextureRect
var _snapshot: TextureRect
var _direction := Vector2.ZERO
var _elapsed := 0.0
var _player: CharacterBody2D
var _room: Node
var _velocity := Vector2.ZERO

func setup(picture: TextureRect) -> void:
	_picture = picture
	process_mode = Node.PROCESS_MODE_PAUSABLE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	_snapshot = TextureRect.new()
	_snapshot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_snapshot.stretch_mode = picture.stretch_mode
	_snapshot.texture_filter = picture.texture_filter
	_snapshot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_snapshot)
	hide()
	set_process(false)

func capture(source: SubViewport, direction: Vector2) -> bool:
	if direction == Vector2.ZERO or Engine.time_scale > 1.5:
		return false
	if DisplayServer.get_name() == "headless":
		# The dummy renderer has no framebuffer to read.
		return force_enabled_for_test
	var frame := source.get_texture().get_image()
	if frame != null and not frame.is_empty():
		_snapshot.texture = ImageTexture.create_from_image(frame)
		_snapshot.material = _picture.material
	return true

func start(direction: Vector2, player: CharacterBody2D, room: Node) -> void:
	_direction = direction
	_elapsed = 0.0
	_player = player
	_room = room
	_velocity = player.velocity
	player.set_physics_process(false)
	room.set_physics_process(false)
	_layout(0.0)
	show()
	set_process(true)

func is_transitioning() -> bool:
	return _direction != Vector2.ZERO

func _process(dt: float) -> void:
	_elapsed += dt
	if _elapsed >= DURATION:
		finish()
	else:
		_layout(1.0 - pow(1.0 - _elapsed / DURATION, 3.0))

func _layout(progress: float) -> void:
	var travel := _direction * _picture.size
	_snapshot.size = _picture.size
	_snapshot.position = (-travel * progress).round()
	_picture.position = travel + _snapshot.position
	queue_redraw()

func _draw() -> void:
	if not is_transitioning():
		return
	# Back the outgoing frame and extend two pixels past its leading join.
	var backing := _snapshot.get_rect()
	var edge := SIDE_RIGHT if _direction.x > 0 else SIDE_LEFT
	if _direction.y != 0:
		edge = SIDE_BOTTOM if _direction.y > 0 else SIDE_TOP
	draw_rect(backing.grow_side(edge, 2.0), SEAM_COLOR)

func finish() -> void:
	if not is_transitioning():
		return
	hide()
	set_process(false)
	_direction = Vector2.ZERO
	_picture.position = Vector2.ZERO
	_snapshot.position = Vector2.ZERO
	_snapshot.texture = null
	_snapshot.material = null
	_player.velocity = _velocity
	_player.set_physics_process(true)
	_room.set_physics_process(true)
	_player = null
	_room = null
